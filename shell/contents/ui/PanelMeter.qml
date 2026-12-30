// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import "MeterDisplayLogic.js" as Meter
Item {
    id:root
    ThemePalette{id:colors}
    property string form:"compact"
    property string label:""
    property var percent:null
    property string numberText:Meter.percentText(percent)
    property string ringText:numberText
    property bool ringAllowed:true
    property color accent:"#a88bff"
    readonly property real extent:Math.max(0,Math.min(width-4,height-4,colors.unit(35)))
    readonly property bool drawRing:form==="compact"&&ringAllowed&&extent>=colors.unit(24)
    Accessible.name:label+" "+numberText
    Loader{
        active:root.drawRing;visible:active;anchors.centerIn:parent;width:root.extent;height:width
        sourceComponent:Canvas{
            id:paint
            renderStrategy:Canvas.Cooperative
            onPaint:{const c=getContext("2d");c.reset();const r=Math.max(1,Math.min(width,height)/2-2);c.lineWidth=2.5;c.lineCap="round";c.strokeStyle=colors.border;c.beginPath();c.arc(width/2,height/2,r,0,Math.PI*2);c.stroke();const v=Meter.percent(root.percent);if(v!==null&&v>0){c.strokeStyle=root.accent;c.beginPath();c.arc(width/2,height/2,r,-Math.PI/2,-Math.PI/2+Math.PI*2*v/100);c.stroke()}}
            onWidthChanged:requestPaint();onHeightChanged:requestPaint()
            Connections{target:root;function onPercentChanged(){paint.requestPaint()}function onAccentChanged(){paint.requestPaint()}}
            Connections{target:colors;function onBorderChanged(){paint.requestPaint()}}
        }
    }
    Text{
        anchors.centerIn:parent;width:Math.max(0,root.drawRing?root.extent-7:root.width-4)
        text:root.drawRing?root.ringText:root.numberText;textFormat:Text.PlainText;font.family:colors.fontFamily;color:colors.fg;font.bold:true
        font.pixelSize:root.drawRing?colors.px(10):colors.panelPx(13,root.height,1,6);fontSizeMode:Text.HorizontalFit;minimumPixelSize:8;horizontalAlignment:Text.AlignHCenter;elide:Text.ElideRight
    }
}
