// SPDX-License-Identifier: GPL-3.0-only
// Compact actions retain natural widths and move as complete controls.
import QtQuick
import QtQuick.Layouts
Flow {
    Layout.fillWidth:true
    Layout.minimumWidth:0
    Layout.preferredWidth:0
    ThemePalette{id:colors}
    spacing:colors.unit(6)
    // LayoutMirroring also mirrors the child content and icon order.
    property bool rtl:Qt.application.layoutDirection===Qt.RightToLeft
    LayoutMirroring.enabled:rtl
    LayoutMirroring.childrenInherit:true
}
