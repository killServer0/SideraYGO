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
#include <QCryptographicHash>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QSaveFile>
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
    QSet<quint32> seen;
    for(const auto& zone:deck)for(auto code:zone) {
        if(seen.contains(code))continue;
        seen.insert(code);
        keywords<<QString::number(code)<<catalog.cardName(code)<<catalog.seriesNames(code);
    }
    const auto title=naming.rules.isEmpty()?QString():naming.title(deck[0]);
    QVariantList opening;
    for(int i=0;i<setup.hand && i<deck[0].size();++i)
        opening.append(deck[0].at(deck[0].size()-1-i));
    return {{"name",name},{"series",title},{"mainCount",deck[0].size()},
        {"extraCount",deck[1].size()},{"opening",opening}};
}
}

ReplayIndex::~ReplayIndex() {
    if(watcher_)watcher_->cancel();
    saveTitles();
}

void ReplayIndex::clear() {
    if(reply_) {
        reply_->disconnect(this);
        reply_->abort();
        reply_->deleteLater();
        reply_=nullptr;
    }
    saveTitles();
    titles_={};pendingTitles_.clear();titleRevision_.clear();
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
    if(websiteTitles_) {
        cachePath_=QDir::cleanPath(directory_+"/../mycard-deck-names.json");
        QFile cache(cachePath_);
        if(cache.open(QIODevice::ReadOnly) && cache.size()<=8*1024*1024)
            titles_=QJsonDocument::fromJson(cache.readAll()).object();
    }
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
        if(!titleUrl_.isEmpty() && !entries_.isEmpty())requestTitles();
        emit progressChanged();
    });
    watcher_->setFuture(promise.future());
    emit progressChanged();
    QThreadPool::globalInstance()->start([directory,catalog,website=websiteTitles_,work=std::move(promise)]() mutable {
        const auto naming=website?DeckNaming{}:DeckNaming::load(directory);
        const auto ids=loadReplayCardIds(QDir(directory).absoluteFilePath(".."));
        Batch batch;
        for(const auto& file:listReplayFiles(directory)) {
            if(work.isCanceled())break;
            Entry entry;
            auto& record=entry.record;
            record=file.toMap();
            QStringList keywords{record["modified"].toString()};
            try {
                auto setup=readReplaySetup(record["file"].toUrl().toLocalFile());
                // 网站负责旧卡密与异画归一。只提取原始主卡，打散起手顺序，保留投入张数。
                if(website)for(int seat=0;seat<2;++seat) {
                    auto& main=entry.mains[seat];
                    main=setup.decks[seat][0];
                    if(main.isEmpty() || std::any_of(main.cbegin(),main.cend(),[](quint32 n){return !n || n>=1u<<27;}))continue;
                    std::sort(main.begin(),main.end());
                    entry.keys[seat]=QString::fromLatin1(QCryptographicHash::hash(
                        QByteArrayView(reinterpret_cast<const char*>(main.constData()),main.size()*sizeof(quint32)),
                        QCryptographicHash::Sha256).toHex());
                }
                const auto oldCodes=setup.resolveCardIds(ids,[&](quint32 code){return !catalog.cardName(code).isEmpty();});
                for(auto code:oldCodes)keywords<<QString::number(code);
                if(setup.startTime) {
                    const auto time=QDateTime::fromSecsSinceEpoch(setup.startTime).toString("yyyy-MM-dd HH:mm:ss");
                    record.insert("started",time);
                    keywords<<time;
                }
                record.insert("first",summarizePlayer(setup,0,catalog,naming,keywords));
                record.insert("second",summarizePlayer(setup,1,catalog,naming,keywords));
                // 留下和起手、卡组名相同的修复后牌表，不缓存录像响应，也不传给每个列表项。
                for(int seat=0;seat<2;++seat)for(int zone=0;zone<2;++zone)
                    entry.decks[seat].zones[zone]=std::move(setup.decks[seat][zone]);
            } catch(const wire::Error& e) {
                record.insert("problem",QString::fromUtf8(e.what()));
            }
            entry.keywords=keywords.join('\n').toLower();
            batch.append(std::move(entry));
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
        if(!entry.keywords.contains(term) && !entry.record.value("name").toString().contains(term,Qt::CaseInsensitive)
           && !entry.record.value("first").toMap().value("series").toString().contains(term,Qt::CaseInsensitive)
           && !entry.record.value("second").toMap().value("series").toString().contains(term,Qt::CaseInsensitive))
            return false;
    return true;
}

QString ReplayIndex::renameReplay(const QUrl& file,const QString& name) {
    return changeFile(file,Action::Rename,name.trimmed());
}

QString ReplayIndex::deleteReplay(const QUrl& file) {
    return changeFile(file,Action::Delete,{});
}

QString ReplayIndex::changeFile(const QUrl& file,Action action,QString name) {
    // 对话框打开后列表可能重排，按原 URL 找回当前可见项，不能沿用行号。
    const auto stale=QStringLiteral("录像已变动，请重新打开录像库后再试。");
    const QDir root(directory_);
    if(directory_.isEmpty() || root.dirName()!="replay")return stale;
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

    const auto path=src.absoluteFilePath();
    try {
        validateResourceLocation(path);
    } catch(const std::exception&) {
        return QStringLiteral("不能操作链接目录中的录像。");
    }
    if(action==Action::Delete) {
        // 回收失败时保留原文件和索引，不降级为永久删除。
        if(!(recycler_?recycler_(path):QFile::moveToTrash(path)))
            return QStringLiteral("删除失败，请检查录像是否被占用。");
    } else {
        name=replayBaseName(name);
        if(name.isEmpty())return QStringLiteral("请输入有效的录像名，不能使用路径或文件名保留字符。");
        if(name==src.completeBaseName())return {};
        const auto target=src.dir().filePath(name+"."+src.suffix());
        if(QFileInfo::exists(target) || QFileInfo(target).isSymLink())
            return QStringLiteral("同一目录已有这个名字的录像，请换一个名字。");
        if(!QFile::rename(path,target))return QStringLiteral("重命名失败，请检查文件名或录像是否被占用。");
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
    if(action==Action::Delete) {
        entries_.removeAt(id);
        for(auto& i:visible_)if(i>id)--i;
    }
    endRemoveRows();
    emit progressChanged();
    return {};
}

void ReplayIndex::append(const Batch& batch) {
    QList<int> added;
    for(auto entry:batch) {
        if(websiteTitles_)for(int seat=0;seat<2;++seat) {
            const auto name=titles_.value(entry.keys[seat]).toObject().value("name").toString();
            if(name.isEmpty())continue;
            const auto side=seat?"second":"first";
            auto player=entry.record.value(side).toMap();
            player["series"]=name;entry.record[side]=player;
        }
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

void ReplayIndex::saveTitles() {
    if(!titlesDirty_)return;
    titlesDirty_=false;
    const auto data=QJsonDocument(titles_).toJson(QJsonDocument::Compact);
    QSaveFile file(cachePath_);
    if(data.size()<=8*1024*1024 && file.open(QIODevice::WriteOnly) && file.write(data)==data.size())file.commit();
}

void ReplayIndex::applyTitles(const QSet<QString>& keys) {
    QList<int> visible;
    int first=-1,last=-1;
    for(int i=0;i<entries_.size();++i) {
        auto& entry=entries_[i];
        bool changed=false;
        for(int seat=0;seat<2;++seat) {
            if(!keys.contains(entry.keys[seat]))continue;
            const auto name=titles_.value(entry.keys[seat]).toObject().value("name").toString();
            const auto side=seat?"second":"first";
            auto player=entry.record.value(side).toMap();
            if(player.value("series")==name)continue;
            player["series"]=name;entry.record[side]=player;
            changed=true;
        }
        if(!matches(entry))continue;
        if(changed) {
            last=int(visible.size());
            if(first<0)first=last;
        }
        visible.append(i);
    }
    if(visible!=visible_) {
        beginResetModel();visible_=std::move(visible);endResetModel();
    } else if(first>=0)emit dataChanged(index(first),index(last),{Qt::UserRole});
}

void ReplayIndex::requestTitles() {
    if(!network_)network_=new QNetworkAccessManager(this);
    QNetworkRequest request(titleUrl_);
    request.setTransferTimeout(15000);
    request.setAttribute(QNetworkRequest::RedirectPolicyAttribute,QNetworkRequest::ManualRedirectPolicy);
    request.setAttribute(QNetworkRequest::CookieLoadControlAttribute,QNetworkRequest::Manual);
    request.setAttribute(QNetworkRequest::CookieSaveControlAttribute,QNetworkRequest::Manual);
    QStringList keys;
    if(titleRevision_.isEmpty()) {
        reply_=network_->get(request);
    } else {
        if(pendingTitles_.isEmpty()) {saveTitles();return;}
        QJsonArray decks;
        while(!pendingTitles_.isEmpty() && keys.size()<128) {
            const auto item=pendingTitles_.dequeue();
            keys.append(item.first);
            QJsonArray cards;
            for(auto code:item.second)cards.append(int(code));
            decks.append(cards);
        }
        request.setHeader(QNetworkRequest::ContentTypeHeader,"application/json");
        reply_=network_->post(request,QJsonDocument(QJsonObject{{"decks",decks}}).toJson(QJsonDocument::Compact));
    }
    connect(reply_,&QNetworkReply::readyRead,this,[reply=reply_]{
        if(reply->bytesAvailable()>512*1024)reply->abort();
    });
    connect(reply_,&QNetworkReply::finished,this,[this,keys] {
        auto* reply=reply_;
        reply_=nullptr;
        reply->deleteLater();
        if(reply->error()!=QNetworkReply::NoError || reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt()!=200
           || reply->bytesAvailable()>512*1024) {saveTitles();return;}
        const auto result=QJsonDocument::fromJson(reply->readAll()).object();
        const auto revision=result.value("revision").toString();
        if(revision.size()!=64)return;
        if(keys.isEmpty()) {
            titleRevision_=revision;
            // 按主卡组摘要去重并打散录像顺序，不传文件、玩家、额外或两人配对关系。
            QMap<QString,QVector<quint32>> missing;
            for(const auto& entry:std::as_const(entries_))for(int seat=0;seat<2;++seat) {
                const auto& key=entry.keys[seat];
                if(key.isEmpty())continue;
                const auto cached=titles_.value(key).toObject();
                if(cached.value("revision")!=revision || cached.value("name").toString().isEmpty())
                    missing.insert(key,entry.mains[seat]);
            }
            for(auto it=missing.cbegin();it!=missing.cend();++it)pendingTitles_.enqueue({it.key(),it.value()});
        } else {
            const auto names=result.value("names").toArray();
            if(revision!=titleRevision_ || names.size()!=keys.size())return;
            for(const auto& value:names) {
                const auto name=value.toString();
                if(name.trimmed().isEmpty() || name.size()>512 || name.contains('\n'))return;
            }
            for(int i=0;i<keys.size();++i)
                titles_.insert(keys[i],QJsonObject{{"name",names[i].toString()},{"revision",revision}});
            titlesDirty_=true;
            applyTitles(QSet<QString>(keys.cbegin(),keys.cend()));
        }
        if(!titleRevision_.isEmpty() && !reply_)requestTitles();
    });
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

DeckList ReplayIndex::deck(int row,int seat) const {
    if(row<0 || row>=rowCount() || seat<0 || seat>1)return {};
    return entries_.at(visible_.at(row)).decks[seat];
}

QVariant ReplayIndex::data(const QModelIndex& index,int role) const {
    return role==Qt::UserRole?get(index.row()):QVariant();
}
}
