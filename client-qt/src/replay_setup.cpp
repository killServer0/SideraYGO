#include "replay_setup.h"
#include "duel_protocol.h"
#include "../../gframe/lzma/LzmaLib.h"
#include <QFile>
#include <QDir>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>

namespace sidera {
ReplayCardIds loadReplayCardIds(const QString& directory) {
    if(directory.isEmpty())return {};
    QFile file(QDir(directory).filePath("replay-card-ids.json"));
    if(!file.open(QIODevice::ReadOnly) || file.size()>1024*1024)return {};
    const auto root=QJsonDocument::fromJson(file.read(1024*1024)).object();
    if(root["version"].toInt()!=1)return {};
    ReplayCardIds ids;
    for(const auto& item:root["pairs"].toArray()) {
        const auto pair=item.toArray();
        if(pair.size()!=2)return {};
        const int old=pair[0].toInt(),current=pair[1].toInt();
        if(old<100000000 || current<=0 || current>=100000000 || ids.contains(old))return {};
        ids.insert(old,current);
    }
    return ids;
}

QList<quint32> ReplaySetup::resolveCardIds(const ReplayCardIds& ids,const std::function<bool(quint32)>& exists) {
    // 仅替换开局卡组中缺失的先行卡密。既不猜测卡名，也不改写响应或原录像。
    QList<quint32> replaced;
    if(ids.isEmpty())return replaced;
    for(auto& player:decks)for(auto& zone:player)for(auto& code:zone) {
        if(code<100000000)continue;
        const auto replacement=ids.value(code);
        if(replacement && !exists(code) && exists(replacement)) {
            replaced.append(code);
            code=replacement;
        }
    }
    return replaced;
}

ReplaySetup readReplaySetup(const QString& file) {
    constexpr int fileLimit=2*1024*1024;
    constexpr int bodyLimit=0x80000;
    QFile f(file);
    if(!f.open(QIODevice::ReadOnly) || f.size()>fileLimit)throw wire::Error("无法读取录像或文件过大");
    const auto bytes=f.read(fileLimit+1);
    if(bytes.size()!=f.size() || bytes.size()>fileLimit)throw wire::Error("录像读取不完整或文件过大");

    ReplaySetup setup;
    wire::Reader header(bytes);
    setup.magic=header.u32();
    const auto version=header.u32(),flags=header.u32();
    setup.seed=header.u32();
    const auto size=header.u32();
    setup.startTime=header.u32();
    const auto props=header.take(8);
    if((setup.magic!=0x31707279 && setup.magic!=0x32707279) || version<0x12d0
        || (version>=0x1353 && !(flags&16)) || (flags&~17u))
        throw wire::Error("不支持此录像格式，目前支持单人对战 YRP1 / YRP2");
    if(setup.magic==0x32707279) {
        for(auto& value:setup.seeds)value=header.u32();
        if(header.u32()>1 || header.u32() || header.u32() || header.u32())
            throw wire::Error("录像扩展头不受支持");
    }
    QByteArray body=header.take(header.left());
    if(flags&1) {
        if(!size || size>bodyLimit || quint8(props[0])>=225 || qFromLittleEndian<quint32>(props.constData()+1)>64*1024*1024)
            throw wire::Error("录像压缩参数无效");
        QByteArray decoded(size,0);
        size_t dst=size,src=body.size();
        const auto result=LzmaUncompress(reinterpret_cast<unsigned char*>(decoded.data()),&dst,
            reinterpret_cast<const unsigned char*>(body.constData()),&src,
            reinterpret_cast<const unsigned char*>(props.constData()),5);
        if(result!=SZ_OK || dst!=size)throw wire::Error("录像解压失败");
        body=decoded;
    }
    if(body.size()>bodyLimit)throw wire::Error("录像内容过大");
    wire::Reader r(body);
    setup.first=wire::text(r.take(40));
    setup.second=wire::text(r.take(40));
    setup.lp=r.i32();setup.hand=r.i32();setup.draw=r.i32();setup.options=r.u32();
    if(setup.lp<=0 || setup.hand<0 || setup.hand>100 || setup.draw<0 || setup.draw>100 || (setup.options&0x20))
        throw wire::Error("录像决斗参数不受支持");
    for(auto& player:setup.decks)for(auto& deck:player) {
        const auto count=r.u32();
        if(count>100)throw wire::Error("录像卡组数量无效");
        for(quint32 i=0;i<count;++i)deck.append(r.u32());
    }
    setup.actions=r.take(r.left());
    return setup;
}
}
