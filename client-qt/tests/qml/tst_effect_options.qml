import QtQuick
import QtTest
import "../../qml" as App
import "../../qml/EffectText.js" as Effects

TestCase {
    name: "EffectOptions"
    when: windowShown
    visible: true
    width: 400
    height: 900
    Component {
        id: detail
        App.CardInformationPanel {inSidebar:true; width:260; height:540}
    }

    function test_sidebarKeepsRoomForText() {
        const card=Object.assign({},client.cardInfo(46986414),{name:"曲奇饼猫☆味美喵",text:"效果正文\n".repeat(24)})
        const panel=createTemporaryObject(detail,this,{card,width:280,height:482})
        const viewport=findChild(panel,"detailEffectScroll")
        const title=findChild(panel,"detailName")
        const artwork=findChild(panel,"detailArtwork")
        tryVerify(()=>viewport.height>=325)
        verify(!findChild(panel,"cardPasscode").visible)
        compare(findChild(panel,"cardEffectText").font.pixelSize,16)
        panel.width=221
        tryVerify(()=>title.width<=135 && title.lineCount===1 && !title.truncated)
        panel.card=Object.assign({},card,{name:"超长卡名用于验证第二行不会遮住下方的效果正文"})
        tryVerify(()=>title.lineCount===2)
        verify(viewport.y>title.mapToItem(viewport.parent,0,title.height).y)
        verify(viewport.y>artwork.mapToItem(viewport.parent,0,artwork.height).y)
        const editor=createTemporaryObject(detail,this,{card,inSidebar:false,width:320})
        const code=findChild(editor,"cardPasscode")
        verify(code.visible)
        compare(code.text,String(card.code))
        const image=findChild(editor,"editorArtwork"),name=findChild(editor,"editorPreviewName")
        tryVerify(()=>name.mapToItem(editor,0,0).y>=image.mapToItem(editor,0,image.height).y)
        editor.width=313
        editor.height=874
        tryCompare(image,"width",231)
        fuzzyCompare(image.height,image.width*254/177,1)
        tryVerify(()=>findChild(editor,"editorEffectScroll").height>=400)
    }

    function test_pendulumSeriesFit() {
        const card = {
            name:"创圣魔导王 恩底弥翁", type:0x1000021, level:7, baseAttribute:32, attribute:"暗",
            race:"魔法师", attack:2800, defense:1700, lscale:8, rscale:8, series:["魔导","恩底弥翁"]
        }
        const panel = createTemporaryObject(detail,this,{card})
        const field = key => findChild(panel,"detail"+key)
        const view = field("FactsView")
        for (const [w,h] of [[420,482],[280,482],[242,445],[196,475],[360,480]]) {
            panel.width = w
            panel.height = h
            waitForRendering(panel)
            compare(field("Series-0").y,field("Series-1").y)
            verify(!view.interactive && view.contentHeight <= view.height, "侧栏宽度 " + w)
            compare(field("Race").lineCount,1)
            for (const key of ["Name","Level","Type","Race","ATK","DEF","LeftScale","RightScale","Series"]) {
                const item = field(key)
                verify(item.visible,key)
                const top = item.mapToItem(view,0,0)
                const end = item.mapToItem(view,item.width,item.height)
                verify(top.x >= -0.01 && top.y >= -0.01 && end.x <= view.width+0.01 && end.y <= view.height+0.01,key)
            }
        }
        const tags = Array.from({length:8},(_,i) => "长系列名" + i)
        panel.card = Object.assign({},card,{series:tags})
        tryVerify(() => view.interactive)
        view.contentY = view.contentHeight - view.height
        const last = field("Series-7")
        verify(last.mapToItem(view,0,last.height).y <= view.height)
        panel.card = Object.assign({},card,{name:"另一张灵摆卡",series:["魔导"]})
        tryVerify(() => !view.interactive && view.contentY === 0)
    }

    Component {
        id: badgeSample
        Item {
            // 高分屏下也要截到完整徽记。
            width: Math.ceil(48 * Screen.devicePixelRatio)
            height: width
            property alias bit: badge.attribute
            App.AttributeBadge {
                id: badge
                width: 48; height: 48
                attribute: 1; label: "地水炎风光暗神"[Math.log2(attribute)]
                selected: false; hovered: false
            }
        }
    }

    function test_attributeBadgeRepaints() {
        const sample = createTemporaryObject(badgeSample,this)
        const bases = ["#352020","#091e3c","#3c1321","#062b25","#39300c","#27143c","#412310"]
        for (let i = 0; i < bases.length; ++i) {
            sample.bit = 1 << i
            tryVerify(() => {
                const image = grabImage(sample)
                const d = image.width
                const mid = Math.floor(d/2)
                if (String(image.pixel(mid,Math.floor(d*0.18))) !== bases[i]) return false
                // 七个字的中段均应有亮色笔画，不能只剩圆底。
                for (let x = Math.floor(d*0.3); x < d*0.7; ++x) {
                    const p = image.pixel(x,mid)
                    if (Math.max(p.r,p.g,p.b) > 0.7) return true
                }
                return false
            }, 2000, "属性位 " + sample.bit)
        }
    }

    function test_linkMarkersFollowCardFrame() {
        const card = {name:"连接", type:0x4000021, link:4, linkMarkers:0xaa}
        const panel = createTemporaryObject(detail,this,{card,width:196})
        const arrows = findChild(panel,"detailLinkMarkers")
        // 取四角直角内侧和四边中线，切卡后两组颜色应当互换。
        const check = corners => {
            const image = grabImage(panel)
            const scale = image.width / panel.width
            const lit = (x,y) => {
                const p = arrows.mapToItem(panel,x,y)
                return image.pixel(Math.floor(p.x*scale),Math.floor(p.y*scale)).r > 0.7
            }
            return [[3,3],[26,3],[3,26],[26,26]].every(([x,y])=>lit(x,y)===corners)
                && [[15,4],[25,15],[15,25],[4,15]].every(([x,y])=>lit(x,y)!==corners)
                && !lit(15,15)
        }
        tryVerify(()=>check(false))
        panel.card = Object.assign({},card,{linkMarkers:0x145})
        tryVerify(()=>check(true))
    }

    function test_cardFacts_data() {
        return [
            {tag:"duel", sidebar:true, width:280},
            {tag:"narrow", sidebar:true, width:196},
            {tag:"editor", sidebar:false, width:313}
        ]
    }

    function test_cardFacts(data) {
        const card = Object.assign({},client.cardInfo(46986414),{
            name:"同步测试", type:0x3021, attribute:"炎", currentAttribute:4, race:"不死",
            level:3, attack:0, defense:-2, series:["系列甲","系列乙"]
        })
        const panel = createTemporaryObject(detail,this,{card, width:data.width, inSidebar:data.sidebar})
        const item = name => findChild(panel,"detail"+name)
        const scroll = findChild(panel,data.sidebar ? "detailEffectScroll" : "editorEffectScroll")
        const facts = findChild(panel,data.sidebar ? "detailFactsView" : "editorFactsView")
        tryCompare(item("Type"),"text","同调 · 调整 · 效果")
        compare(item("Attribute").attribute,4)
        compare(item("Race").text,"不死族")
        verify(item("Race").font.bold)
        compare(item("Level").text,"★ 3")
        compare(item("ATK").text,"0")
        compare(item("DEF").text,"?")
        compare(item("Series-0").text,"系列甲")
        compare(item("Series-1").text,"系列乙")
        const checkTags = labels => {
            const flow = item("Type")
            const colors = []
            let previous = item("Level").visible ? item("Level") : null
            for (let i = 0; i < labels.length; ++i) {
                const chip = item("Tag-"+i)
                verify(chip.visible)
                compare(chip.text,labels[i])
                compare(chip.lineCount,1)
                verify(chip.x >= 0 && chip.x+chip.width <= flow.width+1,chip.text)
                verify(chip.y+chip.height <= flow.height+1,chip.text)
                if (previous) {
                    verify(chip.x >= previous.x+previous.width || chip.y >= previous.y+previous.height)
                    if (i === 0) compare(chip.y,previous.y)
                }
                verify(!colors.includes(String(chip.color)),chip.text)
                colors.push(String(chip.color))
                previous = chip
            }
            verify(!item("Tag-"+labels.length))
        }
        const checkLayout = tag => {
            waitForRendering(panel)
            const top = facts.mapToItem(panel,0,0).y
            const bottom = facts.mapToItem(panel,0,facts.height).y
            verify(bottom < scroll.mapToItem(panel,0,0).y)
            if (!data.sidebar) verify(facts.contentHeight <= facts.height)
            for (const key of ["Type","Race","Level","ATK","DEF","LINK","Series","LinkMarkers","RightScale"]) {
                const field = item(key)
                if (!field.visible) continue
                // 窄侧栏的多排系列可独立滚动，逐项核对从首行到末行都能读全。
                const overflow = field.mapToItem(panel,field.width,field.height).y - bottom
                if (overflow > 0.01) {
                    verify(facts.interactive && data.sidebar,key)
                    facts.contentY = Math.min(facts.contentHeight-facts.height, facts.contentY+Math.ceil(overflow))
                }
                const start = field.mapToItem(panel,0,0)
                const end = field.mapToItem(panel,field.width,field.height)
                verify(start.y >= top-0.01 && end.y <= bottom+0.01,key)
                verify(end.x <= panel.width && end.y < scroll.mapToItem(panel,0,0).y, key)
            }
            facts.contentY = 0
            if (captureDirectory) grabImage(panel).save(captureDirectory+"/facts-"+data.tag+"-"+tag+".png")
        }
        checkLayout("tuner")
        checkTags(["同调","调整","效果"])
        panel.card = Object.assign({},card,{currentAttribute:12,attribute:"炎 / 风"})
        verify(!item("Attribute").visible)
        compare(item("Race").text,"炎 / 风 · 不死族")
        panel.card = Object.assign({},card,{type:0x1800021,rank:4,leftScale:8,rightScale:1,lscale:0})
        compare(item("Type").text,"超量 · 灵摆 · 效果")
        compare(item("Level").text,"4 阶")
        compare(item("LeftScale").text,"◀ 0")
        compare(item("RightScale").text,"1 ▶")
        checkLayout("pendulum")
        checkTags(["超量","灵摆","效果"])
        const pendulumColor = String(item("Tag-1").color)
        panel.card = Object.assign({},card,{type:0x1000061,level:10})
        checkLayout("fusion")
        checkTags(["融合","灵摆","效果"])
        compare(String(item("Tag-1").color),pendulumColor)
        panel.card = Object.assign({},card,{type:0x4000021,link:2,printedDefense:5,defense:0,race:"电子界族"})
        compare(item("Race").text,"电子界族")
        compare(item("LINK").text,"2")
        verify(!item("Level").visible)
        verify(!item("DEF").visible && !item("LeftScale").visible)
        compare(item("LinkMarkers").markers,5)
        panel.card = Object.assign({},panel.card,{linkMarkers:0x82})
        compare(item("LinkMarkers").markers,0x82)
        checkLayout("link")
        checkTags(["连接","效果"])
        for (const [type,label] of [[0x11,"通常"],[0x21,"效果"],[0x1021,"调整 · 效果"],[0x41,"融合"],
                                    [0x2001,"同调"],[0x800001,"超量"],[0x4000001,"连接"],
                                    [0x2,"通常魔法"],[0x82,"仪式魔法"],
                                    [0x10002,"速攻魔法"],[0x20004,"永续陷阱"],[0x100004,"反击陷阱"]]) {
            panel.card = {name:"测试",type}
            compare(item("Type").text,label)
            waitForRendering(panel)
            checkTags(type & 1 ? label.split(" · ") : [label.slice(-2),label.slice(0,-2)])
        }
        for (const key of ["Series","Level","ATK","DEF","LinkMarkers","LeftScale"])
            verify(!item(key).visible,key)
        panel.card = Object.assign({},card,{kind:"hidden",known:false})
        verify(!item("Type").visible && !findChild(panel,"cardPasscode").visible)
        verify(!item("Series").visible && !item("ATK").visible)
    }

    function test_paragraphSpacingAndChoiceAlignment_data() {
        return [
            {tag:"duel",sidebar:true,size:20,note:4,effect:16,choice:7},
            {tag:"editor",sidebar:false,size:14,note:3,effect:11,choice:5}
        ]
    }

    function test_paragraphSpacingAndChoiceAlignment(data) {
        // 14 像素正文在离屏替代字体下也要覆盖选项折行。
        const text="素材 & <说明>\n次数限制\n①：选择1个发动。\n●"+"特殊召唤".repeat(12)+"。\n●抽卡。\n\n②：效果。"
        const panel=createTemporaryObject(detail,this,{card:{name:"测试",text},width:280,inSidebar:data.sidebar,effectPercent:110})
        const body=findChild(panel,data.sidebar ? "cardEffectText" : "editorEffectText")
        const pos=i=>body.positionToRectangle(i)
        const start=s=>text.indexOf(s)
        const gap=s=>pos(start(s)).y-pos(start(s)-1).y-pos(start(s)-1).height
        tryVerify(()=>body.width>200 && body.contentHeight>150)
        compare(body.font.pixelSize,data.size)
        compare(gap("次数限制"),data.note)
        compare(gap("①"),data.effect)
        compare(gap("●"),data.choice)
        compare(gap("●抽卡"),data.choice)
        compare(gap("②"),0)
        const first=start("●")
        let next=first+1
        while(next<start("●抽卡") && pos(next).y===pos(first).y) ++next
        verify(next<start("●抽卡"))
        fuzzyCompare(pos(next).x-pos(first).x,data.size,1)
        compare(body.getText(0,body.length).replace(/[\u2028\u2029]/g,"\n"),text.replace(/：/g,"\u2002"))
        panel.effectPercent=90
        tryCompare(body.font,"pixelSize",data.sidebar ? 16 : 14)
        tryVerify(()=>gap("①")===(data.sidebar ? 13 : 11))
    }

    function test_onlyReplaceLeadingEffectColon() {
        const raw = "说明：每回合1次。\n①：选择以下效果：\n●说明①：抽卡。\n②:发动。"
        const panel = createTemporaryObject(detail,this,{card:{name:"测试",text:raw}})
        const body = findChild(panel,"cardEffectText")
        compare(body.getText(0,body.length).replace(/[\u2028\u2029]/g,"\n"),
                "说明：每回合1次。\n①\u2002选择以下效果：\n●说明①：抽卡。\n②\u2002发动。")
        compare(panel.plainText,raw)
    }

    function test_cardAndSeriesLinksShareName() {
        const line = "①：把「融合」和「融合」魔法卡、「A&B」加入手卡。「融合龙」"
        const html = Effects.layout(line,null,[],18,["融合"],{"融合":24094653,"A&B":123}).html
        compare(html.split("<a ").length,4)
        verify(html.includes('href="card:24094653"'))
        verify(html.includes('href="series:0"'))
        verify(html.includes('href="card:123"'))
        verify(html.includes("A&amp;B</a>"))
        verify(html.includes("「融合龙」"))
    }

    function test_pendulumSectionsAndMarkers() {
        const code = 46986414
        const scale = "←0 【灵摆】 12→"
        const intro = "这个卡名的①的效果1回合只能使用1次。"
        const pendulum = "①：这张卡召唤成功的场合才能发动。特殊召唤。"
        const monster = "①：以1张卡为对象才能发动。那张卡破坏。"
        const tail = "②：「融合」的效果。"
        const raw = [scale,intro,pendulum,"【怪兽效果】",monster,tail].join("\n")
        const visible = [intro,pendulum,monster,tail].join("\n").replace(/：/g,"\u2002")
        const card = {code, name:"测试", type:0x1000021, leftScale:0, rightScale:12,
                      text:raw.replace(/\n/g,"\r\n"), textCards:{"融合":24094653}}
        const panel = createTemporaryObject(detail,this,{card,width:238,height:290})
        const body = findChild(panel,"cardEffectText")
        const content = () => body.getText(0,body.length).replace(/[\u2028\u2029]/g,"\n")
        tryCompare(panel,"plainText",raw)
        tryVerify(() => content() === visible)
        compare(body.documentLayout.dividers.length,2)
        verify(body.text.includes('href="card:24094653"'))
        const pos = i => body.positionToRectangle(i)
        const dividerFits = (name,line) => {
            const divider = findChild(panel,name)
            const previous = pos(line-1)
            return divider && divider.y > previous.y+previous.height && divider.y < pos(line).y
        }
        for (const w of [238,410,238]) {
            panel.width = w
            tryVerify(() => dividerFits("effectDivider",visible.indexOf("①\u2002"))
                          && dividerFits("pendulumDivider",visible.lastIndexOf("①\u2002")))
        }
        panel.effectLink = {code,description:code*16}
        tryVerify(() => panel.highlight?.start === raw.indexOf(monster))
        const mark = findChild(panel,"effectHighlight")
        const markerFits = item => item && item.visible && item.y === pos(visible.lastIndexOf("①\u2002")).y
        tryVerify(() => markerFits(mark) && mark.mapToItem(panel,0,mark.height).y <= panel.height)
        panel.effectLink = null
        panel.card = Object.assign({},card,{effectUses:[{description:code*16,sameInstance:true}]})
        tryVerify(() => markerFits(findChild(panel,"usedEffect-"+raw.indexOf(monster))))
        compare(content(),visible)
    }

    function test_sectionsKeepUnnumberedAndEmptyText() {
        const scale = "←5 【灵摆】 5→\n"
        const monster = "【怪兽效果】\n①：抽1张。"
        const empty = Effects.layout(scale+monster,null,[],16,[],{},true)
        compare(empty.dividers.length,0)
        compare(empty.positions[scale.length+"【怪兽效果】\n".length],0)
        const flavor = "①：抽1张。\n【怪兽描述】\n描述中保留【怪兽效果】。"
        const normal = Effects.layout(scale+flavor,null,[],14,[],{},true)
        compare(normal.dividers.length,1)
        verify(normal.dividers[0].split && normal.html.includes("描述中保留【怪兽效果】。"))
        const legacy = "调整＋调整以外的怪兽1只\n1回合1次，可以发动。抽1张。"
        verify(Effects.paragraphs(legacy,false).every(row => !row.intro))
        verify(Effects.layout(scale+monster,null,[]).html.includes("【灵摆】"))
    }

    function test_seriesLinksKeepTextAndEffectColors() {
        const line = "①：把「A&B」和「A&B 龙」加入手卡。"
        const span = {start:0,end:line.length}
        for (const [current,used,ink] of [[span,[],"#ffda78"],[null,[span],"#95a9c6"],[null,[],"#9deafa"]]) {
            const html = Effects.layout(line,current,used,18,["A&B"]).html
            compare(html.split("<a ").length,2)
            verify(html.includes('href="series:0"'))
            verify(html.includes('color:'+ink+'">A&amp;B</a>'))
            verify(html.includes("「A&amp;B 龙」"))
        }
    }

    function test_duelReadingPositionSurvivesRefresh() {
        const id=46986414
        const card=Object.assign({},client.cardInfo(id),{text:"卡片说明\n".repeat(20)
            +"①：这张卡召唤成功的场合才能发动。特殊召唤。\n②：以1张卡为对象才能发动。那张卡破坏。"})
        const panel=createTemporaryObject(detail,this,{card,stacked:true,width:310,height:690})
        const view=panel.effectView, body=findChild(panel,"cardEffectText")
        tryVerify(()=>view.contentHeight>view.height+120)
        waitForRendering(panel)
        mouseWheel(view,40,40,0,-120)
        tryVerify(()=>view.contentY>0 && !view.moving)
        const moves=[], writes=[]
        view.contentYChanged.connect(()=>moves.push(view.contentY))
        body.textChanged.connect(()=>writes.push(body.length))
        function refresh(update) {
            view.contentY=60
            moves.length=writes.length=0
            update()
            wait(30)
            compare(moves,[],"场面刷新不应让卡文短暂跳回顶部或重新定位")
            compare(writes,[],"相同卡文不应重建富文本")
        }
        refresh(()=>panel.card=Object.assign({},card))
        const link={code:id,description:id*16,number:1}
        panel.effectLink=link
        tryVerify(()=>panel.highlight?.start===card.text.indexOf("②") && view.contentY>120)
        refresh(()=>panel.effectLink=Object.assign({},link,{resolving:true}))
        refresh(()=>panel.card=Object.assign({},card,{effectUses:[{description:id*16,sameInstance:true}]}))
        panel.effectLink=null
        tryVerify(()=>!!findChild(panel,"usedEffect-"+card.text.indexOf("②")))
        waitForRendering(panel)
        compare(view.contentY,60,"结算后保留阅读位置")
        panel.effectLink={code:id,description:id*16+1,number:2}
        tryVerify(()=>panel.highlight?.start===card.text.indexOf("①") && view.contentY>120)
        panel.effectLink=null
        panel.card={name:"另一张卡",text:"另一张卡的效果\n".repeat(20)}
        tryCompare(view,"contentY",0)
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
        compare(body.getText(0,body.length).replace(/[\u2028\u2029]/g,"\n"),card.text.replace(/：/g,"\u2002"))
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
    Component {
        id: choiceSample
        Item {
            width: 360
            height: 860
            property var client
            property alias panel: samplePanel
            App.CardInformationPanel { id: samplePanel; anchors.fill: parent; inSidebar: true; stacked: true; card: ({}) }
        }
    }
    function test_attributeCountChoice() {
        const id=71599345, desc=id*16
        const body="这个卡名的卡在1回合只能发动1张。\n①：宣言以下数量的属性才能发动。那个效果适用。"
            +"这个回合的结束阶段，除自己是已把宣言的各属性的怪兽的效果在这个回合在场上·墓地发动的场合外，自己必须把自己场上的卡全部送去墓地。\n"
            +"●2：以场上1只怪兽为对象才能发动。那个除外。\n●3：自己抽2张。那之后，选自己1张手卡丢弃。\n●4：场上2张表侧表示卡的效果无效。"
        const source=registerEffect.replace("c:RegisterEffect","e:SetCountLimit(1,id+EFFECT_COUNT_CODE_OATH)\nc:RegisterEffect")
            +target.replace(",3}",",4}").replace(",2}",",3}").replace(",1}",",2}")
            .replace("e:SetLabel(op)","local att=Duel.AnnounceAttribute(tp,op,ATTRIBUTE_ALL)\ne:SetLabel(op,att)")
        const context={code:id,source}
        const sample=createTemporaryObject(choiceSample,this,{client:{effectContext:()=>context}})
        const panel=sample.panel
        panel.card={code:id,name:"决斗者之力",type:0x10002,text:body}
        for (let i=1;i<=3;i++) {
            panel.effectLink={code:id,description:desc,selectedOption:desc+i}
            compare(panel.highlight?.text,body.split("\n")[i+1])
            compare(findChild(panel,"effectHighlight").span.start,body.indexOf("●"+(i+1)))
            compare(Effects.locate(body,context,desc,desc+i,{sameInstance:true})?.start,body.indexOf("①"))
            if (i===2 && captureDirectory) {
                waitForRendering(panel)
                wait(80)
                grabImage(panel).save(captureDirectory+"/choice-attribute.png")
            }
        }
        panel.effectLink={code:id,description:desc,selectedOption:desc+2,solved:true}
        compare(panel.highlight,null)
        compare(Effects.locate(body,context,desc,0),null)
    }
    function test_costDoesNotOverrideTargetChoice() {
        const cost=target.replace("s.target","s.cost").replace(/id,(\d)/g,(_,n)=>"id,"+(Number(n)+4))
        const source=registerEffect.replace("e:SetTarget","e:SetCost(s.cost)\ne:SetTarget")+cost+"\n"+target
        compare(Effects.locate(text,{code,source},activation,activation+6),null)
        compare(Effects.locate(text,{code,source},activation,activation+2)?.text,"●特殊召唤。")
        compare(Effects.locate(text,{code,source:source.replace("e:SetTarget(s.target)","")},activation,activation+6)?.text,"●特殊召唤。")
        compare(locate(activation+1,target+"\n"+target.split("\n").slice(1).join("\n").replace("id,2","id,5")),null)
    }

    function test_bothOptions() {
        const body="①：可以从以下效果选择1个发动。满足条件时可以选择两方。\n●回到手卡。\n●特殊召唤。"
        const script="function s.target(e,tp)\nlocal op=Duel.SelectOption(tp,aux.Stringid(id,1),aux.Stringid(id,2),aux.Stringid(id,3))\nend"
        compare(locate(activation+2,script,body)?.text,"●特殊召唤。")
        compare(locate(activation+3,script,body)?.text,"●回到手卡。\n●特殊召唤。")
        const translated="①：Select.\n●Return.\n●Summon."
        compare(Effects.translatedSpan(locate(activation+3,script,body),body,translated)?.text,"●Return.\n●Summon.")
        compare(locate(activation+3,script,body.replace("可以选择两方","可以抽卡")),null)
    }

    function test_unionHelper() {
        const body="①：1回合1次，可以从以下效果选择1个发动。\n●把这张卡当作装备卡使用。\n●装备的这张卡特殊召唤。"
        const link=(description,location,source="aux.EnableUnionAttribute(c,aux.TRUE)")=>
            Effects.linkHighlight({effectContext:(_,desc)=>desc?{}:{code,source}},body,{code,description,location})
        compare(link(1068,4)?.text,"●把这张卡当作装备卡使用。")
        compare(link(1152,8)?.text,"●装备的这张卡特殊召唤。")
        compare(link(1152,4),null)
        compare(link(1068,4,"--aux.EnableUnionAttribute(c,aux.TRUE)"),null)
    }

    function test_filteredOptionTable() {
        const script="function s.target(e,tp)\nlocal off=1\nlocal ops,opval={},{}\n"
            +[5,7,8].map(n=>"if b then\nops[off]=aux.Stringid(id,"+n+")\nopval[off]=1\noff=off+1\nend\n").join("")
            +"local op=Duel.SelectOption(tp,table.unpack(ops))+1\nend"
        compare(locate(activation+7,script)?.text,"●特殊召唤。")
        compare(locate(activation+7,script.replace("id,5","id,7")),null)
        compare(locate(activation+7,script.replace("id,5","id,n")),null)
        compare(locate(activation+7,script.replace("ops[off]","ops[2]")),null)
        compare(locate(activation+7,script.replace("off=off+1","off=1")),null)
        compare(locate(activation+7,script.replace("unpack(ops)","unpack(other)")),null)
        const inline="function s.target(e,tp)\nlocal t={}\nlocal p=1\n"
            +[1,2,3].map(i=>"if b"+i+" then t[p]=aux.Stringid(id,"+i+") p=p+1 end\n").join("")
            +"local op=Duel.SelectOption(tp,table.unpack(t))\nend"
        compare(locate(activation+3,inline)?.text,"●场地回到手卡。")
        compare(locate(activation+3,inline.replace("p=p+1","p=p+2")),null)
    }

    function test_fixedChoiceLabels() {
        const script="function s.target(e,tp)\nif b1 then\ne:SetLabel(1)\nDuel.SelectOption(tp,aux.Stringid(id,5))\n"
            +"else\ne:SetLabel(2)\nDuel.SelectOption(tp,aux.Stringid(id,8))\nend\nend"
        const body="①：从以下效果选择1个发动。\n●回到手卡。\n●特殊召唤。"
        compare(locate(activation+8,script,body)?.text,"●特殊召唤。")
        compare(locate(activation+8,script.replace("SetLabel(1)","SetLabel(2)"),body),null)
    }

    function test_registeredCostsAndEquipRanges() {
        const effect=(slot,type,zone)=>registerEffect.replace("id,0","id,"+slot)
            .replace("ACTIVATE",type).replace("e:SetTarget(s.target)","e:SetRange(LOCATION_"+zone+")\ne:SetCost(s.cost"+slot+")")
        const costs=effect(0,"QUICK_O","MZONE")+effect(1,"IGNITION","MZONE")
            +"function s.cost0(e,tp)\nc:RemoveOverlayCard(tp,3,3,REASON_COST)\nend\n"
            +"function s.cost1(e,tp)\nc:RemoveOverlayCard(tp,7,7,REASON_COST)\nend"
        const body="①：可以把这张卡的超量素材的以下数量取除，那个效果发动。\n●3个：特殊召唤。\n●7个：下次的对方回合跳过。\n②：结束阶段发动。"
        compare(Effects.locate(body,{code,source:costs},activation+1,0)?.text,"●7个：下次的对方回合跳过。")
        compare(Effects.locate(body,{code,source:costs.replace("7,7","3,7")},activation+1,0),null)
        const equip="①：从以下效果选择1个发动。\n●把这张卡当作装备卡使用。\n●装备的这张卡特殊召唤。\n②：直接攻击。"
        const source=effect(0,"IGNITION","MZONE")+effect(1,"IGNITION","SZONE")
        compare(Effects.locate(equip,{code,source},activation+1,0)?.text,"●装备的这张卡特殊召唤。")
        compare(Effects.locate(equip,{code,source:source.replace("LOCATION_SZONE","LOCATION_HAND")},activation+1,0),null)
    }

    function test_optionIdentifiesUndescribedEffect() {
        const script=registerEffect.replace("e:SetDescription(aux.Stringid(id,0))","")
        const source=script.replace("s.target","s.other")+script+target
        const body="①：这张卡不受效果影响。\n"+text.replace("①","②")
        compare(Effects.locate(body,{code,source},0,activation+2)?.text,"●特殊召唤。")
        compare(Effects.locate(body,{code,source},0,0),null)
        compare(Effects.locate(body+"\n"+text,{code,source},0,activation+2),null)
        compare(locate(activation+3,target,text.slice(2))?.text,"●场地回到手卡。")
        const legacy="另一个效果。\n"+text.slice(2)+"\n「听天投命」的每个效果1回合各能使用1次。"
        compare(locate(activation+3,target,legacy)?.text,"●场地回到手卡。")
    }

    function test_separateChoiceRegistrations() {
        const body="①：可以从以下选择1个，把那属性的手卡给对方观看发动。\n●炎：破坏。\n●炎·炎：特殊召唤。"
        const effect=i=>registerEffect.replace("id,0","id,"+i).replace("s.target","s.tg"+i)
            .replace("c:RegisterEffect","e:SetCountLimit(1,id)\nc:RegisterEffect")
        const source=effect(1)+effect(2)
        const hit=(script,desc,txt=body,use=null)=>Effects.locate(txt,{code,source:script},activation+desc,0,use)
        compare(hit(source,1)?.text,"●炎：破坏。")
        compare(hit(source,2)?.text,"●炎·炎：特殊召唤。")
        compare(hit(source,2,body,{sameInstance:false})?.text,body)
        const perChoice=body.replace("发动。","发动（这个卡名的以下效果1回合各能选择1次）。")
        compare(hit(source,2,perChoice,{sameInstance:false})?.text,"●炎·炎：特殊召唤。")
        const echoed=source+"function s.tg2(e,tp)\nDuel.Hint(HINT_OPSELECTED,1-tp,e:GetDescription())\nend"
        const hint=(script,id)=>Effects.locate(perChoice,{code,source:script},activation+2,activation+id,{sameInstance:false})
        compare(hint(echoed,2)?.text,"●炎·炎：特殊召唤。")
        compare(hint(echoed,1),null)
        compare(hint(source,2),null)
        compare(hit(effect(1),1),null)
        compare(hit(effect(2)+effect(1),1),null)
        compare(hit(effect(1)+effect(3),1),null)
        compare(hit(source+effect(3),1),null)
        compare(hit(effect(1)+effect(1).replace("s.tg1","s.other")+effect(2),1),null)
        compare(hit(effect(1)+effect(1)+effect(2),1)?.text,"●炎：破坏。")
        compare(hit(source,1,body.replace("选择1个","选择2个"))?.text==="●炎：破坏。",false)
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

    function test_sharedChoiceConsumesWholeEffect() {
        const id=4891376, desc=id*16+1
        const parent="②：卡的效果发动时，可以从以下效果选择1个发动。\n●那个效果无效并破坏。\n●那个效果连锁的卡的效果无效并破坏。"
        const body="这个卡名的②的效果1回合只能使用1次。\n①：可以当作调整以外的怪兽使用。\n"+parent
        const source="local e=Effect.CreateEffect(c)\ne:SetDescription(aux.Stringid(id,1))\n"
            +"e:SetType(EFFECT_TYPE_QUICK_O)\ne:SetCategory(CATEGORY_DISABLE+CATEGORY_DESTROY)\n"
            +"e:SetCode(EVENT_CHAINING)\ne:SetCountLimit(1,id)\ne:SetTarget(s.distg)\nc:RegisterEffect(e)\n"
            +"function s.distg(e,tp)\nlocal op=Duel.SelectOption(tp,aux.Stringid(id,2),aux.Stringid(id,3))\nend"
        const context={code:id,source}
        for (let n=1;n<=2;++n) {
            const active=Effects.locate(body,context,desc,desc+n)
            compare(active?.text,parent.split("\n")[n])
            const used=Effects.locate(body,context,desc,desc+n,{sameInstance:false})
            compare(used?.text,parent)
            compare(used.start,body.indexOf("②："))
            compare(used.end,body.length)
            const html=Effects.layout(body,null,[used]).html
            compare(html.split("#95a9c6").length-1,3)
            compare(html.split("color:transparent").length-1,1)
        }
        compare(Effects.locate(body,context,desc,0),null)
        compare(Effects.locate(body,{code:id,source:source.replace("1,id","2,id")},desc,desc+1,{sameInstance:true}),null)
    }

    function test_handSummonMethodAndTriggerAreIndependent() {
        const id=68810435
        const body="这个卡名的①的方法的特殊召唤1回合只能有1次，②的效果1回合只能使用1次。\n"
            +"①：满足条件的场合，这张卡可以从手卡特殊召唤。\n②：这张卡特殊召唤的场合才能发动。那只怪兽的攻击力下降1000。"
        const proc="local e=Effect.CreateEffect(c)\ne:SetType(EFFECT_TYPE_FIELD)\ne:SetRange(LOCATION_HAND)\n"
            +"e:SetCode(EFFECT_SPSUMMON_PROC)\ne:SetCountLimit(1,id+EFFECT_COUNT_CODE_OATH)\nc:RegisterEffect(e)\n"
        const source=proc+"local t=Effect.CreateEffect(c)\nt:SetType(EFFECT_TYPE_TRIGGER_O)\nt:SetDescription(aux.Stringid(id,1))\n"
            +"t:SetCode(EVENT_SPSUMMON_SUCCESS)\nt:SetCategory(CATEGORY_ATKCHANGE)\nt:SetCountLimit(1,id)\nc:RegisterEffect(t)"
        const hit=(script,txt=body,origin=2)=>Effects.locate(txt,{code:id,source:script},0,0,{summonOrigins:origin})
        compare(hit(source)?.text,body.split("\n")[1])
        const column=body.replace("这个卡名","「示例」").replace("从手卡","从手卡往那个纵列守备表示")
        compare(hit(source,column)?.text,column.split("\n")[1])
        const grave=body.replace("从手卡","从墓地")
        compare(hit(source.replace("LOCATION_HAND","LOCATION_GRAVE"),grave,16)?.text,grave.split("\n")[1])
        compare(hit(source,grave,16),null)
        compare(hit(source,grave),null)
        compare(hit(source.replace("LOCATION_HAND","LOCATION_GRAVE")),null)
        compare(hit(source.replace("1,id+","2,id+")),null)
        compare(hit(proc+source),null)
        compare(hit(source,body.replace("只能有1次","只能有2次")),null)
        compare(Effects.locate(body,{code:id,source},id*16+1,0,{sameInstance:false})?.text,body.split("\n")[2])
    }

    function test_faceUpHintSharesTheTurnMarker() {
        const id=84815190
        const body="这个卡名的②的效果1回合只能使用1次。\n②：只在这张卡表侧表示存在才有1次，怪兽的效果发动时才能发动。那个发动无效并破坏。"
        const source="local e=Effect.CreateEffect(c)\ne:SetDescription(aux.Stringid(84815190,1))\ne:SetType(EFFECT_TYPE_QUICK_O)\n"
            +"e:SetCategory(CATEGORY_NEGATE)\ne:SetCode(EVENT_CHAINING)\ne:SetRange(LOCATION_MZONE)\ne:SetCountLimit(1,84815190)\n"
            +"e:SetProperty(EFFECT_FLAG_NO_TURN_RESET)\ne:SetTarget(s.tg)\nc:RegisterEffect(e)\nfunction s.tg(e,tp)\n"
            +"e:GetHandler():RegisterFlagEffect(0,RESET_EVENT+RESETS_STANDARD,EFFECT_FLAG_CLIENT_HINT,1,0,aux.Stringid(84815190,3))\nend"
        const hint=(script,slot=3)=>Effects.locate(body,{code:id,source:script},id*16+slot,0,{faceUpHint:true})
        const turn=Effects.locate(body,{code:id,source},id*16+1,0,{sameInstance:false})
        compare(turn?.text,body.split("\n")[1])
        compare(hint(source)?.start,turn.start)
        compare(hint(source,2),null)
        compare(hint(source.replace("NO_TURN_RESET","DELAY")),null)
        compare(hint(source.replace("EFFECT_FLAG_CLIENT_HINT","0")),null)
        for (const zone of ["SZONE","FZONE","PZONE"]) {
            const spell=source.replace("LOCATION_MZONE","LOCATION_"+zone)
            compare(hint(spell)?.start,turn.start)
        }
        compare(hint(source.replace("LOCATION_MZONE","LOCATION_GRAVE")),null)
    }

    function test_multipleUseLimits() {
        const body="①：1回合最多2次，自己主要阶段才能发动。自己抽1张。\n②：1回合1次，自己回复500基本分。"
        const source="local e=Effect.CreateEffect(c)\ne:SetDescription(aux.Stringid(id,0))\ne:SetType(EFFECT_TYPE_IGNITION)\n"
            +"e:SetRange(LOCATION_MZONE)\ne:SetCountLimit(2)\ne:SetOperation(s.draw)\nc:RegisterEffect(e)\n"
        const use={description:160,location:4,phase:4,chain:1,sameInstance:true}
        const read=(uses,s=source,t=body)=>Effects.effectCounters(t,{code:10,source:s},uses)
        for (let n=0;n<=3;n++) {
            const counters=read(Array(n).fill(use))
            compare(counters.length,1)
            compare(counters[0].limit,2)
            compare(counters[0].count,Math.min(n,2))
            const layout=Effects.layout(body,null,[],20,[],{},false,true,counters)
            compare(layout.html.includes("#95a9c6"),n>=2)
            compare(layout.positions[body.indexOf("②")],body.indexOf("②"))
            verify(layout.html.includes("#94dcff"))
        }
        const other=Object.assign({},use,{sameInstance:false})
        const reset=Object.assign({},use,{fieldReset:true})
        const negated=Object.assign({},use,{activationNegated:true})
        compare(read([other,reset,negated])[0].count,1)
        compare(read([other,reset],source.replace("(2)","(2,id)"))[0].count,2)
        compare(read([other],source.replace("(2)","(2,EFFECT_COUNT_CODE_SINGLE)"))[0].count,0)
        compare(read([negated],source.replace("(2)","(2,id+EFFECT_COUNT_CODE_OATH)"))[0].count,0)
        compare(read([],source.replace("(2)","(2,id+EFFECT_COUNT_CODE_DUEL)")).length,0)
        compare(read([],source,body.replace("最多2次","最多3次")).length,0)
        compare(read([],source,body.replace("最多2次，","最多2次不会被破坏，")).length,0)
        compare(read([Object.assign({},use,{description:161}),Object.assign({},use,{location:16})])[0].count,0)
        const old="这张卡不能作为同调素材。自己的主要阶段时，从以下效果选择1个发动。这个效果1回合可以使用最多2次。\n●上升1星。\n●下降1星。"
        const [options]=read([use,use],source,old)
        compare(options.start,old.indexOf("自己的主要阶段时"))
        compare(options.end,old.length)
        compare(options.count,2)
    }

    function test_sharedCounterWithoutDescription() {
        const body="这个卡名的②的效果1回合可以使用最多4次。\n①：这张卡不能被破坏。\n②：自己主要阶段才能发动。自己抽1张。"
        const source="local e=Effect.CreateEffect(c)\ne:SetType(EFFECT_TYPE_ACTIVATE)\nc:RegisterEffect(e)\n"
            +"local f=Effect.CreateEffect(c)\nf:SetType(EFFECT_TYPE_IGNITION)\nf:SetRange(LOCATION_SZONE)\nf:SetCountLimit(4,id)\nc:RegisterEffect(f)"
        const apply=(uses)=>Effects.effectCounters(body,{source,code:1},uses)
        const activate={description:0,location:8,cardActivation:true}
        const use={description:0,location:8,cardActivation:false,sameInstance:false}
        compare(apply([activate])[0].count,0)
        const count=apply([activate,use,use,use])[0]
        compare(count.count,3)
        compare(count.limit,4)
        compare(count.text[0],"②")
        compare(apply([{description:0,location:8}]).length,0)
        compare(apply([use,use,use,use])[0].count,4)
    }

    function test_operationEvidence_data() {
        return [
            {tag:"level",op:"e:SetCode(EFFECT_CHANGE_LEVEL)",result:"那只怪兽的等级变成4星。"},
            {tag:"overlay",op:"Duel.Overlay(c,g)",result:"那只怪兽作为这张卡的超量素材。"},
            {tag:"direct",op:"e:SetCode(EFFECT_DIRECT_ATTACK)",result:"这个回合，那只怪兽可以直接攻击。"},
            {tag:"link",op:"e:SetCode(EFFECT_EXTRA_LINK_MATERIAL)",result:"作为对象的对方怪兽也能作为连接素材。"}
        ]
    }
    function test_operationEvidence(data) {
        const source="local e=Effect.CreateEffect(c)\ne:SetType(EFFECT_TYPE_IGNITION)\ne:SetRange(LOCATION_MZONE)\n"
            +"e:SetCountLimit(1,id)\ne:SetOperation(s.op)\nc:RegisterEffect(e)\nfunction s.op(e,tp)\n"+data.op+"\nend"
        const hit=text=>Effects.locate(text,{code:71818935,source,location:4},0,0,{sameInstance:false})
        const line="①：以场上1只怪兽为对象才能发动。"+data.result
        compare(hit(line)?.text,line)
        compare(hit(line+"\n"+line.replace("①","②")),null)
        compare(hit("①：以场上1只怪兽为对象才能发动。自己抽1张。"),null)
    }

    function test_drawVariableCount() {
        const source="local e=Effect.CreateEffect(c)\ne:SetType(EFFECT_TYPE_IGNITION)\ne:SetRange(LOCATION_MZONE)\n"
            +"e:SetCountLimit(1,id)\ne:SetCategory(CATEGORY_DRAW)\nc:RegisterEffect(e)"
        const context={code:97631303,source,location:4}
        const other="①：自己主要阶段才能发动。自己回复抽出数量×1000基本分。"
        const draw="②：从自己的手卡·场上把最多2张魔法·陷阱卡送去墓地才能发动。自己抽出送去墓地的数量。"
        const text=other+"\n"+draw
        compare(Effects.locate(text,context,0,0)?.text,draw)
        compare(Effects.locate(text,context,0,0,{sameInstance:false})?.text,draw)
        compare(Effects.locate(other,context,0,0),null)
        compare(Effects.locate(text+"\n③：自己主要阶段才能发动。自己抽出那个数量。",context,0,0),null)
    }

    function test_overlayOperationAndSummonProcedure() {
        const script="local e=Effect.CreateEffect(c)\ne:SetType(EFFECT_TYPE_IGNITION)\ne:SetRange(LOCATION_MZONE)\n"
            +"e:SetCountLimit(1,id)\ne:SetOperation(s.op)\nc:RegisterEffect(e)\nfunction s.op(e,tp)\n"
        const hit=(body,op)=>Effects.locate(body,{code:46014517,source:script+op+"\nend",location:4},0,0,{sameInstance:true})
        const overlay="①：以1只怪兽为对象才能发动。那只怪兽作为这张卡的超量素材。"
        const grave="②：以1张卡为对象才能发动。那张卡送去墓地。"
        const summon="②：以1只怪兽为对象才能发动。从额外卡组特殊召唤。"
        compare(hit(overlay+"\n"+grave,"Duel.SendtoGrave(og,REASON_RULE)\nDuel.Overlay(c,tg)")?.text,overlay)
        compare(hit(overlay+"\n"+summon,"Duel.Overlay(sc,mg)\nDuel.SpecialSummon(sc,SUMMON_TYPE_XYZ,tp,tp,false,false,POS_FACEUP)")?.text,summon)
    }

    function test_fusionSummonHelper() {
        const code=70686400
        const first="①：这张卡在手卡存在的场合才能发动。这张卡特殊召唤。"
        const second="②：自己主要阶段才能发动。把1只融合怪兽融合召唤。"
        const source="local e1=Effect.CreateEffect(c)\ne1:SetDescription(aux.Stringid(id,0))\n"
            +"e1:SetType(EFFECT_TYPE_IGNITION)\ne1:SetRange(LOCATION_HAND)\ne1:SetCountLimit(1,id)\n"
            +"e1:SetCategory(CATEGORY_SPECIAL_SUMMON)\nc:RegisterEffect(e1)\n"
            +"local e2=FusionSpell.CreateSummonEffect(c,{\nfusfilter=s.fusfilter\n})\n"
            +"e2:SetDescription(aux.Stringid(id,1))\ne2:SetType(EFFECT_TYPE_IGNITION)\n"
            +"e2:SetRange(LOCATION_MZONE)\ne2:SetCountLimit(1,id+o)\nc:RegisterEffect(e2)"
        const hit=(script,body=first+"\n"+second,use={sameInstance:false},offset=1)=>
            Effects.locate(body,{code,source:script,hint:"融合召唤"},code*16+offset,0,use)
        compare(hit(source)?.text,second)
        compare(hit(source,second+"\n"+first,null)?.text,second)
        compare(hit(source,first+"\n"+second,{sameInstance:false},0)?.text,first)
        compare(hit(source.replace("e2:SetCountLimit(1,id+o)","")),null)
        compare(hit(source.replace("c:RegisterEffect(e2)","")),null)
        compare(hit(source.replace("e2:SetRange","e2:SetOperation(s.other)\ne2:SetRange")),null)
        compare(hit(source,first+"\n"+second+"\n"+second.replace("②","③")),null)
        compare(hit(source,first),null)
        const direct=source.replace("FusionSpell.CreateSummonEffect(c,{\nfusfilter=s.fusfilter\n})",
            "Effect.CreateEffect(c)\ne2:SetCategory(CATEGORY_SPECIAL_SUMMON+CATEGORY_FUSION_SUMMON)\ne2:SetOperation(s.fuse)")
            +"\nfunction s.fuse(e,tp)\nDuel.SpecialSummon(tc,SUMMON_TYPE_FUSION,tp,tp,false,false,POS_FACEUP)\nend"
        compare(hit(direct)?.text,second)
        compare(hit(direct,first),null)
    }

    function test_handSelfSummonAndOtherSummon() {
        const code=10966439, desc=code*16
        const first="①：自己场上没有怪兽的场合才能发动。这张卡从手卡特殊召唤。"
        const second="②：这张卡召唤·特殊召唤的场合才能发动。从自己墓地把1张卡加入手卡。同调怪兽的效果特殊召唤的场合，也能作为代替把1张卡放置。"
        const source="local e=Effect.CreateEffect(c)\ne:SetDescription(aux.Stringid(id,0))\ne:SetType(EFFECT_TYPE_IGNITION)\n"
            +"e:SetRange(LOCATION_HAND)\ne:SetCountLimit(1,id)\ne:SetOperation(s.op)\nc:RegisterEffect(e)\n"
            +"function s.op(e,tp)\nlocal c=e:GetHandler()\nDuel.SpecialSummon(c,0,tp,tp,false,false,POS_FACEUP)\nend"
        const hit=(script,text=first+"\n"+second,use={sameInstance:false})=>
            Effects.locate(text,{code,source:script,location:2},desc,0,use)
        compare(hit(source)?.text,first)
        compare(hit(source,second+"\n"+first,null)?.text,first)
        compare(hit(source.replace("Summon(c,","Summon(e:GetHandler(),"))?.text,first)
        compare(hit(source.replace("Summon(c,","Summon(tc,")),null)
        compare(hit(source.replace("Duel.SpecialSummon","c=tc\nDuel.SpecialSummon")),null)
        compare(hit(source.replace("LOCATION_HAND","LOCATION_MZONE")),null)
        compare(hit(source,first+"\n"+first.replace("①","②")),null)
    }

    function test_summonTriggersWithoutDescription() {
        // 亚马逊的战士长，①在手牌发动，②的召唤和特殊召唤注册共用一次。
        const body="这个卡名的①②的效果1回合各能使用1次。\n"
            +"①：自己场上没有怪兽的场合才能发动。这张卡从手卡特殊召唤。\n"
            +"②：这张卡召唤·特殊召唤的场合才能发动。从卡组把1张「融合」在自己场上盖放。"
        const source="local e1=Effect.CreateEffect(c)\ne1:SetType(EFFECT_TYPE_IGNITION)\n"
            +"e1:SetRange(LOCATION_HAND)\ne1:SetCategory(CATEGORY_SPECIAL_SUMMON)\ne1:SetCountLimit(1,id)\nc:RegisterEffect(e1)\n"
            +"local e2=Effect.CreateEffect(c)\ne2:SetType(EFFECT_TYPE_SINGLE+EFFECT_TYPE_TRIGGER_O)\n"
            +"e2:SetCode(EVENT_SUMMON_SUCCESS)\ne2:SetCategory(CATEGORY_SSET)\ne2:SetCountLimit(1,id+o)\n"
            +"e2:SetOperation(s.ssop)\nc:RegisterEffect(e2)\nlocal e3=e2:Clone()\ne3:SetCode(EVENT_SPSUMMON_SUCCESS)\nc:RegisterEffect(e3)"
        const hit=(location,script=source,use=null,text=body)=>Effects.locate(text,
            {code:50486289,source:script,location},0,0,use)
        const used={sameInstance:false}
        for (const use of [null,used]) {
            compare(hit(2,source,use)?.text,body.split("\n")[1])
            compare(hit(4,source,use)?.text,body.split("\n")[2])
        }
        compare(hit(16),null)
        compare(hit(4,source.replace("TYPE_SINGLE","TYPE_FIELD")),null)
        compare(hit(4,source.replace("e3:SetCode","e3:SetCountLimit(1,id+2*o)\ne3:SetCode"),used),null)
        compare(hit(4,source,used,body.replace("召唤·特殊召唤","召唤")+"\n③：这张卡特殊召唤的场合才能发动。盖放。"),null)
    }

    function test_spellActivationWithoutDescription() {
        const first="①：从卡组把1只怪兽加入手卡。"
        const second="②：自己结束阶段，这张卡在墓地存在的场合才能发动。这张卡加入手卡。"
        const source="local e=Effect.CreateEffect(c)\ne:SetType(EFFECT_TYPE_ACTIVATE)\ne:SetCode(EVENT_FREE_CHAIN)\n"
            +"e:SetCategory(CATEGORY_TOHAND)\ne:SetOperation(s.search)\ne:SetCountLimit(1,id)\nc:RegisterEffect(e)"
        const hit=(location,script=source)=>Effects.locate(first+"\n"+second,
            {code:57916305,source:script,location},0,0,{sameInstance:false})
        compare(hit(8)?.text,first)
        compare(hit(16),null)
        compare(hit(0),null)
        compare(hit(8,source+"\n"+source),null)
    }

    function test_limitAndOriginDisambiguate() {
        const source="local e=Effect.CreateEffect(c)\ne:SetType(EFFECT_TYPE_IGNITION)\n"
            +"e:SetRange(LOCATION_MZONE)\ne:SetCountLimit(1)\ne:SetCategory(CATEGORY_DESTROY)\nc:RegisterEffect(e)"
        const hit=(text,script=source,location=4)=>Effects.locate(text,{code,source:script,location},0,0,{sameInstance:true})
        const first="①：1回合1次，以1张卡为对象才能发动。那张卡破坏。"
        const other="②：这张卡被战斗破坏送去墓地的场合发动。场上1张卡破坏。"
        compare(hit(first+"\n"+other)?.text,first)
        compare(hit(first+"\n"+first.replace("①","②")),null)
        const named="这个卡名的②的效果1回合只能使用1次。\n"+first+"\n②：自己主要阶段才能发动。场上1张卡破坏。"
        compare(hit(named,source.replace("Limit(1)","Limit(1,id)"))?.text,named.split("\n")[2])
        const hand="①：把这张卡从手卡丢弃才能发动。这个回合，自己可以在盖放的回合发动陷阱卡。"
        const grave="②：这张卡在墓地存在的场合才能发动。场上1张卡破坏。"
        const two="这个卡名的①②的效果1回合各能使用1次。\n"+hand+"\n"+grave
        const a=source.replace("MZONE","HAND").replace("Limit(1)","Limit(1,id)").replace("e:SetCategory(CATEGORY_DESTROY)","")
        const b=source.replace("MZONE","GRAVE").replace("Limit(1)","Limit(1,id+o)")
        compare(hit(two,a+"\n"+b,2)?.text,hand)
        compare(hit(two,a+"\n"+b,16)?.text,grave)
        compare(hit(two,a+"\n"+b.replace("LOCATION_GRAVE","LOCATION_GRAVE+LOCATION_HAND"),2),null)
        compare(hit(two,a+"\n"+b,4),null)
        const legacy="1回合1次，可以把场上1张卡破坏。"
        compare(hit(legacy)?.text,legacy)
        compare(hit(legacy+"这张卡不会被战斗破坏。"),null)
    }
    function test_inlineOnceAndPhaseBoundaries() {
        const source="local e=Effect.CreateEffect(c)\ne:SetType(EFFECT_TYPE_IGNITION)\ne:SetRange(LOCATION_MZONE)\n"
            +"e:SetCountLimit(1)\nc:RegisterEffect(e)"
        const hit=(body,script=source)=>Effects.locate(body,{code,source:script,location:4},0,0,{sameInstance:true})
        const intro="这张卡的攻击力上升300。"
        const effect="1回合1次，把这张卡1个超量素材取除才能发动。自己抽1张。"
        const rest="此外，只要这张卡在场上存在，自己不会受到战斗伤害。"
        const body=intro+effect+rest, part=hit(body)
        compare(part?.text,effect)
        compare(part.start,intro.length)
        compare(part.end,intro.length+effect.length)
        compare(Effects.paragraphs(body,false,[part]).map(p=>p.line),[intro,effect,rest])
        compare(Effects.paragraphs(body,false).length,1)
        const phase=source.replace("EFFECT_TYPE_IGNITION)","EFFECT_TYPE_FIELD+EFFECT_TYPE_TRIGGER_O)\ne:SetCode(EVENT_PHASE+PHASE_END)")
        const end="自己结束阶段时才能发动。自己抽1张。"
        compare(hit(intro+end+rest,phase)?.text,end)
        compare(hit("这张卡的攻击力直到结束阶段时上升500。",phase),null)
        compare(hit(end+end,phase),null)
        compare(hit(effect,phase),null)
    }
    function test_activationEvidenceIsOptional() {
        const source="local e=Effect.CreateEffect(c)\ne:SetType(EFFECT_TYPE_ACTIVATE)\ne:SetCode(EVENT_FREE_CHAIN)\n"
            +"e:SetCountLimit(1,id)\ne:SetOperation(s.activate)\ne:SetCategory(CATEGORY_DRAW)\nc:RegisterEffect(e)\n"
            +"local f=e:Clone()\nf:SetType(EFFECT_TYPE_IGNITION)\nf:SetRange(LOCATION_SZONE)\nf:SetCountLimit(1)\n"
            +"f:SetCategory(CATEGORY_DESTROY)\nf:SetOperation(s.destroy)\nc:RegisterEffect(f)"
        const first="①：自己抽1张。", second="②：1回合1次，以1张卡为对象才能发动。那张卡破坏。"
        const hit=(evidence,script=source)=>Effects.locate(first+"\n"+second,{code,source:script,location:8},
            0,0,Object.assign({sameInstance:true},evidence))
        compare(hit({}),null)
        compare(hit({cardActivation:true})?.text,first)
        compare(hit({cardActivation:false})?.text,second)
        compare(hit({idleActivation:true}),null)
        compare(hit({idleActivation:false,cardActivation:false}),null)
        compare(hit({cardActivation:false},source+"\nc:RegisterEffect(f)"),null)
    }
    function test_materialAndSharedTriggers() {
        const source="local e=Effect.CreateEffect(c)\ne:SetType(EFFECT_TYPE_SINGLE+EFFECT_TYPE_TRIGGER_O)\n"
            +"e:SetCode(EVENT_BE_MATERIAL)\ne:SetCountLimit(1,id)\ne:SetCategory(CATEGORY_TOHAND)\nc:RegisterEffect(e)\n"
            +"local f=Effect.CreateEffect(c)\nf:SetType(EFFECT_TYPE_IGNITION)\nf:SetRange(LOCATION_GRAVE)\nf:SetCountLimit(1,id+o)\n"
            +"f:SetCategory(CATEGORY_SPECIAL_SUMMON)\nc:RegisterEffect(f)"
        const first="①：这张卡作为同调素材送去墓地的场合才能发动。从卡组把1只怪兽加入手卡。"
        const second="②：这张卡在墓地存在的场合才能发动。这张卡特殊召唤。"
        const hit=(idleActivation,location=16)=>Effects.locate(first+"\n"+second,{code,source,location},
            0,0,{sameInstance:true,idleActivation})
        compare(hit(undefined),null)
        compare(hit(true)?.text,second)
        compare(hit(false)?.text,first)
        compare(hit(true,32),null)
        compare(hit(false,4),null)
    }
    function test_grantedEffectScope() {
        const header="①：这张卡得到以下效果。"
        const bullet="●1回合1次，自己主要阶段才能发动。自己抽1张。"
        const source="local e=Effect.CreateEffect(c)\ne:SetType(EFFECT_TYPE_IGNITION)\ne:SetRange(LOCATION_MZONE)\n"
            +"e:SetCategory(CATEGORY_DRAW)\ne:SetCountLimit(1)\nc:RegisterEffect(e)"
        const hit=body=>Effects.locate(body,{code,source,location:4},0,0,{sameInstance:true})
        compare(hit(header+"\n"+bullet)?.text,bullet)
        compare(hit("①：自己主要阶段才能发动（同一连锁上最多1次）。自己抽1张。"),null)
        compare(Effects.segments("①：原本持有者对应的以下效果适用。\n●自己：自己抽1张。").length,1)
    }
    function test_timingSeparatesIdenticalDescriptions() {
        const text="这个卡名的①②的效果1回合各能使用1次。\n①：以1张卡为对象才能发动。那张卡破坏。\n②：自己结束阶段发动。自己抽1张。"
        const source="local e=Effect.CreateEffect(c)\ne:SetType(EFFECT_TYPE_IGNITION)\ne:SetRange(LOCATION_MZONE)\n"
            +"e:SetCountLimit(1,id)\ne:SetCategory(CATEGORY_DESTROY)\nc:RegisterEffect(e)\n"
            +"local f=e:Clone()\nf:SetType(EFFECT_TYPE_FIELD+EFFECT_TYPE_TRIGGER_F)\nf:SetCode(EVENT_PHASE+PHASE_END)\n"
            +"f:SetCountLimit(1,id+o)\nf:SetCategory(CATEGORY_DRAW)\nc:RegisterEffect(f)"
        const hit=(phase,chain=1)=>Effects.locate(text,{code,source,location:4},0,0,{sameInstance:true,phase,chain})
        compare(hit(0),null)
        compare(hit(4)?.text,text.split("\n")[1])
        compare(hit(4,2),null)
        compare(hit(512)?.text,text.split("\n")[2])
    }
    function test_graveTriggerAndCost() {
        const text="这个卡名的①②的效果1回合各能使用1次。\n①：把1张卡送去墓地才能发动。从卡组把1只怪兽特殊召唤。\n"
            +"②：这张卡在墓地存在的状态，魔法卡被送去自己墓地的场合才能发动。这张卡特殊召唤。"
        const source="local e=Effect.CreateEffect(c)\ne:SetType(EFFECT_TYPE_IGNITION)\ne:SetRange(LOCATION_MZONE)\n"
            +"e:SetCountLimit(1,id)\ne:SetCategory(CATEGORY_SPECIAL_SUMMON)\nc:RegisterEffect(e)\n"
            +"local f=e:Clone()\nf:SetType(EFFECT_TYPE_FIELD+EFFECT_TYPE_TRIGGER_O)\nf:SetCode(EVENT_TO_GRAVE)\n"
            +"f:SetRange(LOCATION_GRAVE)\nf:SetCountLimit(1,id+o)\nc:RegisterEffect(f)"
        const hit=location=>Effects.locate(text,{code,source,location},0,0,{sameInstance:false})
        compare(hit(4)?.text,text.split("\n")[1])
        compare(hit(16)?.text,text.split("\n")[2])
    }
    function test_triggerZonesAndDuplicateEvents() {
        const body="这个卡名的①②的效果1回合各能使用1次。\n①：这张卡送去墓地的场合才能发动。自己抽1张。\n②：以1张卡为对象才能发动。那张卡破坏。"
        const source="local e=Effect.CreateEffect(c)\ne:SetType(EFFECT_TYPE_TRIGGER_O+EFFECT_TYPE_SINGLE)\n"
            +"e:SetCode(EVENT_TO_GRAVE)\ne:SetCountLimit(1,id)\ne:SetCategory(CATEGORY_DRAW)\nc:RegisterEffect(e)\n"
            +"local f=Effect.CreateEffect(c)\nf:SetType(EFFECT_TYPE_IGNITION)\nf:SetRange(LOCATION_PZONE)\n"
            +"f:SetCountLimit(1,id+o)\nf:SetCategory(CATEGORY_DESTROY)\nc:RegisterEffect(f)"
        const hit=(s,location)=>Effects.locate(body,{code,source:s,location},0,0,{sameInstance:false})
        compare(hit(source,16)?.text,body.split("\n")[1])
        compare(hit(source,8)?.text,body.split("\n")[2])
        compare(hit(source.replace("PZONE","FZONE"),8)?.text,body.split("\n")[2])
        compare(hit(source.replace("SINGLE","FIELD"),8),null)
        compare(hit(source.replace("LOCATION_PZONE","LOCATION_HAND+LOCATION_GRAVE"),16),null)
        compare(hit(source,0),null)
    }
    function test_noDescriptionUsesActivationLocation() {
        // 连接栗子球的两个注册都没有 SetDescription，①解放自身后所在区域会变化。
        const body="1星怪兽1只\n这个卡名的②的效果1回合只能使用1次。\n"
            +"①：对方怪兽的攻击宣言时，把这张卡解放才能发动。那只怪兽的攻击力变成0。\n"
            +"②：这张卡在墓地存在的场合，把1只怪兽解放才能发动。这张卡特殊召唤。"
        const source="local e1=Effect.CreateEffect(c)\ne1:SetType(EFFECT_TYPE_FIELD+EFFECT_TYPE_TRIGGER_O)\n"
            +"e1:SetCategory(CATEGORY_ATKCHANGE)\ne1:SetCode(EVENT_ATTACK_ANNOUNCE)\n"
            +"e1:SetRange(LOCATION_MZONE)\nc:RegisterEffect(e1)\n"
            +"local e2=Effect.CreateEffect(c)\ne2:SetType(EFFECT_TYPE_QUICK_O)\n"
            +"e2:SetCategory(CATEGORY_SPECIAL_SUMMON)\ne2:SetCode(EVENT_FREE_CHAIN)\n"
            +"e2:SetRange(LOCATION_GRAVE)\ne2:SetCountLimit(1,41999284)\nc:RegisterEffect(e2)"
        const hit=(location,script=source,use=null)=>Effects.locate(body,
            {code:41999284,source:script,location},0,0,use)
        compare(hit(4)?.text,body.split("\n")[2])
        compare(hit(16)?.text,body.split("\n")[3])
        compare(hit(4,source,{sameInstance:true}),null)
        compare(hit(16,source,{sameInstance:false})?.text,body.split("\n")[3])
        compare(hit(0),null)
        compare(hit(2),null)
        compare(hit(4,source.replace("LOCATION_GRAVE","LOCATION_MZONE")),null)
        compare(hit(4,source.replace("LOCATION_GRAVE","LOCATION_MZONE+LOCATION_GRAVE")),null)
        compare(hit(4,source.replace("e2:SetRange(LOCATION_GRAVE)","")),null)
    }
}
