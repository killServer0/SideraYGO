#pragma once

#include <QHash>
#include <QRegularExpression>
#include <QStringList>

namespace sidera {

// MSG_SELECT_CHAIN 没有传触发事件。仅接受本卡直接注册、能完整读懂回调签名的常见写法。
// 只读脚本文本，不执行资源包里的 Lua。
inline bool eventIndependentActivation(QString source,quint32 code,quint32 description,int location,int sequence) {
    if(!code || (description>>4)!=code || source.isEmpty())return false;
    static const QRegularExpression longBracket(R"(\[=*\[)");
    static const QRegularExpression comment(R"(--[^\n]*)");
    static const QRegularExpression unsupported(R"(\b(?:Clone|GetChainEvent|CopyEffect|ReplaceEffect|LoadScript|load|dofile)\b|\.\.\.)");
    if(source.contains(longBracket))return false;
    source.remove(comment);
    if(source.contains('"') || source.contains('\'') || source.contains(unsupported))return false;

    // 函数必须是独立的顶层定义。遇到闭包、重定义或转发的外部回调时不猜测。
    static const QRegularExpression definition(R"(^function (\w+\.\w+)\(([^)]*)\)$)");
    static const QRegularExpression whitespace(R"(\s+)");
    QHash<QString,QStringList> functions;
    QString current;
    for(const auto& raw:source.split('\n')) {
        auto line=raw.trimmed();
        if(line.isEmpty())continue;
        if(line.contains("function")) {
            const auto match=definition.match(line);
            if(!match.hasMatch() || !raw.startsWith("function ") || functions.contains(match.captured(1)))return false;
            current=match.captured(1);
            functions[current].append(match.captured(2).remove(whitespace));
        } else if(!current.isEmpty())functions[current].append(line);
    }
    const auto owner=source.contains("=GetID()") ? QStringLiteral("s") : "c"+QString::number(code);
    const auto init=functions.value(owner+".initial_effect");
    if(init.isEmpty() || init.first()!="c")return false;
    const auto id=owner=="s" ? QStringLiteral("id") : QString::number(code);
    const auto prefix="aux.Stringid("+id+",";
    const auto expected=prefix+QString::number(description&15)+")";
    static const QRegularExpression create(R"(^local (e\d*)=Effect\.CreateEffect\(c\)$)");
    static const QRegularExpression setter(R"(^(\w+):Set(\w+)\((.+)\)$)");
    static const QRegularExpression literal(R"(^aux\.Stringid\((?:id|\d+),(?:[0-9]|1[0-5])\)$)");
    QString variable;
    QHash<QString,QString> fields,effect;
    int descriptions=0;
    for(const auto& line:init) {
        const auto start=create.match(line);
        if(start.hasMatch()) {
            if(!variable.isEmpty())return false;
            variable=start.captured(1);
            fields.clear();
            continue;
        }
        if(variable.isEmpty())continue;
        if(line=="c:RegisterEffect("+variable+")") {
            if(fields.value("Description")==expected) {
                // 注册后再改回调、重复注册、把效果交给辅助函数等写法不在识别范围。
                const QRegularExpression ref("\\b"+variable+"\\b");
                if(!effect.isEmpty() || init.join('\n').count(ref)!=fields.size()+2)return false;
                effect=fields;
            }
            variable.clear();
            continue;
        }
        const auto set=setter.match(line);
        if(!set.hasMatch() || set.captured(1)!=variable || fields.contains(set.captured(2)))return false;
        if(set.captured(2)=="Description") {
            if(!set.captured(3).startsWith(prefix) || !literal.match(set.captured(3)).hasMatch())return false;
            ++descriptions;
        }
        fields.insert(set.captured(2),set.captured(3));
    }
    if(descriptions!=source.count("SetDescription") || effect.isEmpty())return false;
    const auto type=effect.value("Type");
    if(type!="EFFECT_TYPE_FIELD+EFFECT_TYPE_TRIGGER_O" && type!="EFFECT_TYPE_QUICK_O")return false;
    if(!effect.value("Property").contains("EFFECT_FLAG_DELAY") || !effect.value("Code").startsWith("EVENT_")
        || effect.value("Code")=="EVENT_FREE_CHAIN" || !effect.contains("Operation"))return false;
    static const QHash<int,QString> ranges{{2,"LOCATION_HAND"},{4,"LOCATION_MZONE"},{8,"LOCATION_SZONE"},
        {16,"LOCATION_GRAVE"},{32,"LOCATION_REMOVED"},{64,"LOCATION_EXTRA"}};
    const auto range=location==8 && sequence==5 ? QStringLiteral("LOCATION_FZONE") : ranges.value(location);
    if(range.isEmpty() || effect.value("Range")!=range)return false;

    // 条件只决定这次事件是否可选。费用、对象和处理不能使用事件参数，含转传给其他函数。
    static const QRegularExpression signature(R"(^e,tp(?:,eg,ep,ev,re,r,rp(?:,chk(?:,chkc)?)?)?$)");
    static const QRegularExpression event(R"(\b(?:eg|ep|ev|re|r|rp)\b)");
    for(const QString key:{"Condition","Cost","Target","Operation"}) {
        if(!effect.contains(key))continue;
        const auto name=effect.value(key);
        const auto fn=functions.value(name);
        if(!name.startsWith(owner+".") || fn.size()<3 || fn.last()!="end" || !signature.match(fn.first()).hasMatch())return false;
        if(source.contains(QRegularExpression(QRegularExpression::escape(name)+R"(\s*=(?!=))")))return false;
        for(int i=1;i<fn.size();++i) {
            if(fn[i].contains("Label") || (key!="Condition" && fn[i].contains(event)))return false;
        }
    }
    return true;
}

}
