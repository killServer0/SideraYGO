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

bool ChatAnchor::advance(int event) {
    switch(event) {
    case 4: *this={};break;
    case 40: ++turn;phase=0;occurrences.clear();break;
    case 41: ++phase;occurrences.clear();break;
    case 5:case 50:case 53:case 54:case 60:case 61:case 62:case 63:case 64:case 65:
    case 70:case 71:case 72:case 73:case 74:case 75:case 76:
    case 90:case 91:case 92:case 94:case 110:case 111:case 113:case 114:break;
    default:return false;
    }
    kind=event;ordinal=++occurrences[event];
    return true;
}
quint64 ChatAnchor::key() const {
    return quint64(turn)<<44 | quint64(phase)<<28 | quint64(kind)<<20 | quint64(ordinal);
}

namespace {
constexpr int chatLimit=1024*1024;
constexpr auto chatMagic="SIDCHAT1";
// 压缩流后、可选的聊天尾段前保存比赛 UUID 和局次。旧客户端仍能直接读到聊天。
constexpr auto gameMagic="SIDGAME1";
constexpr int gameSize=16+4+8;
int chatOffset(const QByteArray& bytes) {
    if(bytes.size()<45 || !(bytes[8]&1) || !bytes.endsWith(chatMagic))return -1;
    const auto length=qFromLittleEndian<quint32>(bytes.constData()+bytes.size()-12);
    if(!length || length>chatLimit || length+12>=bytes.size())return -1;
    const int offset=int(bytes.size()-12-length);
    return offset>(bytes.startsWith("yrp2")?80:32)?offset:-1;
}
}
QByteArray withoutReplayChat(const QByteArray& replay) {
    const int offset=chatOffset(replay);
    return offset<0?QByteArray{}:replay.left(offset);
}
QByteArray attachReplayChat(QByteArray replay,const QJsonArray& chat,ReplayGame game) {
    const bool grouped=!game.match.isNull() && game.number>0 && game.number<=100;
    if(chat.isEmpty() && !grouped)return replay;
    const int header=replay.startsWith("yrp2")?80:32;
    if(replay.size()<=header || chatOffset(replay)>=0)return replay;
    const auto payload=QJsonDocument(chat).toJson(QJsonDocument::Compact);
    if(payload.size()>chatLimit)return replay;
    // 原版按头中解压长度结束读取。未压缩 YRP 则一直读到 EOF，必须先无损压缩。
    if(!(replay[8]&1)) {
        QByteArray packed(65536,0);
        unsigned char properties[5]{};
        size_t length=packed.size(),props=5;
        const auto size=replay.size()-header;
        if(size>0x80000 || LzmaCompress(reinterpret_cast<unsigned char*>(packed.data()),&length,
            reinterpret_cast<const unsigned char*>(replay.constData()+header),size,
            properties,&props,5,1<<20,3,0,2,32,1)!=SZ_OK)return replay;
        replay.replace(24,5,reinterpret_cast<const char*>(properties),5);
        replay.truncate(header);
        replay[8]|=1;
        qToLittleEndian<quint32>(quint32(size),replay.data()+16);
        replay.append(packed.constData(),length);
    }
    if(grouped)replay+=game.match.toRfc4122()+wire::integer(game.number)+gameMagic;
    if(chat.isEmpty())return replay;
    return replay+payload+wire::integer(payload.size())+chatMagic;
}

ReplaySetup readReplaySetup(const QString& file,QByteArray* source) {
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
        // 只有位于已消费压缩流以外的完整扩展才参与回放，损坏时保留原对局。
        const int offset=chatOffset(bytes);
        const auto compressedEnd=bytes.size()-body.size()+qsizetype(src);
        const auto tail=offset>=compressedEnd ? offset : bytes.size();
        if(offset>=compressedEnd)
            setup.chat=QJsonDocument::fromJson(bytes.mid(offset,bytes.size()-offset-12)).array();
        if(tail-gameSize>=compressedEnd && bytes.mid(tail-8,8)==gameMagic) {
            const auto match=QUuid::fromRfc4122(bytes.mid(tail-gameSize,16));
            const auto number=qFromLittleEndian<quint32>(bytes.constData()+tail-12);
            if(!match.isNull() && number>=1 && number<=100)setup.game={match,int(number)};
        }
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
    if(source)*source=bytes; // 索引校验与解析使用同一份内容。
    return setup;
}
}
