// SPDX-License-Identifier: GPL-3.0-only
// Known system marks use our own opaque foreground. App/unknown icon art stays
// native; installed themes may contain translucent assets even under isMask.
import QtQuick
import org.kde.kirigami as Kirigami
Item {
    id:g
    property var source:""
    property color ink:"#f6f6f8"
    property bool useVector:true
    property bool fallbackMask:false
    property color fallbackColor:"transparent"
    readonly property string name:typeof source==="string"?source.replace(/-symbolic(?:-rtl)?$/,""):""
    readonly property string kind: !useVector?"":({
        "network-wireless":"wifi","audio-volume-high":"speaker","audio-volume-medium":"speaker","audio-volume-low":"speaker","audio-volume-overamplified":"speaker","audio-volume-muted":"mute","audio-volume-off":"mute",
        "configure":"sliders","view-dashboard":"dashboard","clock":"clock","chronometer":"timer","view-calendar":"calendar",
        "weather-clear":"sun","preferences-desktop-wallpaper":"picture","smooth-clipboard-local-folder":"folder","drive-harddisk":"disk","network-transmit-receive":"transfer","video-display":"monitor","user-desktop":"monitor",
        "battery":"battery","bluetooth":"bluetooth","input-keyboard":"keyboard","virtual-desktops":"dashboard",
        "display-brightness":"sun","audio-input-microphone":"microphone","camera-web":"camera",
        "media-skip-backward":"mediaPrevious","media-skip-forward":"mediaNext","media-playback-start":"mediaPlay","media-playback-pause":"mediaPause"
    })[name]||""
    readonly property bool valid:!!kind||nativeIcon.valid
    implicitWidth:24;implicitHeight:24
    Kirigami.Icon {
        id:nativeIcon;anchors.fill:parent;source:g.source;visible:!g.kind
        isMask:g.fallbackMask;color:isMask?g.ink:g.fallbackColor
    }
    Canvas {
        id:mark;anchors.fill:parent;visible:!!g.kind;antialiasing:true
        Connections {target:g;function onKindChanged(){mark.requestPaint()} function onInkChanged(){mark.requestPaint()}}
        onVisibleChanged:if(visible)requestPaint()
        onWidthChanged:requestPaint()
        onHeightChanged:requestPaint()
        onPaint:{
            const c=getContext("2d");c.reset();c.save()
            const s=Math.min(width,height)/24
            if(s<=0){c.restore();return}
            c.translate((width-24*s)/2,(height-24*s)/2);c.scale(s,s)
            c.strokeStyle=g.ink;c.fillStyle=g.ink;c.lineWidth=2.2;c.lineCap="round";c.lineJoin="round"
            function path(p,close,fill){c.beginPath();c.moveTo(p[0],p[1]);for(let i=2;i<p.length;i+=2)c.lineTo(p[i],p[i+1]);if(close)c.closePath();if(fill)c.fill();else c.stroke()}
            function line(x1,y1,x2,y2){path([x1,y1,x2,y2],false,false)}
            function box(x,y,w,h){c.strokeRect(x,y,w,h)}
            function dot(x,y,r){c.beginPath();c.arc(x,y,r,0,Math.PI*2);c.fill()}
            function circle(x,y,r){c.beginPath();c.arc(x,y,r,0,Math.PI*2);c.stroke()}
            function quadratic(x,y,cx,cy,ex,ey){c.beginPath();c.moveTo(x,y);c.quadraticCurveTo(cx,cy,ex,ey);c.stroke()}
            switch(g.kind){
            case "wifi":
                quadratic(3,8.5,12,0,21,8.5);quadratic(6.5,12,12,6.8,17.5,12);quadratic(9.7,15.4,12,13,14.3,15.4);dot(12,19,1.7);break
            case "speaker": case "mute":
                path([3,9,7,9,12,4.7,12,19.3,7,15,3,15],true,true)
                if(g.kind==="mute"){line(16,9,21,15);line(21,9,16,15)}
                else{quadratic(15.3,8.5,19,12,15.3,15.5);if(g.name!=="audio-volume-low")quadratic(18.5,5.3,25,12,18.5,18.7)}break
            case "sliders":
                line(4,5,20,5);line(4,12,20,12);line(4,19,20,19)
                dot(8,5,2.7);dot(16,12,2.7);dot(10,19,2.7);break
            case "dashboard":
                box(4,4,6,6);box(14,4,6,6);box(4,14,6,6);box(14,14,6,6);break
            case "clock":case "timer":
                circle(12,g.kind==="timer"?13:12,g.kind==="timer"?8:9)
                line(12,g.kind==="timer"?13:12,12,7);line(12,g.kind==="timer"?13:12,16,14)
                if(g.kind==="timer"){line(10,2,14,2);line(12,2,12,4)}break
            case "calendar":
                box(3.8,5.5,16.4,15);line(4,10.5,20,10.5);line(8,3,8,7.5);line(16,3,16,7.5)
                for(let y=14;y<=17;y+=3)for(let x=8;x<=16;x+=4)dot(x,y,.9);break
            case "sun":
                circle(12,12,4.5);for(let i=0;i<8;i++){const a=i*Math.PI/4;line(12+7.5*Math.cos(a),12+7.5*Math.sin(a),12+10*Math.cos(a),12+10*Math.sin(a))}break
            case "disk":
                box(4,4,16,16);circle(12,10,3.8);line(7,17,13,17);dot(17,17,1);break
            case "transfer":
                line(8,3.5,8,20.5);path([4,7.5,8,3.5,12,7.5],false,false);line(16,3.5,16,20.5);path([12,16.5,16,20.5,20,16.5],false,false);break
            case "folder":
                path([3,5,9,5,11,7,21,7,21,20,3,20],true,false);break
            case "picture":
                box(3,4,18,16);circle(15.8,8.5,1.8);path([4,18,9,12.5,13,16,16,12.5,20,17],false,false);break
            case "monitor":
                box(3,4,18,12);line(12,16,12,20);line(8,20,16,20);break
            case "battery":
                box(3,7,16,10);line(21,10,21,14);c.fillRect(6,10,10,4);break
            case "bluetooth":
                path([12,2.8,12,21.2,18.5,15,6,6],false,false);path([12,2.8,18.5,9,6,18],false,false);break
            case "keyboard":
                box(3,6,18,12);for(let x=7;x<=17;x+=5){dot(x,10,.9);dot(x,13,.9)}line(8,15.5,16,15.5);break
            case "microphone":
                c.beginPath();c.moveTo(9,6);c.quadraticCurveTo(9,3,12,3);c.quadraticCurveTo(15,3,15,6);c.lineTo(15,11);c.quadraticCurveTo(15,14,12,14);c.quadraticCurveTo(9,14,9,11);c.closePath();c.stroke()
                c.beginPath();c.moveTo(6,11);c.quadraticCurveTo(6,17,12,17);c.quadraticCurveTo(18,17,18,11);c.stroke();line(12,17,12,21);line(9,21,15,21);break
            case "mediaPrevious":
                c.fillRect(4,5,2.4,14);path([19,5,8,12,19,19],true,true);break
            case "mediaNext":
                path([5,5,16,12,5,19],true,true);c.fillRect(17.6,5,2.4,14);break
            case "mediaPlay":
                path([7,4.5,20,12,7,19.5],true,true);break
            case "mediaPause":
                c.fillRect(6,5,4,14);c.fillRect(14,5,4,14);break
            case "camera":
                box(3,7,12,10);path([15,10,21,7,21,17,15,14],false,false);break
            }
            c.restore()
        }
    }
}
