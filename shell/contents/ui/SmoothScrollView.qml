// SPDX-License-Identifier: GPL-3.0-only
// Reserve a logical gutter when native style overlays its vertical scrollbar.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
QQC2.ScrollView {
    id: view
    readonly property real usableWidth:Math.max(1,availableWidth-(QQC2.ScrollBar.vertical?.visible?QQC2.ScrollBar.vertical.width:0))
    contentWidth:usableWidth
    clip:true
    Layout.minimumWidth:0
    Layout.minimumHeight:0
    QQC2.ScrollBar.horizontal.policy:QQC2.ScrollBar.AlwaysOff
}
