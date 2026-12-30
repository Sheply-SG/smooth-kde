// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
Item {
    id: root
    property bool active: false
    property string imageUrl: ""
    property string title: ""
    property string detail: ""
    property bool compact: false
    property bool animated: true
    property bool calmMotion: false
    property bool interactionEnabled: true
    property bool flyoutOpen: false
    property real motionScale: 1
    property real textScale: 1
    property color ink: "white"
    property color muted: "#aab0bc"
    property color background: "#28282e"
    property color border: "#50505b"
    signal annotateRequested(string url)
    readonly property bool dragging: heldUrl !== ""
    readonly property string currentUrl: active && imageUrl.startsWith("file:///") && !/[\r\n]/.test(imageUrl) ? imageUrl : ""
    property string heldUrl: ""
    visible: active || dragging
    enabled: interactionEnabled && (active || dragging)
    Accessible.role: Accessible.Button
    Accessible.name: title + (detail ? " · "+detail : "")
    Accessible.onPressAction: if (currentUrl && interactionEnabled && !dragging) annotateRequested(currentUrl)

    // Snapshot one URL at the explicit drag threshold: new notices and expiry
    // must not redirect an in-flight native drag.
    Drag.dragType: Drag.Automatic
    Drag.supportedActions: Qt.CopyAction
    Drag.proposedAction: Qt.CopyAction
    Drag.mimeData: heldUrl ? ({"text/uri-list":heldUrl+"\r\n"}) : ({})
    Drag.onDragFinished: function(action) { root.heldUrl=""; root.Drag.active=false }
    DragHandler {
        id: gesture
        target: null
        enabled: root.interactionEnabled && (!!root.currentUrl || root.dragging)
        acceptedButtons: Qt.LeftButton
        onActiveChanged: {
            if (active && root.currentUrl && !root.dragging) {
                root.heldUrl=root.currentUrl
                root.Drag.active=true
            } else if (!active && root.Drag.active) {
                root.Drag.active=false
                root.heldUrl=""
            }
        }
    }
    TapHandler {
        acceptedButtons: Qt.LeftButton
        gesturePolicy: TapHandler.DragThreshold
        enabled: root.interactionEnabled && !!root.currentUrl && !root.dragging
        onTapped: if (!gesture.active && root.currentUrl) root.annotateRequested(root.currentUrl)
    }
    HoverHandler { id: hover; enabled: root.interactionEnabled && !!root.currentUrl && !root.dragging; cursorShape: Qt.ArrowCursor }
    RowLayout {
        id: contents
        anchors.fill: parent
        anchors.margins: Math.max(3,Math.min(7,root.height*.1))
        spacing: 7
        transformOrigin: Item.Center
        Rectangle {
            id: thumb
            Layout.fillHeight: true
            Layout.preferredWidth: root.compact ? Math.max(1,contents.width) : Math.max(18,Math.min(74,contents.height*1.6))
            Layout.maximumWidth: root.compact ? contents.width : Math.max(18,contents.width*.42)
            radius: Math.min(7,height*.22)
            color: root.background
            border.color: root.border
            clip: true
            Image {
                id: picture
                objectName: "screenshotThumbnail"
                anchors.fill: parent; anchors.margins: 2
                source: root.heldUrl || root.currentUrl
                sourceSize.width: 220
                sourceSize.height: 140
                asynchronous: true
                cache: false
                fillMode: Image.PreserveAspectFit
            }
            Kirigami.Icon {
                anchors.centerIn: parent
                width: Math.max(1,Math.min(22,parent.width-4)); height: Math.max(1,Math.min(22,parent.height-4))
                visible: picture.status!==Image.Ready
                source: "image-x-generic"
            }
        }
        ColumnLayout {
            visible: !root.compact && contents.width>90
            Layout.fillWidth: true; Layout.minimumWidth: 0; spacing: 0
            Text { Layout.fillWidth: true; Layout.minimumWidth: 0; color:root.ink; font.bold:true; font.pixelSize:Math.max(8,Math.min(15*root.textScale,(contents.height-1)*.43)); text:root.title; textFormat:Text.PlainText; elide:Text.ElideRight }
            Text { Layout.fillWidth: true; Layout.minimumWidth: 0; visible:contents.height>=30; color:root.muted; font.pixelSize:Math.max(7,Math.min(11*root.textScale,(contents.height-1)*.32)); text:root.detail; textFormat:Text.PlainText; elide:Text.ElideRight }
        }
    }
    QQC2.ToolTip {
        id: preview
        objectName: "screenshotHoverPreview"
        popupType: QQC2.Popup.Window
        visible: hover.hovered && !root.flyoutOpen && !!root.currentUrl && !root.dragging
        delay: 400
        timeout: 60000
        padding: 8
        contentItem: Column {
            spacing: 5
            width: 250
            Image {
                objectName: "screenshotHoverImage"
                width: parent.width; height: 145
                source: preview.visible ? root.currentUrl : ""
                sourceSize.width: 500; sourceSize.height: 300
                fillMode: Image.PreserveAspectFit
                asynchronous: true; cache: false
            }
            Text { width:parent.width; text:root.title; textFormat:Text.PlainText; elide:Text.ElideRight; color:root.ink; font.bold:true }
            Text { width:parent.width; text:root.detail; textFormat:Text.PlainText; elide:Text.ElideRight; color:root.muted }
        }
        background: Rectangle { radius: 11; color:root.background; border.color:root.border }
    }
    function arrival() {
        enter.stop()
        contents.scale=1; contents.opacity=1
        if (root.active && root.currentUrl && root.animated && !root.dragging) {
            contents.scale=root.calmMotion ? 1 : .86
            contents.opacity=.45
            enter.start()
        }
    }
    onCurrentUrlChanged: arrival()
    ParallelAnimation {
        id: enter
        NumberAnimation { target:contents; property:"scale"; to:1; duration: Math.max(60,Math.round(210*root.motionScale)); easing.type:Easing.OutCubic }
        NumberAnimation { target:contents; property:"opacity"; to:1; duration: Math.max(60,Math.round(150*root.motionScale)); easing.type:Easing.OutQuad }
    }
}
