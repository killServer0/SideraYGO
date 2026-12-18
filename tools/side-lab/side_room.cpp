#include "side_room.h"
#include "duel_protocol.h"
#include <QFileInfo>

using namespace sidera;

SideRoom::SideRoom(ClientController& client,const QString& root,const QString& extra,
                   const QString& scripts,const QString& profile)
    : session_(client.duelSession()),engine_(replay_) {
    // 只用卡库里实际存在的卡。副卡组混入额外怪兽，便于检查自动归区。
    auto cards=[&](int type,int subtype,int count) {
        QList<quint32> ids;
        QSet<QString> names;
        for(const auto& row:client.deckSearch({},{{"type",type},{"subtype",subtype}})) {
            const auto card=row.toMap();
            const auto name=card.value("name").toString();
            if(name.isEmpty() || names.contains(name))continue;
            names.insert(name);
            ids.append(card.value("code").toUInt());
            if(ids.size()==count)break;
        }
        return ids;
    };
    const auto monsters=cards(1,0x20,36),spells=cards(2,-1,24),traps=cards(4,-1,12);
    const auto other=cards(1,0x40|0x2000|0x800000|0x4000000,18);
    sample_.zones[0]=monsters.mid(0,22)+spells.mid(0,12)+traps.mid(0,6)
                    +monsters.mid(22,12)+spells.mid(12,6)+traps.mid(6,2);
    sample_.zones[1]=other.mid(0,15);
    sample_.zones[2]=monsters.mid(34)+spells.mid(18)+traps.mid(8)+other.mid(15);

    replay_.cardType=session_.cardType;
    engine_.setDataRoot(root,extra,scripts);
    engine_.setPlayerRoot(profile);
    connect(&engine_,&EngineService::changed,this,&SideRoom::changed);
    connect(&engine_,&EngineService::replayFailed,this,[this]{
        fail(QStringLiteral("当前卡库和脚本无法还原这份录像。"));
    });
    connect(&engine_,&EngineService::replayAvailable,this,[this](const QUrl& url){
        replay_.seekReplay(replay_.replayLength());
        // 只读回放模型记录的公开事件，不读取初始牌表、起手或盖卡。
        for(int seat:{0,1})recorded_[seat]=replay_.state().publicCodes[seat];
        replay_.leave();
        replayName_=QFileInfo(url.toLocalFile()).completeBaseName();
        emit changed();
        emit replayReady();
    });

    connect(&server_,&QTcpServer::newConnection,this,[this]{
        peer_=server_.nextPendingConnection();
        server_.close();
        // 本机房间只回显自己发送的聊天，走与联机相同的收发协议。
        connect(peer_,&QTcpSocket::readyRead,peer_,[socket=peer_]{
            while(socket->bytesAvailable()>=2) {
                const auto size=qFromLittleEndian<quint16>(socket->peek(2).constData());
                if(socket->bytesAvailable()<size+2)return;
                const auto packet=socket->read(size+2);
                if(size && packet[2]==0x16)
                    socket->write(wire::packet(0x19,QByteArray(2,0)+packet.mid(3)));
            }
        });
        QByteArray match(20,0);
        match[5]=1;
        peer_->write(wire::packet(0x12,match)+wire::packet(0x13,QByteArray(1,0))
            +wire::packet(0x20,wire::utf16(QStringLiteral("星海旅人"),20)+char(0))
            +wire::packet(0x20,wire::utf16(QStringLiteral("月下观星者"),20)+char(1)));
    });
    connect(&session_,&DuelSession::changed,this,&SideRoom::advance,Qt::QueuedConnection);
}

bool SideRoom::fail(const QString& error) {
    starting_=joining_=false;
    error_=error;
    emit changed();
    return false;
}

void SideRoom::loadReplay(const QUrl& file) {
    if(busy())return;
    error_.clear();
    if(!engine_.openReplay(file))fail(QStringLiteral("无法读取录像。"));
}

bool SideRoom::start(int size,const QUrl& file,int opponent,bool third) {
    if(busy())return false;
    DeckList deck=sample_;
    QString error;
    if(!file.isEmpty()) {
        if(!DeckList::read(file,deck,error))return fail(error);
    } else {
        if(deck.zones[0].size()!=60 || deck.zones[1].size()!=15 || deck.zones[2].size()!=15)
            return fail(QStringLiteral("请先准备完整卡库。"));
        deck.zones[0].resize(size==60?60:40);
    }
    if(const auto issue=deck.validate();!issue.isEmpty())return fail(issue);
    for(int zone:{0,1,2})for(auto code:deck.zones[zone]) {
        const auto type=session_.cardType(code);
        const bool extra=type&(0x40|0x2000|0x800000|0x4000000);
        if((type&0x4000) || (type && zone<2 && extra!=(zone==1)))
            return fail(QStringLiteral("请检查主卡组和额外卡组的卡片类型。"));
    }
    if(opponent==0)public_=sample_.zones[0].mid(0,7)+sample_.zones[1].mid(0,3);
    else if(opponent==1)public_=sample_.zones[0]+sample_.zones[1];
    else if(opponent==2 || opponent==3)public_=recorded_[opponent-2];
    else public_.clear();

    session_.leave();
    if(peer_) {peer_->deleteLater();peer_=nullptr;}
    server_.close();
    error_.clear();
    base_=deck;
    third_=third && file.isEmpty();
    if(!server_.listen(QHostAddress::LocalHost,0)
       || !session_.join("127.0.0.1",server_.serverPort(),"SideLab",{}))
        return fail(QStringLiteral("无法连接本机测试房间。"));
    joining_=starting_=true;
    emit changed();
    return true;
}

void SideRoom::advance() {
    if(!starting_)return;
    if(!session_.active()) {fail(QStringLiteral("测试房间已断开，请重置场景。"));return;}
    if(joining_ && session_.joined() && !session_.observer()) {
        joining_=false;
        if(!session_.submitDeckData(base_.data())) {fail(session_.error());return;}
        game();
        return;
    }
    if(!session_.siding() || session_.sideSubmitted())return;
    if(third_) {
        third_=false;
        auto exchanged=base_;
        std::swap(exchanged.zones[0].first(),exchanged.zones[2].first());
        if(!session_.submitDeckData(exchanged.data())) {fail(session_.error());return;}
        game();
        return;
    }
    starting_=false;
    emit changed();
}

void SideRoom::game() {
    QByteArray start=QByteArray::fromHex("040005401f0000401f0000");
    wire::u16(start,quint16(base_.zones[0].size()));
    wire::u16(start,quint16(base_.zones[1].size()));
    wire::u16(start,60);
    wire::u16(start,15);
    auto packets=wire::packet(0x15)+wire::packet(1,start);
    // 公开记录由新到旧保存。按时间正序回送，位置 0 不改变任何实际区域。
    for(qsizetype end=public_.size();end>0;) {
        const int count=int(qMin<qsizetype>(end,255));
        QByteArray reveal=QByteArray::fromHex("1f0001");
        wire::u8(reveal,count);
        for(int i=0;i<count;++i) {
            wire::u32(reveal,public_[--end]);
            wire::u8(reveal,1);
            wire::u16(reveal,0);
        }
        packets+=wire::packet(1,reveal);
    }
    peer_->write(packets+wire::packet(7));
}

void SideRoom::respond(bool accept) {
    if(busy() || !peer_ || !session_.sideSubmitted())return;
    starting_=true;
    emit changed();
    if(accept)game();
    else peer_->write(wire::packet(2,QByteArray::fromHex("0300000000000000")));
}
