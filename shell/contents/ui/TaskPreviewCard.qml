// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls as QQC2
import QtQml.Models
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami

Item {
    id: card
    property string caption: ""
    property real fontScale:1
    function px(n){return Math.max(8,Math.round(n*fontScale))}
    function u(n){return Math.round(n*Math.max(1,fontScale))}
    property string typeface:Kirigami.Theme.defaultFont.family
    property var iconSource
    property var windowId
    property bool minimized: false
    property bool captureEnabled: false
    property bool selected: false
    property color accent: "#a88bff"
    property bool closeable: false
    property int windowPid: 0
    property var monitorNames: []
    property bool allowMonitorMove: false
    property bool allowInteractiveMove:false
    signal interactiveMoveRequested(string uuid,int pid)
    readonly property bool canInteractiveMove:allowInteractiveMove&&validUuid&&windowPid>0
    signal moveRequested(string uuid, int pid, string output)
    signal monitorMenuChanged(bool opened)
    readonly property bool canMove: allowMonitorMove && validUuid && windowPid>0 && monitorNames.length>1
    readonly property bool validUuid: typeof windowId === "string" && /^\{?[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\}?$/i.test(windowId)
    signal closeRequested()
    signal activated()
    onWindowIdChanged: if (wayland.active) wayland.reloadSource()
    implicitWidth: 188
    implicitHeight: 141
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: caption
    Keys.onReturnPressed: activated()
    Keys.onSpacePressed: activated()
    Keys.onDeletePressed: if (closeable) closeRequested()
    Keys.onEscapePressed:function(event) {
        if (dragProxy.Drag.active) {
            dragProxy.Drag.cancel();dragProxy.Drag.active=false;card.monitorMenuChanged(false)
            event.accepted=true
        } else event.accepted=false
    }

    Rectangle {
        anchors.fill: parent
        anchors.margins: 3
        radius: 11
        color: mouse.containsMouse || card.activeFocus ? "#90654b88" : "#59372e50"
        border.width: card.selected || card.activeFocus ? 2 : 1
        border.color: card.selected || card.activeFocus ? card.accent : "#668a6eb4"
    }

    Rectangle {
        id: thumb
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: 10
        height: Math.max(50,card.height-card.u(44))
        radius: 6
        color: "#b4161222"
        clip: true
        readonly property bool actual: (wayland.item?.available ?? false) || (x11.item?.thumbnailAvailable ?? false)

        // Wayland uses the very same compositor screencasting API as Plasma's
        // native task manager. Loader keeps PipeWire optional and releases
        // the stream immediately when the preview is closed.
        Loader {
            id: wayland
            anchors.fill: parent
            active: card.captureEnabled && card.validUuid
            asynchronous: true
            visible: status === Loader.Ready && (item?.available ?? false)
            function reloadSource() {
                source = ""
                if (active) setSource("TaskPreviewPipeWire.qml", {windowUuid: String(card.windowId)})
            }
            onActiveChanged: reloadSource()
            Component.onCompleted: if (active && source.toString().length === 0) reloadSource()
        }

        Loader {
            id: x11
            anchors.fill: parent
            active: card.captureEnabled && Number.isInteger(card.windowId) && card.windowId > 0 && !card.minimized
            asynchronous: true
            visible: status === Loader.Ready && (item?.thumbnailAvailable ?? false)
            sourceComponent: PlasmaCore.WindowThumbnail { winId: Number(card.windowId) }
        }

        Column {
            anchors.centerIn: parent
            spacing: 5
            visible: !thumb.actual
            Kirigami.Icon {
                width: 43
                height: 43
                anchors.horizontalCenter: parent.horizontalCenter
                source: card.iconSource || "application-x-executable"
            }
            Text {font.family:card.typeface;
                anchors.horizontalCenter: parent.horizontalCenter
                text: card.minimized ? qsTr("Свёрнуто") : qsTr("Эскиз недоступен")
                color: "#b9aaca"
                font.pixelSize:card.px(10)
            }
        }
    }

    AdaptiveText {font.family:card.typeface;
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        anchors.bottomMargin: 9
        horizontalAlignment: Text.AlignHCenter
        text: card.caption
        textFormat: Text.PlainText
        color: "#f6efff"
        font.pixelSize:card.px(12)
        elide: Text.ElideRight
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
        cursorShape: Qt.PointingHandCursor
        onClicked: function(e) { if (e.button === Qt.MiddleButton && card.closeable) card.closeRequested(); else if (e.button === Qt.LeftButton) card.activated() }
    }

    // Internal, user-started drag only; same-window token never leaves this popup.
    Item {
        id:dragProxy
        width:1;height:1
        Drag.source:dragProxy
        Drag.keys:["smooth-window-output"]
        Drag.supportedActions:Qt.MoveAction
    }
    DragHandler {
        id:moveDrag
        enabled:card.canMove
        target:null
        acceptedButtons:Qt.LeftButton
        onTranslationChanged:if(active){dragProxy.x=centroid.position.x;dragProxy.y=centroid.position.y}
        onActiveChanged:{
            if(active) {
                card.forceActiveFocus()
                dragProxy.x=centroid.position.x;dragProxy.y=centroid.position.y
                dragProxy.Drag.active=true;card.monitorMenuChanged(true)
            } else if(dragProxy.Drag.active) {
                dragProxy.Drag.drop();dragProxy.Drag.active=false;card.monitorMenuChanged(false)
            }
        }
        onCanceled:{dragProxy.Drag.cancel();dragProxy.Drag.active=false;card.monitorMenuChanged(false)}
    }
    Rectangle {
        id:dropZones
        z:3
        visible:dragProxy.Drag.active && card.canMove
        anchors.left:thumb.left;anchors.right:thumb.right
        anchors.verticalCenter:thumb.verticalCenter
        height:Math.min(thumb.height,card.u(64))
        radius:8;color:"#e82b2140";border.color:card.accent
        Column {
            anchors.fill:parent;anchors.margins:4;spacing:2
            AdaptiveText {font.family:card.typeface;width:parent.width;text:qsTr("Перетащите на экран");horizontalAlignment:Text.AlignHCenter;wrapMode:Text.WrapAtWordBoundaryOrAnywhere;color:"white";font.pixelSize:card.px(10)}
            Flow {
                width:parent.width;spacing:2
                Repeater {
                    model:card.monitorNames.slice(0,6)
                    Rectangle {
                        required property string modelData
                        width:Math.max(42,Math.floor((parent.width-2*Math.min(card.monitorNames.length-1,2))/Math.min(card.monitorNames.length,3)))
                        height:card.u(card.monitorNames.length>3?19:31);radius:5
                        color:monitorDrop.containsDrag?"#795cf6":"#504466"
                        border.color:card.accent
                        AdaptiveText {font.family:card.typeface;anchors.fill:parent;anchors.margins:2;text:parent.modelData;textFormat:Text.PlainText;elide:Text.ElideRight;horizontalAlignment:Text.AlignHCenter;verticalAlignment:Text.AlignVCenter;color:"white";font.pixelSize:card.px(10)}
                        DropArea {
                            id:monitorDrop;anchors.fill:parent;keys:["smooth-window-output"]
                            onEntered:function(e){if(e.source!==dragProxy)e.accepted=false}
                            onDropped:function(e){
                                if(e.source!==dragProxy||!card.canMove)return
                                const target=parent.modelData
                                if(!card.monitorNames.includes(target))return
                                card.moveRequested(String(card.windowId),card.windowPid,target)
                                e.accept(Qt.MoveAction)
                            }
                        }
                    }
                }
            }
        }
    }

    QQC2.ToolButton {
        id: screenButton
        anchors.top:parent.top; anchors.left:parent.left; anchors.margins:7
        width:card.u(25);height:width;z:2
        visible:card.canMove||card.canInteractiveMove
        icon.name:card.canMove?"video-display":"transform-move"
        Accessible.name:card.canInteractiveMove?qsTr("Переместить окно"):qsTr("Переместить на экран")
        QQC2.ToolTip.visible:hovered
        QQC2.ToolTip.text:Accessible.name
        onClicked:screenMenu.popup()
        QQC2.Menu {
            id:screenMenu
            onOpened:card.monitorMenuChanged(true)
            onClosed:card.monitorMenuChanged(false)
            QQC2.MenuItem {
                visible:card.canInteractiveMove;enabled:card.canInteractiveMove
                text:qsTr("Переместить окно")
                icon.name:"transform-move"
                onTriggered: card.interactiveMoveRequested(String(card.windowId),card.windowPid)
            }
            Instantiator {
                model:card.canMove?card.monitorNames:[]
                onObjectAdded:(index,item)=>screenMenu.insertItem(index+1,item)
                onObjectRemoved:(index,item)=>screenMenu.removeItem(item)
                delegate: QQC2.MenuItem {
                    required property string modelData
                    text:modelData
                    onTriggered: card.moveRequested(String(card.windowId),card.windowPid,modelData)
                }
            }
        }
    }

    Rectangle {
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.margins: 7
        width:card.u(23)
        height:width
        radius: 8
        visible: card.closeable && (mouse.containsMouse || closeMouse.containsMouse || card.activeFocus)
        color: closeMouse.containsMouse ? "#a54b6b" : "#b22e2540"
        Text {font.family:card.typeface; anchors.centerIn: parent; text: "×"; color: "#fff2ff"; font.pixelSize:card.px(17) }
        MouseArea {
            id: closeMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: card.closeRequested()
        }
    }
}
