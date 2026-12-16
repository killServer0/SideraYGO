#include "legacy_import.h"
#include "player_files.h"
#include "resource_update.h"
#include <QCryptographicHash>
#include <QDirIterator>
#include <QFile>
#include <QThreadPool>
#include <QSet>

namespace sidera {
namespace {
bool safe(const QString& path) {
    try {validateResourceLocation(path);return true;}
    catch(const std::exception&) {return false;}
}

bool within(const QString& root,const QString& path) {
    const auto relative=QDir(root).relativeFilePath(path);
    return !QDir::isAbsolutePath(relative) && relative!=".." && !relative.startsWith("../");
}

QDirIterator playerFiles(const QString& folder,const QString& area) {
    return QDirIterator(folder,{area=="deck"?"*.ydk":"*.yrp"},QDir::Files|QDir::NoSymLinks,QDirIterator::Subdirectories);
}

QByteArray fingerprint(const QFileInfo& info,int limit) {
    if(info.size()<=0 || info.size()>limit || !safe(info.absoluteFilePath()))return {};
    QFile input(info.absoluteFilePath());
    if(!input.open(QIODevice::ReadOnly))return {};
    const auto bytes=input.read(limit+1);
    if(bytes.size()!=info.size() || input.error()!=QFileDevice::NoError)return {};
    return QCryptographicHash::hash(bytes,QCryptographicHash::Sha256);
}
}

LegacyImport::LegacyImport(QObject* parent):QObject(parent) {
    connect(&watcher_,&QFutureWatcher<Plan>::progressValueChanged,this,&LegacyImport::progressChanged);
    connect(&watcher_,&QFutureWatcher<Plan>::finished,this,[this] {
        if(!busy_ || watcher_.isCanceled())return;
        const bool copied=copying_;
        plan_=watcher_.result();
        copying_=busy_=false;
        pending_=automatic_ && !plan_.fingerprints.isEmpty();
        emit changed();
        if(copied)emit completed(plan_.firstDeck);
    });
}
LegacyImport::~LegacyImport() {
    watcher_.cancel();
    watcher_.waitForFinished();
}
void LegacyImport::configure(const QString& userRoot,const QString& library) {
    if(busy_) {
        watcher_.cancel();
        watcher_.waitForFinished();
    }
    busy_=copying_=pending_=automatic_=false;
    user_=userRoot;
    library_=library;
    plan_={};
    emit changed();
}
void LegacyImport::dismiss() {
    if(copying_)return;
    if(busy_)watcher_.cancel();
    pending_=automatic_=busy_=false;
    plan_={};
    emit changed();
}
void LegacyImport::discover() {
    if(!available() || busy_ || library_.isEmpty())return;
    start({library_+"/ygopro",library_+"/ygopro2"},true);
}
void LegacyImport::preview(const QUrl& directory) {
    if(!available() || busy_)return;
    if(directory.isEmpty()) {
        start(library_.isEmpty()?QStringList():QStringList{library_+"/ygopro",library_+"/ygopro2"},false);
    } else if(directory.isLocalFile()) {
        QDir folder(directory.toLocalFile());
        if(QStringList{"deck","replay"}.contains(folder.dirName(),Qt::CaseInsensitive))folder.cdUp();
        start({folder.absolutePath()},false);
    }
}
void LegacyImport::start(QStringList folders,bool automatic) {
    automatic_=automatic;
    pending_=false;
    busy_=true;
    plan_={};
    emit changed();
    QPromise<Plan> task;
    task.start();
    watcher_.setFuture(task.future());
    QThreadPool::globalInstance()->start([user=user_,folders,automatic,task=std::move(task)]() mutable {
        QStringList areas{"deck","replay"};
        if(automatic) {
            // 本地找到一份就跳过整类，两个库都有内容时不访问外部目录。
            areas.removeIf([&](const QString& area) {
                const auto target=user+"/"+area;
                return !safe(target) || playerFiles(target,area).hasNext();
            });
        }
        Plan best;
        if(!automatic)best.message=QStringLiteral("请选择 YGOPro 目录。");
        for(const auto& folder:folders) {
            if(areas.isEmpty() || task.isCanceled())break;
            auto result=scan(folder,user,areas,task);
            if(result.folder.isEmpty())continue;
            if(best.folder.isEmpty() || !result.fingerprints.isEmpty())best=std::move(result);
            if(!best.fingerprints.isEmpty())break;
        }
        task.addResult(std::move(best));
        task.finish();
    });
}
LegacyImport::Plan LegacyImport::scan(const QString& root,const QString& user,const QStringList& areas,QPromise<Plan>& task) {
    Plan result;
    if(!safe(root) || !safe(user) || within(user,root) || within(root,user))return result;
    int skipped=0;
    for(const auto& area:areas) {
        const bool deck=area=="deck";
        const int limit=deck?65536:2*1024*1024;
        const auto source=root+"/"+area,target=user+"/"+area;
        if(!QFileInfo(source).isDir() || !safe(source) || !safe(target))continue;
        result.folder=root;
        QSet<QByteArray> known;
        for(const auto& folder:{target,source}) {
            auto files=playerFiles(folder,area);
            while(files.hasNext()) {
                if(task.isCanceled())return {};
                const auto info=files.nextFileInfo();
                const auto digest=fingerprint(info,limit);
                if(digest.isEmpty()) {if(folder==source)++skipped;continue;}
                if(known.contains(digest))continue;
                known.insert(digest);
                if(folder==target)continue;
                const auto relative=QDir(source).relativeFilePath(info.absoluteFilePath());
                (deck?result.decks:result.replays).append(relative);
                result.fingerprints.insert(area+"/"+relative,digest);
            }
        }
    }
    if(skipped)result.message=QStringLiteral("%1 个文件无法读取或超出大小限制。").arg(skipped);
    return result;
}
void LegacyImport::confirm(const QVariantList& decks,const QVariantList& replays) {
    if(!available() || busy_ || plan_.folder.isEmpty())return;
    Plan chosen;
    chosen.folder=plan_.folder;
    for(const bool deck:{true,false}) {
        const auto& names=deck?plan_.decks:plan_.replays;
        for(const auto& value:(deck?decks:replays)) {
            bool ok=false;
            const int index=value.toInt(&ok);
            if(!ok || index<0 || index>=names.size())continue;
            const auto& name=names.at(index);
            const auto key=(deck?"deck/":"replay/")+name;
            if(chosen.fingerprints.contains(key))continue;
            chosen.fingerprints.insert(key,plan_.fingerprints.value(key));
            (deck?chosen.decks:chosen.replays).append(name);
        }
    }
    if(chosen.fingerprints.isEmpty())return;
    automatic_=pending_=false;
    busy_=copying_=true;
    QPromise<Plan> task;
    task.start();
    task.setProgressRange(0,int(chosen.fingerprints.size()));
    watcher_.setFuture(task.future());
    emit changed();
    QThreadPool::globalInstance()->start([chosen=std::move(chosen),user=user_,task=std::move(task)]() mutable {
        Plan failed;
        failed.folder=chosen.folder;
        int done=0;
        for(const bool deck:{true,false}) {
            for(const auto& name:(deck?chosen.decks:chosen.replays)) {
                if(task.isCanceled())break;
                const auto key=(deck?"deck/":"replay/")+name;
                const auto path=chosen.folder+"/"+key;
                const auto target=QFileInfo(user+"/"+key).absolutePath();
                QString error;
                QUrl local;
                if(safe(path) && within(user,target))
                    local=keepPlayerFile(target,QUrl::fromLocalFile(path),deck?"ydk":"yrp",error,chosen.fingerprints.value(key));
                if(local.isEmpty()) {
                    (deck?failed.decks:failed.replays).append(name);
                    failed.fingerprints.insert(key,chosen.fingerprints.value(key));
                } else if(deck && failed.firstDeck.isEmpty())failed.firstDeck=local;
                task.setProgressValue(++done);
            }
        }
        if(!failed.fingerprints.isEmpty())
            failed.message=QStringLiteral("%1 个文件未能导入，请检查文件或重新选择目录。").arg(failed.fingerprints.size());
        task.addResult(std::move(failed));
        task.finish();
    });
}
}
