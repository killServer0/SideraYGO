import QtQuick

Item {
    id: avatar
    property string accountName: ""
    property bool lookupEnabled: true
    property string endpoint: "https://api.moecube.com/accounts/users/"
    property url imageSource: ""
    property real topLeftRadius: 0
    property int generation: 0
    property var pendingRequest: null
    property int attempts: 0
    property int retryDelay: 1000
    readonly property int status: picture.status
    function refresh() {
        ++generation
        timeout.stop()
        retry.stop()
        if(pendingRequest) pendingRequest.abort()
        pendingRequest = null
        attempts = 0
        imageSource = ""
        lookup()
    }
    function retryLater() {
        if(lookupEnabled && accountName.trim().length && attempts < 3 && !retry.running) {
            retry.interval = retryDelay * Math.max(1, attempts)
            retry.start()
        }
    }
    function lookup() {
        if(!lookupEnabled || !accountName.trim().length) return
        const ticket = ++generation
        ++attempts
        if(picture.status === Image.Error) imageSource = ""
        const request = new XMLHttpRequest()
        pendingRequest = request
        request.onreadystatechange = function() {
            if(request.readyState !== XMLHttpRequest.DONE || ticket !== generation) return
            pendingRequest = null
            timeout.stop()
            if(request.status !== 200) {
                // 只重试网络中断、限流和服务临时故障，404 等确定失败不重复请求。
                if(request.status === 0 || request.status === 408 || request.status === 429 || request.status >= 500) retryLater()
                return
            }
            const address = request.responseText.trim()
            // 账号接口返回图片 URL，不能把错误页或本地路径交给 Image。
            if(/^https:\/\/[^\s]+$/i.test(address)) imageSource = address
        }
        request.open("GET", endpoint + encodeURIComponent(accountName.trim()) + ".avatar")
        request.send()
        timeout.restart()
    }
    Timer { id: retry; onTriggered: avatar.lookup() }
    Timer {
        id: timeout; interval: 12000
        onTriggered: {
            ++avatar.generation
            if(avatar.pendingRequest) avatar.pendingRequest.abort()
            avatar.pendingRequest = null
            avatar.retryLater()
        }
    }
    onAccountNameChanged: Qt.callLater(refresh)
    onLookupEnabledChanged: Qt.callLater(refresh)
    onEndpointChanged: Qt.callLater(refresh)
    Component.onCompleted: Qt.callLater(refresh)
    Component.onDestruction: {
        ++generation
        timeout.stop()
        retry.stop()
        if(pendingRequest) pendingRequest.abort()
    }
    Rectangle {
        objectName: "avatarFallback"
        anchors.fill: parent;radius:width/2;visible: picture.status !== Image.Ready
        border.color:"#819cbc"
        gradient: Gradient {
            GradientStop {position:0;color:"#5083aa"}
            GradientStop {position:1;color:"#232c5b"}
        }
        Canvas {
            anchors.fill:parent
            onPaint:{
                const c=getContext("2d");c.reset();c.scale(width/60,height/60)
                c.translate(30,30);c.strokeStyle="#91bcd9";c.lineWidth=1
                c.beginPath();c.arc(0,0,14,0,Math.PI*2);c.stroke()
                c.beginPath();c.moveTo(0,-26);c.lineTo(4,-4);c.lineTo(20,0);c.lineTo(4,4)
                c.lineTo(0,26);c.lineTo(-4,4);c.lineTo(-20,0);c.lineTo(-4,-4);c.closePath()
                c.fillStyle="#d6faff";c.fill();c.stroke()
                c.beginPath();c.moveTo(-16,-16);c.lineTo(16,16);c.moveTo(-16,16);c.lineTo(16,-16);c.stroke()
            }
        }
    }
    Image {
        id: picture; anchors.fill: parent; source: avatar.imageSource
        asynchronous: true; cache: avatar.topLeftRadius > 0
        fillMode: Image.PreserveAspectFit
        visible: status === Image.Ready && avatar.topLeftRadius <= 0
        onSourceChanged: if(roundedPicture.visible) roundedPicture.requestPaint()
        onStatusChanged: {
            if(status === Image.Error) avatar.retryLater()
            else if(status === Image.Ready) retry.stop()
        }
    }
    Canvas {
        id: roundedPicture
        // 按屏幕像素绘制，避免高 DPI 下头像被二次放大。
        width: avatar.width*Screen.devicePixelRatio; height: avatar.height*Screen.devicePixelRatio
        transformOrigin: Item.TopLeft
        scale: 1/Screen.devicePixelRatio
        antialiasing: true
        visible: picture.status === Image.Ready && avatar.topLeftRadius > 0
        onVisibleChanged: if(visible) requestPaint()
        onImageLoaded: requestPaint()
        property url paintedSource: ""
        onPaint: {
            if(!visible || !width || !height) return
            if(paintedSource!==picture.source) {
                if(String(paintedSource)) unloadImage(paintedSource)
                paintedSource=picture.source
            }
            const ctx=getContext("2d"),r=avatar.topLeftRadius*Screen.devicePixelRatio
            ctx.reset()
            ctx.beginPath()
            ctx.moveTo(0,r)
            ctx.arc(r,r,r,Math.PI,1.5*Math.PI)
            ctx.lineTo(width,0);ctx.lineTo(width,height);ctx.lineTo(0,height)
            ctx.closePath();ctx.clip()
            const w=picture.paintedWidth*Screen.devicePixelRatio,h=picture.paintedHeight*Screen.devicePixelRatio
            ctx.drawImage(picture,(width-w)/2,(height-h)/2,w,h)
        }
    }
}
