#include "continuous.h"
#include "duel_journal.h"
#include <QCoreApplication>
#include <QElapsedTimer>
#include <QFile>

using namespace sidera;
using namespace sidera::engine;
unsigned int enable_log=0;
namespace {
const auto& db=ygo::dataManager.GetDataTable();
constexpr int StartPacket=4; // 由房间发出，核心本身没有对应常量。

QJsonObject evaluate(const QByteArray& packets,const QString& mode,const DuelJournal::CardInfo& scripts) {
    QElapsedTimer clock;
    clock.start();
    wire::Reader stream(packets);
    DuelState state;
    state.cardType=[](quint32 code){auto it=db.find(code);return it==db.end()?0u:it->second.type;};
    DuelJournal journal;
    const bool continuous=mode=="continuous" || mode=="disclosures";
    Continuous live;
    SnapshotProbe snapshot;
    qint64 trialTime=0;
    int checkpoints=0;
    QMap<int,int> chains,indices;
    QJsonArray draws;
    int hidden=0,trials=0;
    bool early=false;
    while(stream.left()) {
        const auto bytes=stream.take(stream.i32());
        if(bytes.isEmpty())throw 33;
        const int msg=quint8(bytes[0]);
        if(msg==MSG_RETRY)throw 11;
        if((msg>=10 && msg<=26) || msg==132 || (msg>=140 && msg<=143) || msg==163 || msg==164 || msg==170)continue;
        const auto before=state;
        try {state.apply(bytes);}catch(...){throw 1000+msg;}
        if(msg==StartPacket) {
            state.rememberOpponentHand=true;
            state.setHandInference(false);
        }
        journal.record(bytes,state,1,&scripts);
        if(mode=="disclosures")live.observe(msg,bytes,state);
        if(msg==MSG_CHAINING && state.turn) {
            const auto row=journal.entries().last().toMap();
            chains.insert(row["serial"].toInt(),row["source"].toInt());
        }
        if(mode!="ondemand") {
            if(msg==MSG_CHAIN_END)live.endChain();
            const bool boundary=msg==StartPacket || msg==MSG_NEW_TURN || msg==MSG_NEW_PHASE;
            const bool trigger=msg==MSG_CHAIN_SOLVED || msg==MSG_SUMMONED || msg==MSG_SPSUMMONED
                || msg==MSG_FLIPSUMMONED || msg==MSG_DAMAGE || msg==MSG_RECOVER;
            const auto events=trigger?journal.shadowEvents():QJsonObject{};
            if(boundary || !events.isEmpty()) {
                ++checkpoints;
                const auto scene=state.shadowSnapshot();
                const auto effects=journal.lingeringEffects();
                if(continuous)live.advance(scene,effects,events);
                else snapshot.request({{"scene",scene},{"effects",effects}});
            }
        }
        if(msg!=MSG_DRAW)continue;
        wire::Reader b(bytes);
        b.u8();
        const int p=b.u8(),count=b.u8();
        for(int k=0;k<count;++k) {
            auto code=b.u32();
            if(p==state.perspectivePlayer)continue;
            if(code && !(code&0x80000000u))throw 34;
            if(!code)++hidden;
        }
        b.end();
        QJsonObject draw{{"p",p},{"n",count},{"turn",state.turn},{"source",0}};
        if(!state.turn){draws.append(draw);continue;}
        const auto row=journal.entries().last().toMap();
        if(row["kind"]!="draw")throw 35;
        const int serial=row["serial"].toInt();
        indices.insert(serial,draws.size());
        const auto trial=journal.pendingTrial();
        if(!trial || trial->serials.isEmpty() || trial->serials.last()!=serial) {
            const int link=row["linkSerial"].toInt();
            draw["source"]=link?chains.value(link):row["source"].toInt();
            draws.append(draw);
            continue;
        }
        if(trial->serials.size()==1) {
            ++trials;early=false;
            const auto start=clock.nsecsElapsed();
            const auto scene=before.shadowSnapshot();
            if(continuous)trial->predictions=live.draw(scene,trial->input,early);
            else {
                auto input=trial->input;
                input["scene"]=scene;
                trial->predictions=snapshot.request(input)["draws"].toArray();
            }
            trialTime+=clock.nsecsElapsed()-start;
            journal.applyTrial(*trial);
        }
        draw["trial"]=true;
        draw["early"]=early;
        draws.append(draw);
        for(auto id:trial->serials) {
            const int index=indices.value(id,-1);
            const int back=journal.entries().size()-1-(serial-id);
            if(index<0 || back<0)throw 36;
            auto d=draws[index].toObject();
            d["source"]=journal.entries()[back].toMap()["source"].toInt();
            draws[index]=d;
        }
    }
    live.discard();snapshot.shadow.reset();
    return {{"status",0},{"us",double(clock.nsecsElapsed()/1000)},{"hidden",hidden},{"draws",draws},{"trials",trials},
            {"trialUs",double(trialTime/1000)},{"checkpoints",checkpoints},{"starts",live.starts+snapshot.starts},{"syncs",live.syncs},{"previews",live.previews},{"accepted",live.accepted},
            {"retries",live.retries},{"breaks",live.breaks},{"patches",live.patches}};
}
}

int main(int argc,char** argv) {
    QCoreApplication app(argc,argv);
    const auto args=app.arguments();
    if(args.size()!=4 || !QStringList{"baseline","continuous","disclosures","ondemand"}.contains(args[3]))return 3;
    try {
        loadContent(args[1],args[2],{},false);
        set_card_reader(ygo::DataManager::CardReader);
        set_script_reader(ygo::DataManager::ScriptReaderEx);
        set_message_handler(onMessage);
        QHash<int,QString> lua;
        DuelJournal::CardInfo scripts=[&](quint32 id)->QVariantMap {
            auto it=db.find(id);
            if(it==db.end())return {};
            if(ygo::is_alternative(id,it->second.alias))id=it->second.alias;
            if(!lua.contains(id)) {
                lua.insert(id,{});
                for(const auto& dir:{args[2]+"/expansions",args[1]}) {
                    QFile file(dir+"/script/c"+QString::number(id)+".lua");
                    if(file.open(QFile::ReadOnly)){lua[id]=QString::fromUtf8(file.readAll());break;}
                }
            }
            return {{"script",lua.value(id)}};
        };
        std::string line;
        while(std::getline(std::cin,line)) {
            QJsonObject result;
            failed=false;
            try {result=evaluate(QByteArray::fromBase64(QByteArray::fromStdString(line)),args[3],scripts);}
            catch(int status){result={{"status",status}};}
            catch(const std::exception&){result={{"status",99}};}
            result["restart"]=!contentError().isEmpty();
            std::cout<<QJsonDocument(result).toJson(QJsonDocument::Compact).constData()<<std::endl;
            if(!contentError().isEmpty())break;
        }
    } catch(...) {return 4;}
}
