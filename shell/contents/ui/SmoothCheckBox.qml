// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
QQC2.CheckBox {
    id: control
    ThemePalette{id:colors}
    font.family:colors.fontFamily
    font.pixelSize:colors.px(12)
    Accessible.name:text
    Layout.fillWidth:text.length>0
    Layout.minimumWidth:Math.min(implicitWidth,text.length>0?colors.unit(44):colors.unit(24))
    implicitHeight:Math.max(colors.unit(28),Math.ceil(label.implicitHeight)+topPadding+bottomPadding,(indicator?indicator.implicitHeight:0)+topPadding+bottomPadding)
    contentItem:Text {
        id:label
        text:control.text;textFormat:Text.PlainText
        font:control.font;color:colors.fg
        wrapMode:Text.WrapAtWordBoundaryOrAnywhere
        verticalAlignment:Text.AlignVCenter
        leftPadding:control.mirrored?0:(control.indicator?control.indicator.width+control.spacing:0)
        rightPadding:control.mirrored?(control.indicator?control.indicator.width+control.spacing:0):0
    }
}
