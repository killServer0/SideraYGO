#include "duel_session.h"
#include <QJsonObject>
#include <QSet>

namespace sidera {
namespace {
bool stillHere(const DuelState& state,const QVariantMap& option) {
    const auto id=option.value("instance").toInt();
    if(!id || state.instanceAt(option.value("player").toInt(),option.value("location").toInt(),
                               option.value("sequence").toInt())!=id)return false;
    const auto card=state.card(id);
    return !card.value("inferred").toBool() && !card.value("viewLocked").toBool()
        && card.value("code").toUInt()==option.value("code").toUInt();
}
}

bool DuelSession::previewSummon(const QVariantMap& action,const QByteArray& command) {
    // 只拦截主阶段的特殊召唤指令。效果发动、通常召唤和连锁响应不经过这里。
    if(command.size()!=4 || qFromLittleEndian<quint16>(command.constData())!=1 || probeRoot_.isEmpty() || !materialInfo
        || !state_.started || state_.turnPlayer!=selectingPlayer_ || replayMode_
        || action.value("player").toInt()!=selectingPlayer_ || !stillHere(state_,action))return false;
    const int zone=action.value("location").toInt();
    if(zone!=2 && zone!=16 && zone!=32 && zone!=64)return false;
    const int code=action.value("code").toInt();
    // 仅用于跳过无关的普通召唤手续。候选和限制全部由引擎计算。
    const auto script=materialInfo(code).value("script").toString();
    if(!script.contains("EFFECT_SPSUMMON_PROC") || !script.contains("Select"))return false;
    auto scene=state_.shadowSnapshot();
    scene["summon"]=action.value("instance").toInt();
    scene["code"]=code;

    clearRequest();
    summonDraft_.action=action;
    summonDraft_.command=command;
    // 试算期间屏蔽重复点选，仍允许立即右键撤回。保留服务器的原始 idle 问题。
    request_={{"serial",serial_},{"message",11},{"options",QVariantList{}},{"min",1},{"max",1},
              {"cancelable",true},{"summonPending",true},{"actingPlayer",selectingPlayer_^state_.perspectivePlayer}};
    runChoiceProbe("--summon-probe",scene,[this](bool ok,const QByteArray& output){
        if(!active_ || !request_.value("summonPending").toBool())return;
        if(ok && showSummonChoice(QByteArray::fromBase64(output)))return;
        // 旧引擎、非选卡问题或本身可取消的手续继续走原路径。
        commitSummon({});
    });
    emit requestChanged();emit changed();
    return true;
}

bool DuelSession::showSummonChoice(const QByteArray& result) {
    // 在本地核对已知实例，不通过 located() 把试算结果写回实战身份。
    if(result.size()<10 || result.size()>10+255*8)return false;
    wire::Reader r(result);
    const auto hint=r.u32();
    if(r.u8()!=15 || r.u8()!=selectingPlayer_ || r.u8()!=0)return false;
    const int min=r.u8(),max=r.u8(),count=r.u8();
    if(!min || min>max || max>count || r.left()!=count*8)return false;
    QSet<int> seen;
    QVariantList options;
    for(int i=0;i<count;++i) {
        const auto code=r.u32();
        const int p=r.u8(),zone=r.u8(),slot=r.u8(),sub=r.u8();
        if(!code || p>1 || (zone!=2 && zone!=4 && zone!=8 && zone!=16 && zone!=32 && zone!=64))return false;
        const int id=state_.instanceAt(p,zone,slot);
        QVariantMap item{{"player",p},{"relativePlayer",p^state_.perspectivePlayer},{"location",zone},
                         {"sequence",slot},{"sub",sub},{"instance",id},{"code",code},{"index",i}};
        if(seen.contains(id) || !stillHere(state_,item))return false;
        if(p!=selectingPlayer_ && (zone==2 || state_.card(id).value("faceDown").toBool()))return false;
        seen.insert(id);
        item["label"]=name(code);
        options.append(item);
    }
    auto& draft=summonDraft_;
    draft.min=min;draft.max=max;draft.hint=hint;draft.options=options;
    ++serial_;
    requestMessage_=15;
    selectionHint_=hint;
    for(int i=0;i<count;++i)responses_.append(QByteArray(1,char(i)));
    publishRequest(QStringLiteral("选择 %1–%2 张卡").arg(min).arg(max),options,min,max,true,"cards",{{"summonPreview",true}});
    emit changed();
    return true;
}

void DuelSession::commitSummon(const QVariantList& choices) {
    auto draft=summonDraft_;
    if(!stillHere(state_,draft.action)) {
        cancelRequest(serial_);return;
    }
    for(const auto& choice:choices) {
        const auto item=draft.options.at(choice.toInt()).toMap();
        if(!stillHere(state_,item)){cancelRequest(serial_);return;}
        draft.selected.append(item.value("instance").toInt());
    }
    requestMessage_=11;
    const auto next=summonStep(draft.action);
    send(1,draft.command);
    timePlayer_=-1;
    clearRequest();
    nextSynchro_=next;
    if(!draft.selected.isEmpty()) {
        draft.command.clear();
        summonDraft_=draft;
    }
    emit changed();
}

bool DuelSession::matchSummonChoice(const SummonDraft& draft,const QVariantList& options,int min,int max) {
    if(selectingPlayer_!=draft.action.value("player").toInt() || !stillHere(state_,draft.action)
        || draft.hint!=selectionHint_ || min!=draft.min || max!=draft.max || options.size()!=draft.options.size())return false;
    // 同卡名、同卡号仍可能有多个实例。整个候选集合一致才按服务器的新下标回填。
    QHash<int,int> indices;
    for(const auto& value:options) {
        const auto item=value.toMap();
        const int id=item.value("instance").toInt();
        if(!id || indices.contains(id))return false;
        indices.insert(id,item.value("index").toInt());
    }
    for(const auto& value:draft.options) {
        const auto old=value.toMap();
        const auto index=indices.value(old.value("instance").toInt(),-1);
        if(index<0 || !stillHere(state_,old))return false;
        const auto current=options[index].toMap();
        if(current.value("code")!=old.value("code") || current.value("player")!=old.value("player")
            || current.value("location")!=old.value("location") || current.value("sequence")!=old.value("sequence"))return false;
    }
    QByteArray response;
    wire::u8(response,int(draft.selected.size()));
    for(int id:draft.selected)wire::u8(response,indices.value(id));
    // 此时 request_ 已清空，练习不会为自动补交的第二包新增撤销点。
    selectionHint_=0;
    send(1,response);
    return true;
}
}
