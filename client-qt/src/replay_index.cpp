#include "replay_index.h"
#include "replay_setup.h"
#include "player_files.h"
#include "resource_update.h"
#include "card_catalog.h"
#include "duel_protocol.h"
#include <QDirIterator>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QPromise>
#include <QRegularExpression>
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
            {"size",info.size()},{"mtime",info.lastModified().toMSecsSinceEpoch()},
            {"file",QUrl::fromLocalFile(info.filePath())},{"modified",info.lastModified().toString("yyyy-MM-dd HH:mm")}});
    }
    return result;
}
namespace {
// 规则按网站顺序保存，异画及临时编号已在导出时按网站卡片主库展开。
struct DeckNaming {
    struct Rule { QString label; QSet<quint32> cards; };
    QList<Rule> rules;
    QSet<QString> trailing;

    static DeckNaming load(const QString& directory) {
        QFile file(QDir::cleanPath(QDir(directory).filePath("../mycard-deck-rules.json")));
        if(!file.open(QIODevice::ReadOnly) || file.size()>1024*1024)return {};
        const auto root=QJsonDocument::fromJson(file.read(1024*1024)).object();
        if(root["version"].toInt()!=1)return {};
        DeckNaming naming;
        for(const auto& entry:root["rules"].toArray()) {
            const auto data=entry.toObject();
            Rule rule{data["label"].toString().trimmed(),{}};
            for(const auto& card:data["cards"].toArray()) {
                const int code=card.toInt();
                if(code<=0)return {};
                rule.cards.insert(quint32(code));
            }
            if(rule.label.isEmpty() || rule.cards.isEmpty())return {};
            naming.rules.append(std::move(rule));
        }
        for(const auto& label:root["hidden_home_art"].toArray())naming.trailing.insert(label.toString());
        return naming;
    }

