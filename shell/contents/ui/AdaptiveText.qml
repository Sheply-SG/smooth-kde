// SPDX-License-Identifier: GPL-3.0-only
// Full text is available through accessibility and hover without changing the displayed value.
import QtQuick
import QtQuick.Controls as QQC2
Text {
    id: label
    textFormat: Text.PlainText
    Accessible.name: text
    property bool fullTooltip: true
    HoverHandler { id: hover }
    QQC2.ToolTip.visible: label.fullTooltip && label.visible && label.truncated && hover.hovered
    QQC2.ToolTip.delay: 500
    QQC2.ToolTip.text: label.text
}
