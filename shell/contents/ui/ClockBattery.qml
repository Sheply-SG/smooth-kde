// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Layouts
import "MeterDisplayLogic.js" as Meter

Item {
    id: badge
    property var batteryData: ({present:false,value:null,charging:false})
    property bool shown: batteryData.present===true
    property bool showPercent: true
    property bool vertical: false
    property color ink: "#f6f6f8"
    property string typeface: ""
    property int pixelSize: 11
    property string description: ""
    readonly property real iconWidth: Math.max(19,Math.round(pixelSize*1.9))
    readonly property real iconHeight: Math.max(15,Math.round(pixelSize*1.36))
    readonly property real gap: Math.max(3,Math.round(pixelSize*.3))
    visible: shown&&batteryData.present===true
    implicitWidth: !batteryData.present?0:vertical?Math.max(iconWidth,showPercent?percentLabel.implicitWidth:0):iconWidth+(showPercent?gap+percentLabel.implicitWidth:0)
    implicitHeight: !batteryData.present?0:vertical?iconHeight+(showPercent?percentLabel.implicitHeight:0):Math.max(iconHeight,showPercent?percentLabel.implicitHeight:0)
    width: implicitWidth
    height: implicitHeight
    Accessible.role: Accessible.StaticText
    Accessible.name: description
    Canvas {
        id: glyph
        objectName: "batteryGlyph"
        width: badge.iconWidth; height: badge.iconHeight
        x: badge.vertical?(badge.width-width)/2:0
        y: badge.vertical?0:(badge.height-height)/2
        property var battery: badge.batteryData
        property color color: badge.ink
        onBatteryChanged: requestPaint()
        onColorChanged: requestPaint()
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onPaint: {
            const c=getContext("2d"); c.reset();c.clearRect(0,0,width,height)
            // Logical 24×18 points. In charge mode the outline + bolt replace
            // the usual fill so the state stays clear even at very small sizes.
            c.save();c.scale(width/24,height/18);c.strokeStyle=color;c.fillStyle=color;c.lineWidth=1.6;c.lineCap="round";c.lineJoin="round"
            c.beginPath();c.roundedRect(1.7,3.8,18,10.4,2,2);c.stroke()
            c.fillRect(21.3,7,1.8,4)
            if(battery.charging){
                c.beginPath();c.moveTo(11.9,5);c.lineTo(7.7,9.5);c.lineTo(10.3,9.5);c.lineTo(9.4,13);c.lineTo(14.1,8.1);c.lineTo(11.2,8.1);c.closePath();c.fill()
            } else if(Meter.percent(battery.value)!==null) {
                c.fillRect(4,6,13.4*battery.value/100,6)
            }
            c.restore()
        }
    }
    Text {
        id: percentLabel
        objectName: "batteryPercent"
        visible: badge.showPercent
        x: badge.vertical?(badge.width-width)/2:badge.iconWidth+badge.gap
        y: badge.vertical?badge.iconHeight:(badge.height-height)/2
        font.family: badge.typeface
        font.pixelSize: badge.pixelSize
        color: badge.ink
        text: Meter.percentText(badge.batteryData.value)
        textFormat: Text.PlainText
    }
}