    QString title(const QVector<quint32>& main) const {
        QHash<quint32,int> copies;
        for(auto code:main)++copies[code];
        // 同一标签可能有多条规则。以首次命中为准，同一张实卡只计一次。
        QStringList labels;
        QHash<QString,QSet<quint32>> evidence;
        QHash<QString,int> counts;
        for(const auto& rule:rules)for(auto code:rule.cards) {
            const int n=copies.value(code);
            if(!n || evidence[rule.label].contains(code))continue;
            if(!counts.contains(rule.label))labels.append(rule.label);
            evidence[rule.label].insert(code);
            counts[rule.label]+=n;
        }
        if(labels.isEmpty())return QStringLiteral("未识别");
        std::stable_sort(labels.begin(),labels.end(),[&](const QString& a,const QString& b){
            if(trailing.contains(a)!=trailing.contains(b))return trailing.contains(b);
            return counts.value(a)<counts.value(b);
        });
        return (main.size()==60 ? QStringLiteral("60") : QString())+labels.join(QString());
    }
};

QVariantMap summarizePlayer(const ReplaySetup& setup,int seat,const CardCatalog& catalog,
                            const DeckNaming& naming,QStringList& keywords) {
    const auto name=(seat?setup.second:setup.first).simplified();
    keywords.append(name);
    const auto& deck=setup.decks[seat];
    QMap<QString,int> counts;
    QSet<quint32> seen;
    for(const auto& zone:deck)for(auto code:zone) {
        const auto series=catalog.seriesNames(code);
        if(naming.rules.isEmpty())for(const auto& title:series)++counts[title];
        if(seen.contains(code))continue;
        seen.insert(code);
        keywords<<QString::number(code)<<catalog.cardName(code)<<series;
    }
    QString title;
    if(!naming.rules.isEmpty()) {
        title=naming.title(deck[0]);
    } else {
        // 未安装网站规则时，继续显示本地卡库中投入较多的系列。
        auto titles=counts.keys();
        titles.removeIf([&](const QString& label){return counts.value(label)<4;});
        std::stable_sort(titles.begin(),titles.end(),[&](const auto& a,const auto& b){return counts.value(a)>counts.value(b);});
        title=titles.mid(0,2).join(" · ");
    }
    keywords.append(title);
    QVariantList opening;
    for(int i=0;i<setup.hand && i<deck[0].size();++i)
        opening.append(deck[0].at(deck[0].size()-1-i));
    return {{"name",name},{"series",title},{"mainCount",deck[0].size()},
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
    entries_.clear();visible_.clear();directory_.clear();
    endResetModel();
    emit progressChanged();
}

void ReplayIndex::scan(const QString& directory,const CardCatalog& catalog) {
    clear();
    directory_=QDir(directory).absolutePath();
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
        const auto naming=DeckNaming::load(directory);
        const auto ids=loadReplayCardIds(QDir(directory).absoluteFilePath(".."));
        Batch batch;
        for(const auto& file:listReplayFiles(directory)) {
            if(work.isCanceled())break;
            auto record=file.toMap();
            QStringList keywords{record["modified"].toString()};
            try {
                auto setup=readReplaySetup(record["file"].toUrl().toLocalFile());
                const auto oldCodes=setup.resolveCardIds(ids,[&](quint32 code){return !catalog.cardName(code).isEmpty();});
                for(auto code:oldCodes)keywords<<QString::number(code);
                if(setup.startTime) {
                    const auto time=QDateTime::fromSecsSinceEpoch(setup.startTime).toString("yyyy-MM-dd HH:mm:ss");
                    record.insert("started",time);
                    keywords<<time;
                }
                record.insert("first",summarizePlayer(setup,0,catalog,naming,keywords));
                record.insert("second",summarizePlayer(setup,1,catalog,naming,keywords));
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
    for(const auto& term:terms_)
        if(!entry.keywords.contains(term) && !entry.record.value("name").toString().contains(term,Qt::CaseInsensitive))
            return false;
    return true;
}

QString ReplayIndex::renameReplay(const QUrl& file,const QString& name) {
    return changeFile(file,Action::Rename,name.trimmed());
}

QString ReplayIndex::moveReplay(const QUrl& file,bool toTrash) {
    return changeFile(file,toTrash?Action::Trash:Action::Restore,{});
}

QString ReplayIndex::changeFile(const QUrl& file,Action action,QString name) {
    // 对话框打开后列表可能重排，按原 URL 找回当前可见项，不能沿用行号。
    const auto stale=QStringLiteral("录像已变动，请重新打开录像库后再试。");
    const QDir root(directory_);
    if(directory_.isEmpty() || root.dirName()!=(action==Action::Restore?"replay-trash":"replay"))return stale;
    const auto it=std::find_if(visible_.cbegin(),visible_.cend(),[&](int i){
        return entries_.at(i).record.value("file").toUrl()==file;
    });
    if(it==visible_.cend())return stale;
    const int row=int(it-visible_.cbegin()),id=*it;
    const auto& record=entries_.at(id).record;
    const QFileInfo src(file.toLocalFile());
    if(!src.isFile() || src.suffix().compare("yrp",Qt::CaseInsensitive) || !inPlayerDirectory(directory_,file)
        || src.size()!=record.value("size").toLongLong()
        || src.lastModified().toMSecsSinceEpoch()!=record.value("mtime").toLongLong())return stale;

    QDir folder=src.dir();
    if(action==Action::Rename) {
        if(name.endsWith(".yrp",Qt::CaseInsensitive))name.chop(4);
        name=name.trimmed();
        static const QRegularExpression forbidden(R"([\\/:*?"<>|\x00-\x1f])");
        static const QRegularExpression device(R"(^(?:con|prn|aux|nul|com[1-9]|lpt[1-9]) *(?:\.|$))",
                                               QRegularExpression::CaseInsensitiveOption);
        if(name.isEmpty() || name.startsWith('.') || name.endsWith('.') || name.contains(forbidden) || name.contains(device))
            return QStringLiteral("请输入有效的录像名，不能使用路径或文件名保留字符。");
        if(name==src.completeBaseName())return {};
    } else {
        // 两个目录互为同级，保留原来的子目录。还原时也不覆盖后来保存的同名录像。
        const auto other=action==Action::Trash?"../replay-trash":"../replay";
        const auto relative=root.relativeFilePath(src.absolutePath());
        folder=QDir(QDir::cleanPath(root.filePath(other)+"/"+relative));
        name=src.completeBaseName();
    }
    try {
        validateResourceLocation(src.absoluteFilePath());
        validateResourceLocation(folder.absolutePath());
    } catch(const std::exception&) {
        return QStringLiteral("不能操作链接目录中的录像。");
    }
    const auto ext="."+src.suffix();
    QString target=folder.filePath(name+ext);
    for(int n=2;QFileInfo::exists(target) || QFileInfo(target).isSymLink();++n) {
        if(action==Action::Rename)return QStringLiteral("同一目录已有这个名字的录像，请换一个名字。");
        target=folder.filePath(name+QString(" (%1)").arg(n)+ext);
    }
    if(!folder.mkpath(".") || !QFile::rename(src.absoluteFilePath(),target))
        return QStringLiteral("操作失败，请检查录像是否被占用、名称是否过长或目录是否可写。");

    if(action==Action::Rename) {
        auto& entry=entries_[id];
        entry.record["name"]=root.relativeFilePath(target).chopped(4);
        entry.record["file"]=QUrl::fromLocalFile(target);
        if(matches(entry)) {
            emit dataChanged(index(row),index(row),{Qt::UserRole});
            return {};
        }
    }
    beginRemoveRows({},row,row);
    visible_.removeAt(row);
    if(action!=Action::Rename) {
        entries_.removeAt(id);
        for(auto& i:visible_)if(i>id)--i;
    }
    endRemoveRows();
    emit progressChanged();
    return {};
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
