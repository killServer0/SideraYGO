import QtQuick

// 星芒沿弧线落在本环卡图上。只绘制光点附近的短尾迹，不向整张桌面贴全屏画布。
Item {
    id: trail
    required property point origin
    required property point destination
    required property real progress
    required property real impact
    enabled:false
    readonly property real dx:destination.x-origin.x
    readonly property real dy:destination.y-origin.y
    readonly property real distance:Math.hypot(dx,dy)
    required property real surfaceWidth
    // 以牌桌中线决定出发方向，不随底栏增减环数翻转。靠近边沿时收窄外弧。
    readonly property real side:Math.max(-1,Math.min(1,(origin.x-surfaceWidth/2)/Math.max(1,surfaceWidth*0.16)))
    readonly property real clearance:Math.max(0,Math.min(origin.x,surfaceWidth-origin.x)-20)
    readonly property real outward:side*Math.min(clearance,Math.abs(dy)*0.52,surfaceWidth*0.13)
    // 三次贝塞尔曲线先向外侧下沉，再沿底边收向卡图。中线附近逐渐过渡为直落。
    function pointAt(t) {
        const u=Math.max(0,Math.min(1,(t-0.06)/(impact-0.06)))
        const v=u*u*(3-2*u), w=1-v
        const b=3*w*w*v, c=3*w*v*v, d=v*v*v
        const arc=Math.abs(side)
        return Qt.point(origin.x+(b+0.45*c)*outward+(c*0.12+d)*dx,
                        origin.y+((1-arc)*v+arc*(0.65*b+c+d))*dy)
    }
    readonly property point head:pointAt(progress)
    readonly property real release:Math.max(0,(progress-impact)/(1-impact))
    readonly property real tail:Math.min(0.29,155/Math.max(1,distance))
    readonly property bool glow:Window.window?.appearance?.light ?? true
    Repeater {
        model:18
        delegate:Item {
            required property int index
            readonly property real intensity:1-index/18
            readonly property point a:trail.pointAt(trail.progress-trail.tail*index/18)
            readonly property point b:trail.pointAt(trail.progress-trail.tail*(index+1)/18)
            x:a.x;y:a.y
            width:Math.hypot(b.x-a.x,b.y-a.y)
            transformOrigin:Item.Left
            rotation:Math.atan2(b.y-a.y,b.x-a.x)*180/Math.PI
            visible:width>0.1
            opacity:intensity*(1-trail.release)
            Rectangle {
                visible:trail.glow
                anchors.verticalCenter:parent.verticalCenter
                x:-1;width:parent.width+2;height:14*parent.intensity
                color:"#36298eff"
            }
            Rectangle {
                anchors.verticalCenter:parent.verticalCenter
                x:-0.5;width:parent.width+1;height:6*parent.intensity
                color:"#9b47c7ff"
            }
            Rectangle {
                anchors.verticalCenter:parent.verticalCenter
                width:parent.width+1;height:2.4*parent.intensity
                color:"#edfaff"
            }
        }
    }
    Canvas {
        width:84;height:84
        x:trail.head.x-width/2;y:trail.head.y-height/2
        opacity:Math.min(1,trail.progress*16)*(1-trail.release)
        rotation:trail.progress*43
        scale:0.89+0.6*trail.release
        onPaint:{
            const c=getContext("2d")
            c.reset();c.translate(42,42)
            const halo=c.createRadialGradient(0,0,0,0,0,42)
            halo.addColorStop(0,"#ffffff")
            halo.addColorStop(0.1,"#bcefff")
            halo.addColorStop(0.25,"#bb3eaeff")
            halo.addColorStop(0.55,"#463574ff")
            halo.addColorStop(1,"transparent")
            c.fillStyle=halo;c.fillRect(-42,-42,84,84)
            c.beginPath();c.moveTo(0,-19)
            for(let i=0;i<4;++i){c.quadraticCurveTo(1.8,-1.8,19,0);c.rotate(Math.PI/2)}
            c.closePath();c.fillStyle="#f7feff";c.fill()
        }
    }
}
