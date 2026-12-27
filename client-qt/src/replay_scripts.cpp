#include "replay_scripts.h"
#include "resource_update.h"
#include <QCryptographicHash>
#include <QDir>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QRegularExpression>
#include <QSaveFile>
#include <QSet>
#include <algorithm>
#include <stdexcept>

namespace sidera::replayScripts {
namespace {
using Scripts=QMap<QString,QByteArray>;
constexpr int maxScript=1024*1024;
constexpr int maxFiles=1024;
constexpr int maxStorage=16*1024*1024;
constexpr int maxContent=10*1024*1024;
QByteArray hash(const QByteArray& bytes) {
    return QCryptographicHash::hash(bytes,QCryptographicHash::Sha256).toHex();
}
bool validId(const QString& id) {
    static const QRegularExpression pattern("^[a-f0-9]{64}\\z");
    return pattern.match(id).hasMatch();
}
bool scriptName(const QString& path) {
    static const QRegularExpression pattern("^script/[a-zA-Z0-9_.-]+\\.lua\\z");
    return path.size()<=128 && pattern.match(path).hasMatch() && managedResourcePath(path);
}
QByteArray read(const QString& path,int limit,const QByteArray& expected={}) {
    validateResourceLocation(path);
    QFile file(path);
    if(!QFileInfo(path).isFile() || !file.open(QIODevice::ReadOnly) || file.size()>limit)
        throw std::runtime_error("replay cache unavailable");
    const auto bytes=file.read(limit+1);
    if(file.error()!=QFileDevice::NoError || bytes.size()>limit || (!expected.isEmpty() && hash(bytes)!=expected))
        throw std::runtime_error("replay cache invalid");
    return bytes;
}
QByteArray manifest(const QString& root) {
    const auto id=QFileInfo(root).fileName();
    if(!validId(id))throw std::runtime_error("invalid snapshot");
    return read(root+"/manifest.sha256",32*1024*1024,id.toLatin1());
}
Scripts merged(const QByteArray& base,const QByteArray& extra) {
    auto files=resourceScriptChecksums(base,false);
    files.insert(resourceScriptChecksums(extra,true));
    return files;
}
QJsonObject stateFor(const QString& home,const QString& base,const QString& extra) {
    const auto state=QJsonDocument::fromJson(read(home+"/active.json",16384)).object();
    if(state["snapshot"]!=QFileInfo(base).fileName() || state["superPreSnapshot"]!=QFileInfo(extra).fileName())
        throw std::runtime_error("resource selection changed");
    return state;
}
QString archivePath(const QString& home,int slot) {
    return home+"/replay-scripts/history-v1-"+QString::number(slot)+".json";
}
struct Version {
    QString base,extra;
    Scripts files;
};
QList<Version> restore(const QString& home,const QJsonObject& index) {
    QList<Version> versions;
    const auto slot=index["slot"].toInt(-1);
    const auto id=index["sha256"].toString();
    if((slot!=0 && slot!=1) || !validId(id))return {};
    const auto bytes=read(archivePath(home,slot),maxStorage,id.toLatin1());
    const auto data=QJsonDocument::fromJson(bytes).object();
    const auto entries=data["versions"].toArray();
    const auto blobs=data["content"].toObject();
    if(entries.size()>maxVersions || blobs.size()>maxFiles)return {};
    int size=0;
    Scripts verified;
    for(auto it=blobs.begin();it!=blobs.end();++it) {
        const auto content=QByteArray::fromBase64(it.value().toString().toLatin1(),QByteArray::AbortOnBase64DecodingErrors);
        size+=int(content.size());
        if(content.isEmpty() || content.size()>maxScript || size>maxContent || hash(content)!=it.key().toLatin1())return {};
        verified.insert(it.key(),content);
    }
    int count=0;
    for(const auto& entry:entries) {
        const auto item=entry.toObject();
        Version version{item["base"].toString(),item["extra"].toString(),{}};
        const auto files=item["scripts"].toObject();
        if(!validId(version.base) || !validId(version.extra) || files.isEmpty())return {};
        QSet<QString> seen;
        for(auto it=files.begin();it!=files.end();++it) {
            const auto name=it.key().toCaseFolded();
            const auto digest=it.value().toString();
            if(++count>maxFiles || !scriptName(it.key()) || seen.contains(name) || !verified.contains(digest))return {};
            seen.insert(name);
            version.files.insert(it.key(),verified.value(digest));
        }
        versions.append(version);
    }
    return versions;
}
QJsonObject store(const QString& home,int slot,const QList<Version>& versions) {
    QJsonObject blobs;
    QJsonArray entries;
    int size=0,count=0;
    for(const auto& version:versions) {
        if(entries.size()>=maxVersions || count+version.files.size()>maxFiles)break;
        QJsonObject files,additional;
        for(auto it=version.files.begin();it!=version.files.end();++it) {
            const auto digest=QString::fromLatin1(hash(it.value()));
            if(!blobs.contains(digest) && !additional.contains(digest)) {
                size+=int(it.value().size());
                if(size>maxContent)break;
                additional.insert(digest,QString::fromLatin1(it.value().toBase64()));
            }
            files.insert(it.key(),digest);
        }
        if(size>maxContent)break;
        for(auto it=additional.begin();it!=additional.end();++it)blobs.insert(it.key(),it.value());
        count+=int(files.size());
        entries.append(QJsonObject{{"base",version.base},{"extra",version.extra},{"scripts",files}});
    }
    if(entries.isEmpty())return {};
    const auto bytes=QJsonDocument(QJsonObject{{"versions",entries},{"content",blobs}}).toJson(QJsonDocument::Compact);
    const auto path=archivePath(home,slot);
    validateResourceLocation(path);
    QSaveFile file(path);
    if(bytes.size()>maxStorage || !QDir().mkpath(QFileInfo(path).path()) || !file.open(QIODevice::WriteOnly)
        || file.write(bytes)!=bytes.size() || !file.commit())return {};
    return {{"slot",slot},{"sha256",QString::fromLatin1(hash(bytes))}};
}
}
QString procedureFile(const QString& home) {
    return home+"/replay-scripts/30.8/"+procedurePath;
}
bool hasProcedure(const QString& home) {
    try {return !read(procedureFile(home),maxScript,procedureHash).isEmpty();}
    catch(const std::exception&) {return false;}
}
QString managedHome(const QString& base,const QString& extra) {
    QDir parent=QFileInfo(base).dir();
    if(!validId(QFileInfo(base).fileName()) || !validId(QFileInfo(extra).fileName())
       || parent.dirName()!="versions" || !parent.cdUp()
       || QFileInfo(extra).absolutePath()!=parent.filePath("super-pre"))return {};
    return parent.absolutePath();
}
QJsonObject preserve(const QString& home,const QString& base,const QString& extra,
                     const QByteArray& nextBase,const QByteArray& nextExtra) {
    if(home!=managedHome(base,extra) || home.isEmpty())return {};
    const auto old=stateFor(home,base,extra)["replayHistory"].toObject();
    if(QFileInfo(base).fileName()==QString::fromLatin1(hash(nextBase))
        && QFileInfo(extra).fileName()==QString::fromLatin1(hash(nextExtra)))return old;
    const auto formal=resourceScriptChecksums(manifest(base),false);
    const auto expansion=resourceScriptChecksums(manifest(extra),true);
    auto previous=formal;
    previous.insert(expansion);
    const auto next=merged(nextBase,nextExtra);
    if(previous==next)return old;

    // 按引擎优先级合并正式和超先行，只归档将被替换的脚本，删除覆盖时也保留原值。
    Scripts delta;
    int size=0;
    for(auto it=previous.begin();it!=previous.end();++it) {
        if(it.value()==next.value(it.key()))continue;
        if(!scriptName(it.key()) || delta.size()>=maxFiles)return {};
        const auto root=expansion.contains(it.key())?extra+"/expansions":base;
        const auto bytes=read(root+"/"+it.key(),maxScript,it.value());
        size+=int(bytes.size());
        if(bytes.isEmpty() || size>maxContent)return {};
        delta.insert(it.key(),bytes);
    }
    if(delta.isEmpty())return old;
    QList<Version> earlier;
    try {earlier=restore(home,old);} catch(const std::exception&) {qWarning("忽略损坏的录像脚本历史");}
    QList<Version> versions{{QFileInfo(base).fileName(),QFileInfo(extra).fileName(),delta}};
    for(auto& version:earlier) {
        // 旧差量相对上一次快照。先补上本次变化，保留更早版本自己的内容，再去掉已恢复原值的项。
        auto files=delta;
        files.insert(version.files);
        for(auto it=files.begin();it!=files.end();) {
            if(hash(it.value())==next.value(it.key()))it=files.erase(it);
            else ++it;
        }
        if(files.isEmpty() || std::any_of(versions.cbegin(),versions.cend(),[&](const Version& v){return v.files==files;}))continue;
        version.files=std::move(files);
        versions.append(version);
    }
    // 双槽写入。切 active.json 失败时，上一份索引仍可读取完整的旧槽。
    return store(home,old["slot"].toInt(-1)==0?1:0,versions);
}
QList<Overlay> prepare(const QString& base,const QString& extra,const QString& legacy) {
    QList<Overlay> overlays;
    const auto home=managedHome(base,extra);
    if(home.isEmpty())return {};
    Scripts current;
    QJsonObject state;
    try {
        state=stateFor(home,base,extra);
        current=merged(manifest(base),manifest(extra));
    } catch(const std::exception&) {return {};}
    QList<Scripts> distinct;
    auto append=[&](Scripts scripts) {
        for(auto it=scripts.begin();it!=scripts.end();) {
            if(hash(it.value())==current.value(it.key()))it=scripts.erase(it);
            else ++it;
        }
        if(scripts.isEmpty() || distinct.contains(scripts))return;
        // 只写入验过摘要的文件，不把缓存目录中额外的 Lua 或链接暴露给引擎。
        auto overlay=std::make_shared<QTemporaryDir>(QDir::tempPath()+"/SideraReplay-XXXXXX");
        if(!overlay->isValid() || !QDir().mkpath(overlay->filePath("expansions/script")))return;
        for(auto it=scripts.begin();it!=scripts.end();++it) {
            QFile file(overlay->filePath("expansions/"+it.key()));
            if(!file.open(QIODevice::WriteOnly|QIODevice::NewOnly) || file.write(it.value())!=it.value().size() || !file.flush())return;
        }
        distinct.append(scripts);
        overlays.append(overlay);
    };
    try {
        const auto id=state["replaySnapshot"].toString();
        if(validId(id) && legacy==home+"/replay-scripts/"+id) {
            const auto hashes=resourceScriptChecksums(manifest(legacy),true);
            int size=0;
            Scripts files;
            for(auto it=hashes.begin();it!=hashes.end();++it) {
                if(!scriptName(it.key()) || hashes.size()>maxFiles)throw std::runtime_error("invalid replay scripts");
                const auto data=read(legacy+"/expansions/"+it.key(),maxScript,it.value());
                size+=int(data.size());
                if(data.isEmpty() || size>maxContent)throw std::runtime_error("invalid legacy script");
                files.insert(it.key(),data);
            }
            append(files);
        }
    } catch(const std::exception&) {qWarning("录像跳过未通过校验的旧融合脚本");}
    try {
        append({{"script/procedure.lua",read(procedureFile(home),maxScript,procedureHash)}});
    } catch(const std::exception&) {}
    try {
        for(const auto& version:restore(home,state["replayHistory"].toObject()))append(version.files);
    } catch(const std::exception&) {qWarning("录像跳过未通过校验的历史脚本");}
    return overlays;
}
}
