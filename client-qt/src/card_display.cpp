#include "card_display.h"
#include "resource_update.h"
#include <QBuffer>
#include <QCryptographicHash>
#include <QDir>
#include <QFutureWatcher>
#include <QImageReader>
#include <QJsonArray>
#include <QJsonDocument>
#include <QMap>
#include <QNetworkReply>
#include <QRegularExpression>
#include <QSaveFile>
#include <QSettings>
#include <QtConcurrentRun>
#include <QtCore/private/qzipreader_p.h>

namespace sidera {
namespace {
const QStringList languages{"local","sc_name","jp_name","en_name"};
const QStringList images{"local","jp","en","sc","ygopro"};
const QString api = "https://ygocdb.com/api/v0/cards.zip";
constexpr int MiB = 1024*1024;
bool usesEffects(const QString& language) {
    return language=="sc_name" || language=="jp_name" || language=="en_name";
}

// 旧缓存只有日英卡文。仍可离线使用，补简中时不能带旧 ETag 请求 304。
bool needsEffects(const QString& language,const QJsonObject& effects) {
    return usesEffects(language) && (effects.isEmpty() || (language=="sc_name" && !effects.contains("scIncluded")));
}

bool save(const QString& path, const QByteArray& data) {
    try { validateResourceLocation(path); } catch(const std::exception&) { return false; }
    if(!QDir().mkpath(QFileInfo(path).absolutePath())) return false;
    QSaveFile file(path);
    return file.open(QIODevice::WriteOnly) && file.write(data)==data.size() && file.commit();
}

QJsonObject load(const QString& path) {
    QFile file(path);
    if(!file.open(QIODevice::ReadOnly) || file.size()>48*MiB) return {};
    return QJsonDocument::fromJson(file.readAll()).object();
}

// 整库解析和压缩为展示字段都在后台完成。只写入完整、可用的缓存。
template<class Parse, class Done>
void prepare(QObject* owner, const QString& path, Parse parse, Done done) {
    auto watcher = new QFutureWatcher<QJsonObject>(owner);
    QObject::connect(watcher,&QFutureWatcherBase::finished,owner,[watcher,done] {
        watcher->deleteLater();
        done(watcher->result());
    });
    watcher->setFuture(QtConcurrent::run([path,parse] {
        auto result = parse();
        if(result.size()<10000 || !save(path,QJsonDocument(result).toJson(QJsonDocument::Compact)))
            return QJsonObject{};
        return result;
    }));
}

QString clean(QString value) {
    // 不执行来源中的标记，效果编号和选项统一另起一行。
    static const QRegularExpression ruby("<rt>[^<]*</rt>|</?ruby>");
    static const QRegularExpression number("(?<!^)(?<!\\n)(?=[①-⑳][：:]|●)");
    return value.remove(ruby).replace("\r","").trimmed().replace(number,"\n");
}
}

QJsonObject CardDisplay::readNames(const QByteArray& zip, const QByteArray& checksum) {
    if(!zip.startsWith("PK\x03\x04")) return {};
    QBuffer input;
    input.setData(zip);
    if(!input.open(QIODevice::ReadOnly)) return {};
    QZipReader reader(&input);
    if(reader.count()!=1) return {};
    const auto entry=reader.entryInfoAt(0);
    if(!entry.isFile || entry.filePath!="cards.json" || entry.size<=0 || entry.size>40*MiB) return {};
    const auto data=reader.fileData(entry.filePath);
    if(data.size()!=entry.size || QCryptographicHash::hash(data,QCryptographicHash::Md5).toHex()!=checksum) return {};
    const auto root=QJsonDocument::fromJson(data).object();
    QJsonObject result;
    for(const auto& row : root) {
        const auto card=row.toObject();
        const int code=card["id"].toInt();
        if(code<=0) continue;
        QJsonObject names;
        // 不再用于展示的译名仍可用于查卡。
        for(auto key : {"cn_name","sc_name","md_name","nwbbs_n","cnocg_n","jp_name","jp_ruby","en_name"}) {
            const auto value=card[key].toString().trimmed();
            if(!value.isEmpty() && value.size()<=256 && !value.contains('<')) names.insert(key,value);
        }
        if(!names.isEmpty()) result.insert(QString::number(code),names);
    }
    result.insert("md5",QString::fromLatin1(checksum));
    return result;
}

QJsonObject CardDisplay::readEffects(const QByteArray& json) {
    const auto cards=QJsonDocument::fromJson(json).array();
    static const QMap<QString,QString> keys{{"ja","jp_name"},{"en","en_name"},{"zh-CN","sc_name"}};
    QJsonObject result;
    for(const auto& row : cards) {
        const auto card=row.toObject();
        const int code=card["password"].toInt();
        if(code<=0) continue;
        QJsonObject effects;
        for(const auto& [lang,key] : keys.asKeyValueRange()) {
            auto text=clean(card["text"][lang].toString());
            const auto pendulum=clean(card["pendulum_effect"][lang].toString());
            if(text.isEmpty() || text.size()>8192 || pendulum.size()>8192) continue;
            if(card.contains("pendulum_effect")) {
                if(pendulum.isEmpty()) continue;
                // 分区标记由 EffectText 隐藏，各语言共用分隔线。
                text="【灵摆效果】\n"+pendulum+"\n【怪兽效果】\n"+text;
            }
            effects.insert(key,text);
        }
        if(!effects.isEmpty()) result.insert(QString::number(code),effects);
    }
    return result;
}

void CardDisplay::initialize(const QString& directory,bool offline) {
    directory_=directory;
    offline_=offline;
    QSettings settings;
    const auto language=settings.value("cards/language").toString();
    const auto pictures=settings.value("cards/pictures").toString();
    if(images.contains(pictures)) pictures_=pictures;
    language_=languages.contains(language) ? language : QStringLiteral("local");
    names_=load(directory_+"/names.json");
    if(usesEffects(language_)) effects_=load(directory_+"/effects.json");
    emit changed();
    emit picturesChanged();
    if(language_!="local" && (names_.isEmpty() || needsEffects(language_,effects_))) refresh();
}

void CardDisplay::setLanguage(const QString& value) {
    if(!languages.contains(value) || language_==value || busy_) return;
    language_=value;
    if(!directory_.isEmpty()) QSettings().setValue("cards/language",value);
    if(usesEffects(value) && effects_.isEmpty() && !directory_.isEmpty()) effects_=load(directory_+"/effects.json");
    status_.clear();
    emit statusChanged();
    emit changed();
    if(value!="local" && (names_.isEmpty() || needsEffects(value,effects_))) refresh();
}

void CardDisplay::get(const QString& url,int limit,Callback done,const QByteArray& etag) {
    QNetworkRequest request{QUrl(url)};
    request.setAttribute(QNetworkRequest::RedirectPolicyAttribute,QNetworkRequest::SameOriginRedirectPolicy);
    request.setTransferTimeout(30000);
    if(!etag.isEmpty()) request.setRawHeader("If-None-Match",etag);
    auto reply=network_.get(request);
    connect(reply,&QNetworkReply::readyRead,reply,[reply,limit] {
        if(reply->bytesAvailable()>limit) reply->abort();
    });
    connect(reply,&QNetworkReply::finished,this,[reply,limit,done] {
        reply->deleteLater();
        const int status=reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        if(status==304) return done({},"304");
        if(reply->error()!=QNetworkReply::NoError || status!=200 || reply->bytesAvailable()>limit)
            return done({},{});
        done(reply->readAll(),reply->rawHeader("ETag"));
    });
}

void CardDisplay::refresh() {
    if(busy_ || language_=="local") return;
    if(offline_ || directory_.isEmpty()) {
        status_=QStringLiteral("离线时仅使用本地资料");
        emit statusChanged();
        return;
    }
    busy_=true;
    status_=QStringLiteral("正在更新译名…");
    emit statusChanged();
    get(api+".md5",256,[this](QByteArray data,QByteArray) {
        const auto checksum=data.trimmed().replace("\"","");
        if(checksum.size()!=32 || QByteArray::fromHex(checksum).toHex()!=checksum) return finish(false);
        if(names_.value("md5").toString().toLatin1()==checksum) return updateEffects();
        get(api,10*MiB,[this,checksum](QByteArray zip,QByteArray) {
            prepare(this,directory_+"/names.json",[zip,checksum]{return readNames(zip,checksum);},
                [this](QJsonObject names) {
                    if(names.isEmpty()) return finish(false);
                    names_=std::move(names);
                    updateEffects();
                });
        });
    });
}

void CardDisplay::updateEffects() {
    if(!usesEffects(language_)) return finish(true);
    status_=QStringLiteral("正在更新卡文…");
    emit statusChanged();
    get("https://dawnbrandbots.github.io/yaml-yugi/cards.json",160*MiB,
        [this](QByteArray data,QByteArray tag) {
            if(tag=="304") return finish(!effects_.isEmpty());
            if(data.isEmpty()) return finish(false);
            prepare(this,directory_+"/effects.json",[data,tag] {
                auto result=readEffects(data);
                result.insert("etag",QString::fromLatin1(tag));
                result.insert("scIncluded",true);
                return result;
            },[this](QJsonObject effects) {
                if(effects.isEmpty()) return finish(false);
                effects_=std::move(effects);
                finish(true);
            });
        },effects_.contains("scIncluded") ? effects_.value("etag").toString().toLatin1() : QByteArray{});
}

void CardDisplay::finish(bool success) {
    busy_=false;
    status_=success?QString():QStringLiteral("更新未完成，缺失资料沿用本地版本");
    emit changed();
    emit statusChanged();
}

void CardDisplay::setPictures(const QString& value) {
    if(!images.contains(value) || pictures_==value) return;
    ++generation_;
    queue_.clear();
    requested_.clear();
    pictures_=value;
    if(!directory_.isEmpty()) QSettings().setValue("cards/pictures",value);
    emit picturesChanged();
}

QString CardDisplay::path(quint32 code) const {
    return directory_+"/"+pictures_+"/"+QString::number(code)+".webp";
}

QString CardDisplay::picture(quint32 code) {
    if(!code || pictures_=="local" || directory_.isEmpty()) return {};
    const auto file=path(code);
    if(QFileInfo(file).isFile()) return QUrl::fromLocalFile(file).toString();
    if(!offline_ && !requested_.contains(code)) {
        requested_.insert(code);
        queue_.enqueue(code);
        pump();
    }
    return {};
}

void CardDisplay::pump() {
    while(active_<4 && !queue_.isEmpty()) {
        const auto code=queue_.dequeue();
        ++active_;
        get("https://cdn.233.momobako.com/ygoimg/"+pictures_+"/"+QString::number(code)+".webp",3*MiB,
            [this,code,generation=generation_](QByteArray data,QByteArray) {
                if(generation!=generation_ || data.isEmpty()) {
                    --active_;
                    return pump();
                }
                auto watcher=new QFutureWatcher<bool>(this);
                connect(watcher,&QFutureWatcherBase::finished,this,[this,watcher,generation,code] {
                    --active_;
                    watcher->deleteLater();
                    if(watcher->result() && generation==generation_) emit pictureReady(code);
                    pump();
                });
                watcher->setFuture(QtConcurrent::run([data,file=path(code)]() mutable {
                    QBuffer input(&data);
                    input.open(QIODevice::ReadOnly);
                    QImageReader reader(&input,"webp");
                    const auto size=reader.size();
                    return size.width()>0 && size.width()<=1600 && size.height()>0 && size.height()<=2400
                        && !reader.read().isNull() && save(file,data);
                }));
            });
    }
}
}
