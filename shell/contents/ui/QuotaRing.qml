import QtQuick
import QtQuick.Controls as QQC2
Item {
 id:ring
 property var remaining:null
 property string label:""
 property color accent:"#a88bff"
 implicitWidth:28;implicitHeight:28
 ThemePalette{id:colors}
 Canvas{id:paint;anchors.fill:parent
   onPaint:{
     const c=getContext("2d");c.reset();const r=Math.max(2,Math.min(width,height)/2-3);c.lineWidth=3
     c.strokeStyle=colors.border;c.beginPath();c.arc(width/2,height/2,r,0,Math.PI*2);c.stroke()
     if(Number.isFinite(ring.remaining)){c.strokeStyle=ring.remaining<=15?"#f99191":ring.accent;c.beginPath();c.arc(width/2,height/2,r,-Math.PI/2,-Math.PI/2+Math.PI*2*Math.min(100,Math.max(0,ring.remaining))/100);c.stroke()}
   }
 }
 onRemainingChanged:paint.requestPaint()
 onAccentChanged:paint.requestPaint()
 Connections{target:colors;function onLightChanged(){paint.requestPaint()}}
 Text{font.family:colors.fontFamily;anchors.centerIn:parent;text:Number.isFinite(ring.remaining)?Math.round(ring.remaining):"—";font.pixelSize:colors.px(8);color:colors.fg}
 HoverHandler{id:hover}
 QQC2.ToolTip.visible:hover.hovered&&label.length>0
 QQC2.ToolTip.delay:550
 QQC2.ToolTip.text:label+(Number.isFinite(remaining)?" · "+Math.round(remaining)+"%":" · "+i18n("Нет актуальных данных"))
}
