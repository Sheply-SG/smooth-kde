// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Layouts

// Narrow task row: metric labels stay beside their values, each value can wrap
// instead of being clipped. The wide table's column structure is not squeezed.
ColumnLayout {
    id: stack
    ThemePalette{id:colors}
    property string cpuText:"—"
    property string ramText:"—"
    property string extraTitle:""
    property string extraText:"—"
    property color valueColor:colors.fg
    spacing:colors.unit(2)
    RowLayout{
        Layout.minimumWidth:0;Layout.fillWidth:true;spacing:colors.unit(6)
        Text{font.family:colors.fontFamily;font.pixelSize:colors.px(12);text:"CPU";color:colors.muted}
        Text{
            objectName:"taskStackCpu";Layout.fillWidth:true;Layout.minimumWidth:0
            font.family:colors.fontFamily;font.pixelSize:colors.px(12);color:stack.valueColor
            text:stack.cpuText;textFormat:Text.PlainText;horizontalAlignment:Text.AlignRight
            wrapMode:Text.WrapAtWordBoundaryOrAnywhere
        }
    }
    RowLayout{
        Layout.minimumWidth:0;Layout.fillWidth:true;spacing:colors.unit(6)
        Text{font.family:colors.fontFamily;font.pixelSize:colors.px(12);text:"RAM";color:colors.muted}
        Text{
            objectName:"taskStackRam";Layout.fillWidth:true;Layout.minimumWidth:0
            font.family:colors.fontFamily;font.pixelSize:colors.px(12);color:stack.valueColor
            text:stack.ramText;textFormat:Text.PlainText;horizontalAlignment:Text.AlignRight
            wrapMode:Text.WrapAtWordBoundaryOrAnywhere
        }
    }
    RowLayout{visible:!!stack.extraTitle;Layout.minimumWidth:0;Layout.fillWidth:true;spacing:colors.unit(6)
        Text{font.family:colors.fontFamily;font.pixelSize:colors.px(12);text:stack.extraTitle;color:colors.muted;Layout.minimumWidth:0;wrapMode:Text.WrapAtWordBoundaryOrAnywhere}
        Text{objectName:"taskStackExtra";Layout.fillWidth:true;Layout.minimumWidth:0;font.family:colors.fontFamily;font.pixelSize:colors.px(12);color:stack.valueColor;text:stack.extraText;textFormat:Text.PlainText;horizontalAlignment:Text.AlignRight;wrapMode:Text.WrapAtWordBoundaryOrAnywhere}
    }
}
