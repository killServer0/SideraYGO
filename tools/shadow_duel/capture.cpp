#include "config.h"
#include "single_duel.h"
#include "data_manager.h"
#include "ocgcore/duel.h"
#include "ocgcore/effect.h"
#include <QCoreApplication>
#include <QJsonDocument>
#include <QJsonObject>
#include <QJsonArray>
#include <random>
#include <iostream>
#include "content.h"
#include "replay_setup.h"
#include "duel_protocol.h"
using namespace sidera;
unsigned int enable_log=0;
static QList<QByteArray> inbox[2];
static int collectPacket(bufferevent* dst,const void* mem,size_t size) {
    auto* b=static_cast<const char*>(mem);
    const int side=int(reinterpret_cast<intptr_t>(dst))-1;
    if(side>=0 && side<2 && size>3 && quint8(b[2])==STOC_GAME_MSG)inbox[side].append(QByteArray(b+3,int(size)-3));
    return 0;
}
#define bufferevent_write collectPacket
#include "gframe/single_duel.cpp"
#undef bufferevent_write
namespace ygo {
unsigned char NetServer::net_server_write[SIZE_NETWORK_BUFFER];
size_t NetServer::last_sent;
void NetServer::StopServer(){}
void NetServer::StopListen(){}
void NetServer::StopBroadcast(){}
void NetServer::DisconnectPlayer(DuelPlayer*){}
size_t NetServer::CreateChatPacket(unsigned char*,int,unsigned char*,uint16_t){return 0;}
struct Room:SingleDuel {
    DuelPlayer slots_[2]{};
    Room():SingleDuel(false){
        host_info.time_limit=0;
        for(int p=0;p<2;++p) {
            players[p]=pplayer[p]=&slots_[p];slots_[p].type=p;
            slots_[p].bev=reinterpret_cast<bufferevent*>(intptr_t(1+p));
            inbox[p].clear();
        }
    }
    ~Room(){if(pduel)end_duel(pduel);}
    void EndDuel() override {}
};
}
static const auto& db=ygo::dataManager.GetDataTable();
static bool coreFailure=false;
uint32_t coreLog(intptr_t,uint32_t type){if(type==1)coreFailure=true;return 0;}

// 两路消息只经过服务器自身的脱敏，录像响应只交给裁判核心。
struct Stream {
    QByteArray bytes;
    void receive(const QByteArray& packet) {
        bytes+=wire::integer(packet.size());
        bytes+=packet;
    }
};

static QJsonObject audit(const QString& file,const ReplayCardIds& ids) {
    coreFailure=false;
    auto setup=readReplaySetup(file);
    setup.resolveCardIds(ids,[](quint32 c){return db.find(c)!=db.end();});
    for(auto& decks:setup.decks)for(auto& deck:decks)for(auto c:deck)if(!db.count(c))throw 10;
    wire::Reader r(setup.actions);
    QVector<QByteArray> responses;
    while(r.left()){int n=r.u8();if(!n || n>SIZE_RETURN_VALUE)throw 12;responses.append(r.take(n));}
    std::mt19937 rng(setup.seed);
    auto game=std::make_unique<ygo::Room>();
    auto h=game->pduel=setup.magic==0x32707279?create_duel_v2(setup.seeds):create_duel(rng());
    if(!h)throw 13;
    Stream views[2];
    for(int p=0;p<2;++p) {
        set_player_info(h,p,setup.lp,setup.hand,setup.draw);
        for(int z:{0,1})for(auto c:setup.decks[p][z])new_card(h,c,p,p,z?64:1,0,8);
    }
    for(int p=0;p<2;++p){
        QByteArray start;
        wire::u8(start,4);wire::u8(start,p);wire::u8(start,(setup.options>>16)&255);
        wire::u32(start,setup.lp);wire::u32(start,setup.lp);
        for(int i:{0,1})for(int z:{1,64})wire::u16(start,query_field_count(h,i,z));
        views[p].receive(start);game->RefreshExtra(p);
    }
    start_duel(h,setup.options);
    int response=0;bool complete=false,win=false;
    QJsonArray truth;
    QByteArray buffer(2*1024*1024,0);
    for(int step=0;step<200000;++step) {
        const auto result=uint32_t(process(h));
        if(coreFailure || !engine::contentError().isEmpty())throw 14;
        const int length=result&PROCESSOR_BUFFER_LEN;
        if(length>buffer.size() || get_message(h,reinterpret_cast<byte*>(buffer.data()))!=length)throw 15;
        if(!length && !(result&(PROCESSOR_END|PROCESSOR_WAITING)))continue;
        int stop=0;
        if(length){
            if(quint8(buffer[0])==MSG_RETRY)throw 11;
            stop=game->Analyze(reinterpret_cast<unsigned char*>(buffer.data()),length);
        }
        for(int p=0;p<2;++p){
            for(auto& b:inbox[p]){
                if(!p && quint8(b[0])==MSG_DRAW){
                    const auto& units=reinterpret_cast<duel*>(h)->game_field->core.units;
                    int code=-1,reason=0;bool effect=false;
                    if(!units.empty() && units.front().type==PROCESSOR_DRAW && units.front().step==1) {
                        const auto& u=units.front();
                        reason=int(u.arg1);
                        effect=u.peffect!=nullptr;
                        code=effect?-1:0;
                        if(effect && u.peffect->get_handler())code=u.peffect->get_handler()->data.code;
                    }
                    truth.append(QJsonObject{{"actual",code},{"effect",effect},{"reason",reason},{"p",int(quint8(b[1]))},{"n",int(quint8(b[2]))}});
                }
                views[p].receive(b);
            }
            inbox[p].clear();
        }
        if(stop==2 || (result&PROCESSOR_END)) {win=stop==2;complete=true;break;}
        if(stop==1) {
            if(response==responses.size()){complete=true;break;}
            QByteArray answer(SIZE_RETURN_VALUE,0);const auto& rec=responses[response++];
            std::memcpy(answer.data(),rec.constData(),rec.size());
            set_responseb(h,reinterpret_cast<byte*>(answer.data()));
        }
    }
    if(!complete || response!=responses.size())throw 16;
    return {{"status",0},{"win",win},{"draws",truth},
        {"a",QString::fromLatin1(views[0].bytes.toBase64())},{"b",QString::fromLatin1(views[1].bytes.toBase64())}};
}
int main(int argc,char** argv) {
    QCoreApplication app(argc,argv);
    const auto args=app.arguments();
    if(args.size()!=6)return 3;
    const QString root=args[1],superPre=args[2];
    try {
        engine::loadContent(root,superPre,args[4]=="legacy"?args[5]:QString(),args[4]=="formal");
        const auto ids=loadReplayCardIds(args[3]);
        set_card_reader(ygo::DataManager::CardReader);
        set_script_reader(ygo::DataManager::ScriptReaderEx);
        set_message_handler(coreLog);
        std::string line;
        while(std::getline(std::cin,line)) {
            QJsonObject out;
            try{out=audit(QString::fromUtf8(line.data(),int(line.size())),ids);}
            catch(int e){out={{"status",e}};}
            catch(const std::exception& e){out={{"status",99}};}
            out["restart"]=!engine::contentError().isEmpty();
            std::cout<<QJsonDocument(out).toJson(QJsonDocument::Compact).constData()<<std::endl;
            if(!engine::contentError().isEmpty())break;
        }
    } catch(...) {return 4;}
    return 0;
}
