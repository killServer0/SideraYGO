import QtQuick
import QtTest
import "../../qml/EffectText.js" as Effects

TestCase {
    name: "EffectOptions"

    readonly property int code: 29369059
    readonly property int activation: code * 16
    readonly property string text: "①：可以从以下选择1个发动（各能选择1次）。\n●双方的卡回到手卡。\n●特殊召唤。\n●场地回到手卡。"
    readonly property string registerEffect: "local e=Effect.CreateEffect(c)\n"
        + "e:SetDescription(aux.Stringid(id,0))\ne:SetType(EFFECT_TYPE_ACTIVATE)\n"
        + "e:SetCategory(CATEGORY_TOHAND|CATEGORY_SPECIAL_SUMMON)\ne:SetTarget(s.target)\nc:RegisterEffect(e)\n"
    readonly property string target: "function s.target(e,tp)\nlocal op=aux.SelectFromOptions(tp,\n"
        + "{b1,aux.Stringid(id,1),1},\n{b2,aux.Stringid(id,2),2},\n{b3,aux.Stringid(id,3),3})\ne:SetLabel(op)\nend"

    function locate(choice, script, body) {
        return Effects.locate(body || text, {code:code, source:registerEffect + (script || target)}, activation, choice)
    }

    function test_eachChoiceUsesItsOriginalSlot() {
        for (let n=1; n<=3; ++n) {
            const hit=locate(activation+n)
            verify(!!hit)
            compare(text.slice(hit.start,hit.end),text.split("\n")[n])
        }
    }
    function test_unknownDoesNotHighlightAllChoices() {
        for (const id of [0,activation+4,activation+17]) compare(locate(id),null)
        compare(locate(activation+1,target.replace("id,2","id,1")),null)
        compare(locate(activation+1,target.replace("s.target","s.other")),null)
        compare(locate(activation+1,target.replace("id,2","98765,2")),null)
        compare(locate(activation+1,target.replace("id,2","id,n")),null)
        compare(locate(activation+1,target,text + "\n●抽1张。"),null)
    }
    function test_filteredDirectOptions() {
        const script="function s.target(e,tp)\nif a and b then\n"
            + "op=Duel.SelectOption(tp,aux.Stringid(id,5),aux.Stringid(id,8))\n"
            + "else op=Duel.SelectOption(tp,aux.Stringid(id,8)) end\nend"
        const body="①：从以下效果选择1个发动。\n●回到手卡。\n●特殊召唤。"
        compare(locate(activation+8,script,body).text,"●特殊召唤。")
    }
}
