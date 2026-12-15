#include "replay_index.h"
#include "replay_setup.h"
#include "card_catalog.h"
#include "duel_protocol.h"
#include <QDirIterator>
#include <QPromise>
#include <QThreadPool>
#include <QTimeZone>
#include <QUrl>
#include <algorithm>

namespace sidera {
QVariantList listReplayFiles(const QString& path) {
    const QDir folder(path);
    QDirIterator files(folder.path(),{"*.yrp"},QDir::Files|QDir::NoSymLinks,QDirIterator::Subdirectories);
    QList<QFileInfo> entries;
    while(files.hasNext())entries.append(files.nextFileInfo());
    std::sort(entries.begin(),entries.end(),[](const QFileInfo& a,const QFileInfo& b){
        const auto left=a.lastModified(QTimeZone::UTC),right=b.lastModified(QTimeZone::UTC);
        return left!=right?left>right:a.filePath()<b.filePath();
    });
    QVariantList result;
    result.reserve(entries.size());
    for(const auto& info:entries) {
        result.append(QVariantMap{{"name",folder.relativeFilePath(info.filePath()).chopped(4)},
            {"file",QUrl::fromLocalFile(info.filePath())},{"modified",info.lastModified().toString("yyyy-MM-dd HH:mm")}});
    }
    return result;
}
namespace {
QVariantMap summarizePlayer(const ReplaySetup& setup,int seat,const CardCatalog& catalog,QStringList& keywords) {
    const auto name=(seat?setup.second:setup.first).simplified();
    keywords.append(name);
    const auto& deck=setup.decks[seat];
    QMap<QString,int> counts;
    QSet<quint32> seen;
    for(const auto& zone:deck)for(auto code:zone) {
        const auto series=catalog.seriesNames(code);
        for(const auto& title:series)++counts[title];
        if(seen.contains(code))continue;
        seen.insert(code);
        keywords<<QString::number(code)<<catalog.cardName(code)<<series;
    }
    // 只列出实际投入较多的系列，不把单张泛用卡当成卡组名。
    auto titles=counts.keys();
    titles.removeIf([&](const QString& title){return counts.value(title)<4;});
    std::stable_sort(titles.begin(),titles.end(),[&](const auto& a,const auto& b){return counts.value(a)>counts.value(b);});
    QVariantList opening;
    for(int i=0;i<setup.hand && i<deck[0].size();++i)
        opening.append(deck[0].at(deck[0].size()-1-i));
    return {{"name",name},{"series",titles.mid(0,2).join(" · ")},{"mainCount",deck[0].size()},
        {"extraCount",deck[1].size()},{"opening",opening}};
}
}

ReplayIndex::~ReplayIndex() {
    if(watcher_)watcher_->cancel();
}

void ReplayIndex::clear() {
    if(watcher_) {
        watcher_->cancel();
        delete watcher_;
        watcher_=nullptr;
    }
    beginResetModel();
    entries_.clear();visible_.clear();
    endResetModel();
    emit progressChanged();
}

void ReplayIndex::scan(const QString& directory,const CardCatalog& catalog) {
    clear();
    // 后台任务只持有卡库的隐式共享副本，不访问控制器和当前对局。
    QPromise<Batch> promise;
    promise.start();
    watcher_=new QFutureWatcher<Batch>(this);
    connect(watcher_,&QFutureWatcher<Batch>::resultReadyAt,this,[this](int i){
        append(watcher_->resultAt(i));
    });
    connect(watcher_,&QFutureWatcher<Batch>::finished,this,[this]{
        watcher_->deleteLater();
        watcher_=nullptr;
        emit progressChanged();
    });
    watcher_->setFuture(promise.future());
    emit progressChanged();
    QThreadPool::globalInstance()->start([directory,catalog,work=std::move(promise)]() mutable {
        Batch batch;
        for(const auto& file:listReplayFiles(directory)) {
            if(work.isCanceled())break;
            auto record=file.toMap();
            QStringList keywords{record["name"].toString(),record["modified"].toString()};
            try {
                const auto setup=readReplaySetup(record["file"].toUrl().toLocalFile());
                if(setup.startTime) {
                    const auto time=QDateTime::fromSecsSinceEpoch(setup.startTime).toString("yyyy-MM-dd HH:mm:ss");
                    record.insert("started",time);
                    keywords<<time;
                }
                record.insert("first",summarizePlayer(setup,0,catalog,keywords));
                record.insert("second",summarizePlayer(setup,1,catalog,keywords));
            } catch(const wire::Error& e) {
                record.insert("problem",QString::fromUtf8(e.what()));
            }
            batch.append({record,keywords.join('\n').toLower()});
            if(batch.size()==64) {
                work.addResult(std::move(batch));
                batch.clear();
            }
        }
        if(!batch.isEmpty() && !work.isCanceled())work.addResult(std::move(batch));
        work.finish();
    });
}

bool ReplayIndex::matches(const Entry& entry) const {
    for(const auto& term:terms_)if(!entry.keywords.contains(term))return false;
    return true;
}

void ReplayIndex::append(const Batch& batch) {
    QList<int> added;
    for(const auto& entry:batch) {
        if(matches(entry))added.append(scanned());
        entries_.append(entry);
    }
    if(!added.isEmpty()) {
        beginInsertRows({},rowCount(),rowCount()+int(added.size())-1);
        visible_.append(added);
        endInsertRows();
    }
    emit progressChanged();
}

void ReplayIndex::filter(const QString& text) {
    const auto terms=text.simplified().toLower().split(' ',Qt::SkipEmptyParts);
    if(terms==terms_)return;
    beginResetModel();
    terms_=terms;
    visible_.clear();
    for(int i=0;i<scanned();++i)if(matches(entries_.at(i)))visible_.append(i);
    endResetModel();
}

QVariantMap ReplayIndex::get(int row) const {
    return row>=0 && row<rowCount()?entries_.at(visible_.at(row)).record:QVariantMap{};
}

QVariant ReplayIndex::data(const QModelIndex& index,int role) const {
    return role==Qt::UserRole?get(index.row()):QVariant();
}
}
