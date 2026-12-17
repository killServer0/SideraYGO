import QtQuick

Text {
    id: title
    required property string fullName
    textFormat: Text.PlainText
    // 先按实际字宽试排，超限才从整段中间省略，给开头和末尾各留一半。
    FontMetrics { id: measure; font: title.font }
    function fits(value) {
        const chars=Array.from(value)
        let start=0
        for (let row=0; row<maximumLineCount; ++row) {
            let end=start
            while(end<chars.length && measure.advanceWidth(chars.slice(start,end+1).join(""))<=width-1)++end
            if(end===chars.length)return true
            start=end
        }
        return false
    }
    text: {
        if (width<=1) return ""
        if (fits(fullName)) return fullName
        // 每行行尾可能放不下一个完整字，按半个字宽收紧后重试。
        const step=Math.max(1,font.pixelSize/2)
        for(let size=(width-1)*maximumLineCount;size>0;size-=step) {
            const result=measure.elidedText(fullName,Qt.ElideMiddle,size)
            if(fits(result))return result
        }
        return ""
    }
    wrapMode: Text.WrapAnywhere
}
