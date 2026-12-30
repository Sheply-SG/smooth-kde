// SPDX-License-Identifier: GPL-3.0-only
// Keep concrete controls at their measured natural width; move the whole group
// to the next line if the heading and actions no longer fit side by side.
import QtQuick
import QtQuick.Layouts
GridLayout {
    id: row
    ThemePalette{id:colors}
    Layout.fillWidth:true
    Layout.minimumWidth:0
    property string title:""
    property string value:""
    property color valueColor:colors.accentColor
    property int valueSize:colors.px(22)
    property alias actions:actionGroup.data
    property bool wrapValue:false
    readonly property real actionWidth: {
        let total=0, count=0
        for(const child of actionGroup.children) {
            if(child.visible) { total+=Math.ceil(child.implicitWidth); ++count }
        }
        return total+Math.max(0,count-1)*actionGroup.spacing
    }
    columns: width>=heading.implicitWidth+actionWidth+columnSpacing?2:1
    columnSpacing:colors.unit(8)
    rowSpacing:colors.unit(6)
    RowLayout {
        id:heading;Layout.fillWidth:true;Layout.minimumWidth:0
        spacing:colors.unit(8)
        Text{font.family:colors.fontFamily;text:row.title;color:colors.fg;font.bold:true;wrapMode:Text.WordWrap;Layout.minimumWidth:0}
        Text{font.family:colors.fontFamily;text:row.value;color:row.valueColor;font.bold:true;font.pixelSize:row.valueSize;Layout.fillWidth:true;Layout.minimumWidth:row.wrapValue?0:implicitWidth;wrapMode:row.wrapValue?Text.WordWrap:Text.NoWrap;visible:!!text}
    }
    ActionFlow {
        id:actionGroup;Layout.fillWidth:row.columns===1;Layout.preferredWidth:Math.min(row.width,row.actionWidth)
    }
}
