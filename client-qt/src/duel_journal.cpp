#include "duel_journal.h"

namespace sidera {
namespace {
// 只有表侧、可查看的实体卡可作为攻击或取对象的历史快照。
quint32 visibleCode(const DuelState& state,int p,int l,int s,int sub=0) {
    if(l!=4 && l!=8 && l!=16 && l!=32 && l!=64 && !(l&128))return 0;
    const int id=state.instanceAt(p,l,s,sub);
    if(!id)return 0;
    const auto card=state.card(id);
    if(card.value("inferred").toBool() || card.value("faceDown").toBool() || card.value("viewLocked").toBool())return 0;
    return card.value("code").toUInt();
}
void addCard(QVariantMap& row,const QString& field,quint32 code) {
    auto cards=row.value(field).toList();
    cards.append(code);
    row[field]=cards;
}
QString destination(int zone) {
    if(zone&128)return QStringLiteral("叠放");
    switch(zone) {
    case 1:return QStringLiteral("回卡组");
    case 2:return QStringLiteral("加手");
    case 16:return QStringLiteral("送墓");
    case 32:return QStringLiteral("除外");
    case 64:return QStringLiteral("回额外");
    default:return {};
    }
}
}
int DuelJournal::append(QVariantMap row) {
    changed_=true;
    row["serial"]=next_++;
    rows_.append(row);
    if(rows_.size()>500) rows_.removeFirst();
    return next_-1;
}
QVariantMap* DuelJournal::find(int serial) {
    const int index=serial-next_+int(rows_.size());
    if(index<0 || index>=rows_.size())return nullptr;
    changed_=true;
    return get_if<QVariantMap>(&rows_[index]);
}
void DuelJournal::swapView() {
    changed_=true;
    for(auto& item:rows_) {
        auto& row=get<QVariantMap>(item);
        if(row.contains("side"))row["side"]=row.value("side").toInt()^1;
        if(row.contains("recipient"))row["recipient"]=row.value("recipient").toInt()^1;
    }
}
void DuelJournal::record(const QByteArray& message,const DuelState& state,int game) {
    wire::Reader r(message);
    const int msg=r.u8();
    if(msg==4 || msg==40 || msg==5) {
        if(msg==4 && game<=1)*this={};
        links_.clear();summons_.clear();handMoves_.clear();arrivals_.clear();
        declaring_=resolving_=attack_=move_=turn_=0;battle_=damageStep_=false;
    }
    if(!state.turn)return; // 起手抽牌、载入初始场面均不入表。
    const auto side=[&](int p){return p^state.perspectivePlayer;};
    if(msg!=6 && msg!=7 && msg!=50)move_=0;
    if(msg!=6 && msg!=7 && msg!=50 && msg!=31)handMoves_.clear();
    switch(msg) {
    case 40:
        turn_=append({{"kind","turn"},{"game",qMax(1,game)},{"turn",state.turn},{"side",side(state.turnPlayer)}});
        break;
    case 41: {
        const int phase=state.phase;
        if(phase==8 || phase==16) {
            if(!battle_)append({{"kind","phase"},{"label",QStringLiteral("战斗阶段")}});
            battle_=true;
        } else if(phase==4 || phase==256 || phase==512) {
            battle_=false;attack_=0;
            const auto label=state.info().value("phaseName");
            if(phase==4) {
                if(auto* turn=find(turn_))(*turn)["phaseName"]=label;
            }
            append({{"kind","phase"},{"label",label},{"detail",phase!=256}});
        }
        break;
    }
    case 70: {
        const auto code=r.u32()&0x7fffffffu;
        r.skip(4);
        const int p=r.u8(),l=r.u8();r.u8();
        const auto desc=r.u32();
        const int n=r.u8();
        declaring_=n;
        links_[n]=append({{"kind","chain"},{"side",side(p)},{"number",n},{"source",code},
            {"from",l},{"description",desc},{"label",QStringLiteral("发动")}});
        break;
    }
    case 83: {
        auto* row=find(links_.value(declaring_));
        if(!row)break;
        const int count=r.u8();
        for(int i=0;i<count;++i) {
            const int p=r.u8(),l=r.u8(),s=r.u8(),sub=r.u8();
            addCard(*row,"cards",visibleCode(state,p,l,s,sub));
        }
        if(count)(*row)["label"]=QStringLiteral("对象");
        break;
    }
    case 71: declaring_=0;break;
    case 72: case 73: case 75: case 76: {
        const int n=r.u8();
        if(msg==72)resolving_=n;
        if(msg==73)resolving_=0;
        auto* row=find(links_.value(n));
        if(!row)break;
        if((msg==75 || msg==76) && !row->value("invalid").toBool()) {
            (*row)["invalid"]=true;
            (*row)["result"]=msg==75?QStringLiteral("发动无效"):QStringLiteral("效果无效");
            (*row)["resolving"]=false;
            // 展开时也在实际无效时点保留一行，避免看起来像是发动时就失效。
            append({{"kind","negate"},{"source",row->value("source")},{"side",row->value("side")},
                {"label",row->value("result")},{"number",n},{"detail",true}});
            break;
        }
        (*row)["resolving"]=msg==72 && !row->value("invalid").toBool();
        if(msg==73)(*row)["done"]=true;
        break;
    }
    case 74: links_.clear();declaring_=resolving_=0;break;
    case 50: {
        const auto raw=r.u32()&0x7fffffffu;
        const int p=r.u8(),l=r.u8();r.skip(2);
        const int np=r.u8(),nl=r.u8(),ns=r.u8(),pos=r.u8();
        const auto reason=r.u32();
        const auto label=destination(nl);
        if(nl==4 && l!=4)arrivals_[state.instanceAt(np,nl,ns)]=l;
        if(reason&0x1000) {
            for(int serial:summons_)if(auto* row=find(serial)) {
                (*row)["pending"]=false;(*row)["invalid"]=true;
            }
            summons_.clear();
        }
        if(!l || !nl || l==nl || label.isEmpty()) {move_=0;break;}
        // 回卡组、里侧除外等不使用录像中可见的私有卡号。检索等到公开消息再补图。
        quint32 code=0;
        if(nl==16 || (nl&128) || ((nl==32 || nl==64) && (pos&5)))
            code=visibleCode(state,np,nl,ns,pos);
        if(nl==16 && code!=raw)code=0;
        const bool cost=(reason&0x80)!=0,material=(reason&8)!=0;
        const int n=declaring_?declaring_:resolving_;
        bool attached=false;
        if(cost && declaring_ && code) {
            if(auto* chain=find(links_.value(declaring_))) {
                if(chain->value("source").toUInt()!=code) {
                    addCard(*chain,"costs",code);
                    if(reason&0x4000)(*chain)["costLabel"]=QStringLiteral("丢弃");
                }
                attached=true;
            }
        }
        // 正常处理完毕的魔陷按规则送墓只留在完整记录。
        const bool detail=attached || (l==8 && nl==16 && reason==0x400);
        auto* last=find(move_);
        if(!last || last->value("side").toInt()!=side(np) || last->value("from").toInt()!=l
           || last->value("to").toInt()!=nl || last->value("reason").toUInt()!=reason
           || last->value("detail").toBool()!=detail || last->value("origin").toInt()!=p) {
            QVariantMap row{{"kind","move"},{"side",side(np)},{"from",l},{"to",nl},{"origin",p},
                {"reason",reason},{"label",label},{"number",n},{"detail",detail}};
            if(cost)row["why"]=QStringLiteral("费用");
            else if(material)row["why"]=QStringLiteral("素材");
            else if(reason&1)row["why"]=QStringLiteral("破坏");
            else if(reason&2)row["why"]=QStringLiteral("解放");
            else if(reason&0x4000)row["why"]=QStringLiteral("丢弃");
            move_=append(row);
            last=find(move_);
        }
        addCard(*last,"cards",code);
        if(nl==2) {
            const int id=state.instanceAt(np,nl,ns);
            if(id)handMoves_[id]={move_,int(last->value("cards").toList().size())-1};
        }
        break;
    }
    case 30: case 31: case 42: {
        const int player=r.u8();
        if(msg==31)r.u8();
        const int count=r.u8();
        QMap<int,QVariantList> shown;
        for(int i=0;i<count;++i) {
            const auto code=r.u32()&0x7fffffffu;
            const int p=r.u8(),l=r.u8(),s=r.u8();
            if(!code)continue;
            if(msg==31 && l==2) {
                const auto ref=handMoves_.take(state.instanceAt(p,l,s));
                if(auto* move=find(ref.first)) {
                    auto cards=move->value("cards").toList();
                    cards[ref.second]=code;
                    (*move)["cards"]=cards;
                    continue;
                }
            }
            shown[msg==31?p:player].append(code);
        }
        for(auto it=shown.cbegin();it!=shown.cend();++it) {
            QVariantMap row{{"kind","reveal"},{"label",QStringLiteral("公开")},{"cards",it.value()}};
            if(it.key()<2)row["side"]=side(it.key());
            append(row);
        }
        break;
    }
    case 55: {
        // 只读交换之后实际表侧的两张卡。交换盖卡时不借助原始卡号认牌。
        QVariantList cards;
        for(int i=0;i<2;++i) {
            r.u32();const int p=r.u8(),l=r.u8(),s=r.u8();r.u8();
            cards.append(visibleCode(state,p,l,s));
        }
        append({{"kind","swap"},{"label",QStringLiteral("交换")},{"cards",cards}});
        break;
    }
    case 53: case 54: case 60: case 62: case 64: {
        const auto raw=r.u32()&0x7fffffffu;
        const int p=r.u8(),l=r.u8(),s=r.u8(),pos=r.u8();
        const int next=msg==53?r.u8():pos;
        const bool hidden=msg==54 || (next&10);
        const auto code=hidden?0u:raw;
        QString label;
        if(msg==53)label=hidden?QStringLiteral("盖回"):(pos&10)?QStringLiteral("翻开"):(next&4)?QStringLiteral("转守"):QStringLiteral("转攻");
        else if(msg==54)label=QStringLiteral("盖放");
        else label=msg==60?QStringLiteral("通常召唤"):msg==62?QStringLiteral("特召"):QStringLiteral("反转召唤");
        const int id=state.instanceAt(p,l,s);
        const int from=arrivals_.take(id);
        const int serial=append({{"kind",msg>=60?"summon":"position"},{"side",side(p)},{"label",label},
            {"cards",QVariantList{code}},{"number",resolving_},{"pending",msg>=60},{"from",from}});
        if(msg>=60)summons_.insert(id,serial);
        break;
    }
    case 61: case 63: case 65:
        for(int serial:summons_)if(auto* row=find(serial))(*row)["pending"]=false;
        summons_.clear();
        break;
    case 90: {
        const int p=r.u8(),count=r.u8();
        append({{"kind","draw"},{"side",side(p)},{"label",QStringLiteral("抽卡 × %1").arg(count)},
            {"detail",state.phase==1 && !resolving_ && count==1},{"number",resolving_}});
        break;
    }
    case 91: case 92: case 94: case 100: {
        const int p=r.u8(),value=r.i32();
        const int amount=msg==94?0:msg==92?value:-value;
        if(msg==91 && damageStep_ && !state.chainCount && attack_) {
            if(auto* row=find(attack_);row && !row->contains("amount")) {
                (*row)["amount"]=amount;(*row)["recipient"]=side(p);(*row)["lp"]=state.lp[p];
                break;
            }
        }
        append({{"kind","life"},{"side",side(p)},{"amount",amount},{"lp",state.lp[p]},{"number",resolving_},
            {"label",msg==100?QStringLiteral("支付"):msg==94?QStringLiteral("LP"):msg==92?QStringLiteral("回复"):QStringLiteral("伤害")}});
        break;
    }
    case 110: {
        const int p=r.u8(),l=r.u8(),s=r.u8();r.u8();
        const int tp=r.u8(),tl=r.u8(),ts=r.u8();r.u8();
        QVariantMap row{{"kind","attack"},{"side",side(p)},{"source",visibleCode(state,p,l,s)},
            {"label",tl?QStringLiteral("攻击"):QStringLiteral("直接攻击")}};
        if(tl)addCard(row,"cards",visibleCode(state,tp,tl,ts));
        attack_=append(row);
        break;
    }
    case 112:
        if(auto* row=find(attack_))(*row)["invalid"]=true;
        attack_=0;break;
    case 113:damageStep_=true;break;
    case 114:damageStep_=false;attack_=0;break;
    case 120:
        r.u32();append({{"kind","miss"},{"label",QStringLiteral("错过时点")},{"source",r.u32()&0x7fffffffu}});
        break;
    case 130:case 131: {
        const int p=r.u8(),count=r.u8();
        QStringList values;
        for(int i=0;i<count;++i){const int v=r.u8();values.append(msg==130?(v?QStringLiteral("正"):QStringLiteral("反")):QString::number(v));}
        append({{"kind","roll"},{"side",side(p)},{"label",(msg==130?QStringLiteral("硬币 "):QStringLiteral("骰子 "))+values.join(" · ")}});
        break;
    }
    }
}
}
