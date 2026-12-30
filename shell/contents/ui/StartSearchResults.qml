// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
ListView {
    id: view
    property var apps: []
    property bool animated: true
    property color accent: "#a88bff"
    property var isPinned: function(id) { return false }
    signal launchRequested(var app)
    signal pinRequested(string desktopId)
    signal folderRequested(string desktopId)
    signal revealRequested(string desktopId)
    signal managerRequested()
    model: apps
    clip:true; spacing:4; currentIndex:-1
    function step(n) {
        if(!count)return
        currentIndex=currentIndex<0?(n>0?0:count-1):(currentIndex+n+count)%count
        positionViewAtIndex(currentIndex,ListView.Contain)
    }
    function activateSelected() {
        if(!count)return false
        launchRequested(apps[Math.max(0,currentIndex)]);return true
    }
    onAppsChanged: currentIndex=-1
    Keys.onDownPressed:step(1)
    Keys.onUpPressed:step(-1)
    Keys.onReturnPressed:activateSelected()
    delegate: Item {
        required property int index
        required property var modelData
        width:view.width;height:Math.max(colors.unit(43),searchTile.implicitHeight)
        ThemePalette{id:colors}
        Rectangle{anchors.fill:parent;radius:11;color:view.currentIndex===index?colors.hover:colors.tile;border.width:view.currentIndex===index?1:0;border.color:view.accent}
        AppTile {
            id:searchTile
            anchors.fill:parent
            app:modelData;listMode:true;listWidth:view.width;animated:view.animated;accent:view.accent
            pinned:!modelData.steam&&view.isPinned(modelData.id)
            canReveal:!modelData.steam;canManagePackages:!modelData.steam
            onLaunch:view.launchRequested(modelData)
            onPin:view.pinRequested(modelData.id)
            onFolder:view.folderRequested(modelData.id)
            onReveal:view.revealRequested(modelData.id)
            onPackageManager:view.managerRequested()
        }
    }
    QQC2.ScrollBar.vertical:QQC2.ScrollBar{}
}
