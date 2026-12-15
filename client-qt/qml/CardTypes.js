.pragma library
.import "Theme.js" as Theme

var types = [
    {name: "全部", value: 0, accent: Theme.own, columns: 1, options: []},
    {name: "怪兽", value: 1, accent: "#f4c48c", columns: 4, options: [
        ["通常", 0x10, "#f4d580"], ["效果", 0x20, "#ffab76"], ["仪式", 0x80, "#86c5ff"], ["灵摆", 0x1000000, "#69e0b0"],
        ["融合", 0x40, "#d5a4fc"], ["同调", 0x2000, "#eff6ff"], ["超量", 0x800000, "#bdc4d7"], ["连接", 0x4000000, "#6ca0ff"]
    ]},
    {name: "魔法", value: 2, accent: "#75e4c9", columns: 3, options: [
        ["通常", 0], ["速攻", 0x10000], ["永续", 0x20000], ["装备", 0x40000], ["场地", 0x80000], ["仪式", 0x80]
    ]},
    {name: "陷阱", value: 4, accent: "#f4a5ce", columns: 3, options: [
        ["通常", 0], ["永续", 0x20000], ["反击", 0x100000]
    ]}
]

var traits = [
    ["调整", 0x1000], ["特召", 0x2000000], ["反转", 0x200000], ["灵魂", 0x200],
    ["同盟", 0x400], ["二重", 0x800], ["卡通", 0x400000]
]

function describe(card) {
    const type = Number(card.type)
    if (!(type & 1)) {
        const group = types.find(t => t.value & type)
        if (!group) return {label: card.typeLabel || "", accent: Theme.own}
        const subtype = group.options.find(option => option[1] & type)
        return {label: (subtype ? subtype[0] : "通常") + group.name, accent: group.accent}
    }
    // 同时保留多种卡框与特性。非效果的额外怪兽不能当成通常怪兽。
    const frames = types[1].options.filter(option => option[1] & type)
    const tags = frames.filter(option => option[1] > 0x20).reverse()
    const names = tags.map(option => option[0])
    if (type & 0x100) names.push("陷阱怪兽")
    if (type & 0x4000) names.push("衍生物")
    for (const [name, bit] of traits)
        if (type & bit) names.push(bit === 0x2000000 ? "特殊召唤" : name)
    for (const [name, bit] of frames)
        if (bit <= 0x20) names.push(name)
    const label = names.length > 1 ? names.join(" · ")
        : names.length && !(type & 0x4100) ? names[0] + "怪兽" : names[0] || "怪兽"
    return {label, accent: (tags[0] || frames[0])?.[2] || types[1].accent}
}
