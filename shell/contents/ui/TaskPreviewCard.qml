// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Window
import "WindowDragLogic.js" as WindowDrag
import QtQml.Models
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
    // Drag from the regular thumbnail too; keep the menu button context-only.
    property bool allowMonitorDrag: false
    property var monitorScreens: Qt.application.screens
    readonly property bool canDragMove:(allowMonitorDrag||allowMonitorMove)&&validUuid&&windowPid>0&&monitorNames.length>1
    property var moveGesture:null
    property bool movingPreview:false
    property bool movedThisPress:false
    function cancelMoveGesture(){
        const wasMoving=movingPreview
        moveGesture=null;movingPreview=false
        if(wasMoving)monitorMenuChanged(false)
    }
    function beginMoveGesture(x,y){
        cancelMoveGesture()
        movedThisPress=false
        if(!canDragMove)return
        const globalOrigin=mapToGlobal(0,0),globalPress=mapToGlobal(x,y)
        moveGesture={uuid:String(windowId),pid:windowPid,x:x,y:y,origin:globalOrigin,press:globalPress,
            width:width,height:height,screen:String(card.Screen.name??""),
            screens:WindowDrag.snapshot(monitorScreens),names:JSON.stringify(monitorNames)}
    }
    function updateMoveGesture(x,y){
        const g=moveGesture
        if(!g||!canDragMove||!WindowDrag.sameWindow(g,String(windowId),windowPid)){cancelMoveGesture();return}
        if(!movingPreview&&Math.hypot(x-g.x,y-g.y)>=u(14)){
            movedThisPress=true;movingPreview=true;forceActiveFocus();monitorMenuChanged(true)
        }
        if(movingPreview){dragPoint=Qt.point(x,y)}
    }
    property point dragPoint:Qt.point(-1,-1)
    function finishMoveGesture(x,y){
        const g=moveGesture
        let destination=""
        if(movingPreview&&canDragMove&&WindowDrag.sameWindow(g,String(windowId),windowPid)&&g.names===JSON.stringify(monitorNames)){
            // Existing explicit in-card targets remain available even when platform coordinates are unavailable.
            const local=dropFlow.mapFromItem(card,x,y)
            for(let i=0;i<dropRepeater.count;++i){
                const item=dropRepeater.itemAt(i)
                if(item&&local.x>=item.x&&local.x<item.x+item.width&&local.y>=item.y&&local.y<item.y+item.height){
                    destination=item.modelData;break
                }
            }
            if(!destination&&(x<0||y<0||x>=width||y>=height))
                destination=WindowDrag.direct(g,WindowDrag.snapshot(monitorScreens),mapToGlobal(x,y),mapToGlobal(0,0),Qt.size(width,height))
        }
        cancelMoveGesture()
        if(destination&&monitorNames.includes(destination)&&WindowDrag.sameWindow(g,String(windowId),windowPid))
            moveRequested(g.uuid,g.pid,destination)
    }
    onCanDragMoveChanged: if(!canDragMove)cancelMoveGesture()
    onVisibleChanged: if(!visible)cancelMoveGesture()
    onWindowPidChanged: {if(moveGesture)movedThisPress=true;cancelMoveGesture()}
    property var menuTarget:null
    property bool touchMenu:false
    function openMonitorMenu(fromTouch){
        if(!canMove&&!canInteractiveMove&&!(fromTouch&&canDragMove))return false
        menuTarget={uuid:String(windowId),pid:windowPid,names:JSON.stringify(monitorNames)}
        touchMenu=fromTouch
        screenMenu.popup();return true
    }
    function chooseMonitor(output){
        const g=menuTarget
        if(!WindowDrag.sameWindow(g,String(windowId),windowPid)||g.names!==JSON.stringify(monitorNames))return false
        if(!output&&canInteractiveMove){interactiveMoveRequested(g.uuid,g.pid);return true}
        if(output&&(canMove||(touchMenu&&canDragMove))&&monitorNames.includes(output)){
            moveRequested(g.uuid,g.pid,output);return true
        }
        return false
    }
    function touchOverControl(p){
        const contains=(item)=>item.visible&&p.x>=item.x&&p.x<item.x+item.width&&p.y>=item.y&&p.y<item.y+item.height
        return contains(screenButton)||contains(closeControl)
    }
    property bool allowInteractiveMove:false
    signal interactiveMoveRequested(string uuid,int pid)
    readonly property bool canInteractiveMove:allowInteractiveMove&&validUuid&&windowPid>0
    signal moveRequested(string uuid, int pid, string output)
    signal monitorMenuChanged(bool opened)
    readonly property bool canMove: allowMonitorMove && validUuid && windowPid>0 && monitorNames.length>1
    readonly property bool validUuid: typeof windowId === "string" && /^\{?[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\}?$/i.test(windowId)
    signal closeRequested()
    signal activated()
    onWindowIdChanged: {if(moveGesture)movedThisPress=true;cancelMoveGesture();if (wayland.active) wayland.reloadSource()}
    implicitWidth: 188
    implicitHeight: 141
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: caption
    Keys.onReturnPressed: activated()
    Keys.onSpacePressed: activated()
    Keys.onDeletePressed: if (closeable) closeRequested()
    Keys.onEscapePressed:function(event) {
        if (card.moveGesture) {
            card.movedThisPress=true;card.cancelMoveGesture()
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
            // PipeWire only starts rendering while visible. Keep the
            // fallback above this item until the first frame arrives.
            visible: active && status === Loader.Ready
            function reloadSource() {
                source = ""
                if (active) setSource("TaskPreviewPipeWire.qml", {windowUuid: String(card.windowId)})
            }
            onActiveChanged: reloadSource()
            Component.onCompleted: if (active && source.toString().length === 0) reloadSource()
        }

        Loader {
            id: x11
            objectName: "x11ThumbnailLoader"
            anchors.fill: parent
            active: card.captureEnabled && Number.isInteger(card.windowId) && card.windowId > 0 && !card.minimized
            asynchronous: true
            visible: status === Loader.Ready && (item?.thumbnailAvailable ?? false)
            // Some Plasma 6 builds omit the legacy X11 type. Resolve it only
            // when needed; an unavailable component must not break TaskDock.
            source: active ? Qt.resolvedUrl("TaskPreviewX11.qml") : ""
            onLoaded: item.winId = Qt.binding(() => Number(card.windowId))
        }

        Column {
            objectName: "thumbnailFallback"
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

    TapHandler {
        id:previewTouch
        acceptedDevices:PointerDevice.TouchScreen
        gesturePolicy:TapHandler.DragThreshold
        property bool held:false
        property bool overControl:false
        property var pressedIdentity:null
        onPressedChanged:if(pressed){
            held=false;overControl=card.touchOverControl(point.position)
            pressedIdentity={uuid:String(card.windowId),pid:card.windowPid}
        }
        onLongPressed:if(!overControl&&WindowDrag.sameWindow(pressedIdentity,String(card.windowId),card.windowPid)){
            held=true;card.openMonitorMenu(true)
        }
        onTapped:if(!held&&!overControl&&!card.touchOverControl(point.position)&&
            pressedIdentity&&pressedIdentity.uuid===String(card.windowId)&&pressedIdentity.pid===card.windowPid)
                card.activated()
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
        cursorShape: card.movingPreview ? Qt.ClosedHandCursor : Qt.ArrowCursor
        // A pressed preview keeps its local Qt pointer grab until release; no global grabs,
        // fake input or external drag payloads. Esc/cancellation never submits a move.
        preventStealing:card.canDragMove
        onPressed:e=>{
            if(e.source!==Qt.MouseEventNotSynthesized){e.accepted=false;return}
            card.movedThisPress=false
            if(e.button===Qt.LeftButton)card.beginMoveGesture(e.x,e.y)
        }
        onPositionChanged:e=>{if(pressed&&card.moveGesture)card.updateMoveGesture(e.x,e.y)}
        onReleased:e=>{if(e.button===Qt.LeftButton)card.finishMoveGesture(e.x,e.y)}
        onCanceled:card.cancelMoveGesture()
        onClicked: function(e) {
            if(e.button===Qt.MiddleButton&&card.closeable)card.closeRequested()
            else if(e.button===Qt.LeftButton&&!card.movedThisPress)card.activated()
        }
    }

    Rectangle {
        id:dropZones
        z:3
        visible:card.movingPreview && card.canDragMove
        anchors.left:thumb.left;anchors.right:thumb.right
        anchors.verticalCenter:thumb.verticalCenter
        height:Math.min(thumb.height,card.u(64))
        radius:8;color:"#e82b2140";border.color:card.accent
        Column {
            anchors.fill:parent;anchors.margins:4;spacing:2
            AdaptiveText {font.family:card.typeface;width:parent.width;text:qsTr("Перетащите на экран");horizontalAlignment:Text.AlignHCenter;wrapMode:Text.WrapAtWordBoundaryOrAnywhere;color:"white";font.pixelSize:card.px(10)}
            Flow {
                id:dropFlow
                width:parent.width;spacing:2
                Repeater {
                    id:dropRepeater
                    model:card.monitorNames.slice(0,6)
                    Rectangle {
                        required property string modelData
                        width:Math.max(42,Math.floor((parent.width-2*Math.min(card.monitorNames.length-1,2))/Math.min(card.monitorNames.length,3)))
                        height:card.u(card.monitorNames.length>3?19:31);radius:5
                        readonly property point hoverPoint:dropFlow.mapFromItem(card,card.dragPoint.x,card.dragPoint.y)
                        color:card.movingPreview&&hoverPoint.x>=x&&hoverPoint.x<x+width&&hoverPoint.y>=y&&hoverPoint.y<y+height?"#795cf6":"#504466"
                        border.color:card.accent
                        AdaptiveText {font.family:card.typeface;anchors.fill:parent;anchors.margins:2;text:parent.modelData;textFormat:Text.PlainText;elide:Text.ElideRight;horizontalAlignment:Text.AlignHCenter;verticalAlignment:Text.AlignVCenter;color:"white";font.pixelSize:card.px(10)}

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
        onClicked:card.openMonitorMenu(false)
        QQC2.Menu {
            id:screenMenu
            onOpened:card.monitorMenuChanged(true)
            onClosed:{
                card.monitorMenuChanged(false)
                // MenuItem.triggered and closing order can differ between Qt styles.
                const previous=card.menuTarget
                Qt.callLater(()=>{if(!screenMenu.visible&&card.menuTarget===previous){card.menuTarget=null;card.touchMenu=false}})
            }
            QQC2.MenuItem {
                visible:card.canInteractiveMove;enabled:card.canInteractiveMove
                text:qsTr("Переместить окно")
                icon.name:"transform-move"
                onTriggered: card.chooseMonitor("")
            }
            Instantiator {
                model:(card.canMove||(card.touchMenu&&card.canDragMove))?card.monitorNames:[]
                onObjectAdded:(index,item)=>screenMenu.insertItem(index+1,item)
                onObjectRemoved:(index,item)=>screenMenu.removeItem(item)
                delegate: QQC2.MenuItem {
                    required property string modelData
                    text:modelData
                    onTriggered: card.chooseMonitor(modelData)
                }
            }
        }
    }

    Rectangle {
        id:closeControl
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
            acceptedButtons:Qt.LeftButton
            onPressed:e=>{if(e.source!==Qt.MouseEventNotSynthesized)e.accepted=false}
            onClicked: card.closeRequested()
        }
        TapHandler{
            acceptedDevices:PointerDevice.TouchScreen
            gesturePolicy:TapHandler.DragThreshold
            onTapped:if(closeControl.visible&&card.closeable)card.closeRequested()
        }
    }
}
