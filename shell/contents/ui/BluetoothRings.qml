// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import "BatteryRings.js" as Rings
Item {
    id:root
    property var info: ({available:false,devices:[]})
    property string preferences:"auto"
    property color accent:colors.accentColor
    property bool vertical:false
    property int maxRings:4
    property real ringSize:colors.unit(27)
    readonly property var devices:Rings.visible(info,preferences,maxRings)
    readonly property int count:devices.length
    signal clicked()
    ThemePalette{id:colors}
    readonly property real gap:colors.unit(4)
    implicitWidth:count===0?0:vertical?ringSize:count*ringSize+(count-1)*gap
    implicitHeight:count===0?0:vertical?count*ringSize+(count-1)*gap:ringSize
    visible:count>0
    Grid {
        anchors.centerIn:parent
        columns:root.vertical?1:Math.max(1,root.count)
        spacing:root.gap
        Repeater {
            model:root.devices
            delegate:Item {
                id:cell
                required property var modelData
                width:root.ringSize;height:root.ringSize
                Canvas {
                    id:ring
                    anchors.fill:parent
                    property int battery:cell.modelData.battery
                    property color arcColor:battery<=15?"#ec7272":root.accent
                    onBatteryChanged:requestPaint()
                    onArcColorChanged:requestPaint()
                    onWidthChanged:requestPaint()
                    onHeightChanged:requestPaint()
                    Connections{target:colors;function onBorderChanged(){ring.requestPaint()}}
                    onPaint:{
                        const c=getContext("2d");c.reset()
                        const stroke=Math.max(2,width*.105)
                        const r=Math.max(1,Math.min(width,height)/2-stroke/2-1)
                        c.lineWidth=stroke
                        c.strokeStyle=colors.border;c.beginPath();c.arc(width/2,height/2,r,0,Math.PI*2);c.stroke()
                        if(battery>0){c.strokeStyle=arcColor;c.lineCap="round";c.beginPath();c.arc(width/2,height/2,r,-Math.PI/2,-Math.PI/2+Math.PI*2*battery/100);c.stroke()}
                    }
                }
                Text {
                    anchors.centerIn:parent
                    text:String(cell.modelData.battery);textFormat:Text.PlainText
                    font.family:colors.fontFamily
                    font.pixelSize:Math.min(colors.panelPx(11,cell.height,1,1),Math.floor(cell.width*.35))
                    color:colors.fg
                }
                QQC2.Button {
                    anchors.fill:parent
                    background:Item{}
                    contentItem:Item{}
                    onClicked:root.clicked()
                    Accessible.name:cell.modelData.name+" · "+cell.modelData.battery+"%"
                    QQC2.ToolTip.visible:hovered
                    QQC2.ToolTip.delay:450
                    QQC2.ToolTip.text:Rings.tooltip(cell.modelData.name)+" · "+cell.modelData.battery+"%"
                }
            }
        }
    }
}
