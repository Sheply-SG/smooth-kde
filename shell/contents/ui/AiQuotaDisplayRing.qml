// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
Item{
    id:ring
    property var amounts:[]
    property string provider:"other"
    property string label:""
    property bool showMark:false
    property bool showNumber:false
    property color accent:"#a88bff"
    ThemePalette{id:colors}
    implicitWidth:30;implicitHeight:30
    Canvas{
        id:paint;anchors.fill:parent
        onPaint:{
            const c=getContext("2d");c.reset()
            const list=ring.amounts.slice(0,3),n=Math.max(1,list.length)
            const r=Math.max(2,Math.min(width,height)/2-2)
            const line=n===1?2.8:2.1,step=line+1
            for(let i=0;i<n;i++){
                const radius=Math.max(2,r-i*step),w=list[i]||{}
                c.lineWidth=line;c.strokeStyle=colors.border;c.beginPath();c.arc(width/2,height/2,radius,0,Math.PI*2);c.stroke()
                if(typeof w.value==="number"&&Number.isFinite(w.value)){
                    c.strokeStyle=w.left!==null&&w.left<=15?colors.warningText:ring.accent
                    c.beginPath();c.arc(width/2,height/2,radius,-Math.PI/2,-Math.PI/2+Math.PI*2*Math.max(0,Math.min(100,w.value))/100);c.stroke()
                }
            }
        }
    }
    onAmountsChanged:paint.requestPaint()
    onAccentChanged:paint.requestPaint()
    Connections{target:colors;function onLightChanged(){paint.requestPaint()}function onContrastChanged(){paint.requestPaint()}}
    AiQuotaMark{anchors.centerIn:parent;width:ring.amounts.length>1?10:13;height:width;visible:ring.showMark;provider:ring.provider;label:ring.label;ink:colors.fg}
    Text{anchors.centerIn:parent;visible:ring.showNumber&&!ring.showMark;text:Number.isFinite(ring.amounts[0]?.value)?Math.round(ring.amounts[0].value):"—";font.family:colors.fontFamily;color:colors.fg;font.pixelSize:colors.px(8)}
}
