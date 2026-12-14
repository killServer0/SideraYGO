import QtQuick
import QtTest
import "../../qml" as App
import "../../qml/EffectText.js" as Effects

TestCase {
    name: "EffectOptions"
    when: windowShown
    Component {
        id: detail
        App.CardInformationPanel {inSidebar:true; width:260; height:540}
    }

    function test_markerKeepsOriginalTextAndScroll() {
        const id=46986414
        const card=Object.assign({},client.cardInfo(id),{text:"<说明>  &\n\n"+"卡片说明\n".repeat(8)
            +"①：这张卡召唤成功的场合才能发动。特殊召唤。\n②：以1张卡为对象才能发动。那张卡破坏。"})
        const panel=createTemporaryObject(detail,this,{card:card,effectLink:{code:id,description:id*16}})
        const body=findChild(panel,"cardEffectText")
        const arrow=findChild(panel,"effectHighlight")
        const line=card.text.indexOf("②")
        tryVerify(()=>panel.highlight?.start===line)
        const used={description:id*16,sameInstance:true}
        panel.card=Object.assign({},card,{effectUses:[used]})
        tryVerify(()=>arrow.mapToItem(panel,0,arrow.height).y<=panel.height)
        compare(panel.usedSpans.length,1)
        verify(!findChild(panel,"usedEffect-"+line))
        panel.effectLink=null
        tryVerify(()=>!!findChild(panel,"usedEffect-"+line))
        compare(body.getText(0,body.length).replace(/[\u2028\u2029]/g,"\n"),card.text)
        panel.card=card
        tryVerify(()=>!findChild(panel,"usedEffect-"+line))
    }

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
    function test_oncePerTurnScope() {
        const body="这个卡名的①的效果1回合只能使用1次。\n①：以1张卡为对象才能发动。那张卡回到手卡。"
        const hit=(limit,same,negated,txt=body)=>Effects.locate(txt,
            {code:code,source:registerEffect.replace("c:RegisterEffect","e:SetCountLimit("+limit+")\nc:RegisterEffect")},
            activation,0,{sameInstance:same,activationNegated:negated})
        verify(!!hit("1,id",false,true))
        verify(!!hit("1",true,false))
        compare(hit("1",false,false),null)
        compare(hit("2,id",true,false),null)
        compare(hit("1,id",true,true,body.replace("使用","发动")),null)
        const legacy="兽族调整＋调整以外的怪兽1只以上\n1回合1次，以1张卡为对象才能发动。那张卡回到手卡。"
        compare(hit("1",true,false,legacy).text,legacy.split("\n")[1])
        compare(hit("1",true,false,legacy+"此外，可以抽1张。"),null)
        const choice=text.replace("各能选择1次","这个卡名的以下效果1回合各能选择1次")
        const part=Effects.locate(choice,{code:code,source:registerEffect+target},activation,activation+3,{sameInstance:false})
        compare(part.text,choice.split("\n")[3])
    }
}
