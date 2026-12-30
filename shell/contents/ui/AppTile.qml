// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
Item {
    id: tile
    required property var app
    // Konsole's desktop entry uses utilities-terminal, which some themes
    // resolve to an unreadably tiny symbolic icon. Prefer its exact app alias.
    readonly property bool konsoleTile:!category&&app?.id==="org.kde.konsole.desktop"
    Kirigami.Icon{id:konsoleAliasProbe;visible:false;width:24;height:24;source:tile.konsoleTile?"org.kde.konsole":""}
    readonly property var displayIcon:konsoleTile&&konsoleAliasProbe.valid?"org.kde.konsole":(app?.icon||"application-x-executable")
    property bool pinned:false
    property bool listMode:false
    property real listWidth:280
    property bool category:false
    property bool animated:true
    property color accent:"#805cf6"
    signal launch()
    signal pin()
    signal folder()
    signal reveal()
    signal packageManager()
    signal newInstance()
    onNewInstance: launch()
    // Pinned grid keeps internal reorder; other installed app tiles export a native application ID.
    property bool pinDragEnabled:false
    property bool canHideFromStart:false
    signal hideFromStart()
    property bool canReveal:false
    property bool canManagePackages:false
    signal pinDropped(string sourceId, string targetId, string mode)
    readonly property string dragMode: !drop.containsDrag ? "" : ((listMode ? drop.drag.y / Math.max(height,1) : drop.drag.x / Math.max(width,1)) < .30 ? "before" : (listMode ? drop.drag.y / Math.max(height,1) : drop.drag.x / Math.max(width,1)) > .70 ? "after" : "folder")
    function alternateLaunch() { if (category || app.steam) launch(); else newInstance() }
    implicitWidth:listMode?Math.max(1,listWidth):colors.unit(92)
    implicitHeight:listMode?Math.max(colors.unit(40),listLabel.implicitHeight+colors.unit(12),colors.unit(36)):Math.max(colors.unit(82),gridLabel.implicitHeight+colors.unit(50))
    QQC2.ToolTip.visible:mouse.containsMouse&&(tile.listMode?listLabel.truncated:gridLabel.truncated)
    QQC2.ToolTip.text:tile.app.name||""
    QQC2.ToolTip.delay:500
    ThemePalette{id:colors}
    Accessible.role:Accessible.Button
    Accessible.name:app.name||""
    activeFocusOnTab:true
    Keys.onReturnPressed:function(e){if(e.modifiers & Qt.ShiftModifier)tile.alternateLaunch();else tile.launch()}
    Keys.onSpacePressed:tile.launch()
    Keys.onMenuPressed:menu.popup()
    Rectangle{anchors.fill:parent;anchors.margins:3;radius:13;color:mouse.containsMouse||tile.activeFocus||tile.dragMode==="folder"?colors.hover:"transparent";border.width:tile.activeFocus||tile.dragMode==="folder"?1:0;border.color:tile.accent}
    ColumnLayout{
        visible:!tile.listMode
        anchors.centerIn:parent; width:Math.max(1,parent.width-colors.unit(8)); spacing:colors.unit(6)
        Kirigami.Icon{id:ico;source:tile.displayIcon;visible:valid;Layout.preferredWidth:colors.unit(36);Layout.preferredHeight:colors.unit(36);Layout.alignment:Qt.AlignHCenter;scale:mouse.pressed?.9:mouse.containsMouse?1.08:1;Behavior on scale{enabled:tile.animated;SpringAnimation{spring:3;damping:.36}}}
        Rectangle{visible:!ico.valid;Layout.preferredWidth:colors.unit(36);Layout.preferredHeight:colors.unit(36);Layout.alignment:Qt.AlignHCenter;radius:9;color:colors.hover;Text{font.family:colors.fontFamily;anchors.centerIn:parent;text:String(tile.app.name||"?").slice(0,1);color:colors.fg;font.pixelSize:colors.px(20)}}
        Text{id:gridLabel;font.family:colors.fontFamily;text:tile.app.name||"";textFormat:Text.PlainText;color:colors.fg;font.pixelSize:colors.px(11);horizontalAlignment:Text.AlignHCenter;wrapMode:Text.WrapAtWordBoundaryOrAnywhere;maximumLineCount:2;elide:Text.ElideRight;Layout.fillWidth:true;Layout.minimumWidth:0}
    }
    RowLayout{
        visible:tile.listMode
        anchors.fill:parent;anchors.leftMargin:colors.unit(12);anchors.rightMargin:colors.unit(12);spacing:colors.unit(10)
        Kirigami.Icon{id:listIcon;source:tile.displayIcon;visible:valid;Layout.preferredWidth:colors.unit(24);Layout.preferredHeight:colors.unit(24)}
        Rectangle{visible:!listIcon.valid;Layout.preferredWidth:colors.unit(24);Layout.preferredHeight:colors.unit(24);radius:6;color:colors.hover;Text{font.family:colors.fontFamily;anchors.centerIn:parent;text:String(tile.app.name||"?").slice(0,1);color:colors.fg;font.pixelSize:colors.px(14)}}
        Text{id:listLabel;font.family:colors.fontFamily;text:tile.app.name||"";textFormat:Text.PlainText;color:colors.fg;font.pixelSize:colors.px(13);Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WrapAtWordBoundaryOrAnywhere;maximumLineCount:2;elide:Text.ElideRight}
        Kirigami.Icon{visible:tile.category;source:"go-next";Layout.preferredWidth:16;Layout.preferredHeight:16;color:colors.muted}
    }
    QQC2.Menu {
        id:menu
        QQC2.MenuItem { text:qsTr("Открыть"); onTriggered:tile.launch() }
        QQC2.MenuItem { visible:!tile.category&&!tile.app.steam; text:qsTr("Новый экземпляр"); onTriggered:tile.alternateLaunch() }
        QQC2.MenuItem { visible:!tile.app.steam; text:tile.pinned?qsTr("Открепить"):qsTr("Закрепить"); onTriggered:tile.pin() }
        QQC2.MenuItem { visible:!tile.app.steam; text:qsTr("В папку…"); onTriggered:tile.folder() }
        QQC2.MenuItem { visible:tile.canHideFromStart&&!tile.category&&!tile.app.steam; text:qsTr("Скрыть из меню приложений"); onTriggered:tile.hideFromStart() }
        QQC2.MenuItem { visible:tile.canReveal; text:qsTr("Показать файл .desktop"); onTriggered:tile.reveal() }
        QQC2.MenuItem { visible:tile.canManagePackages; text:qsTr("Менеджер программ"); onTriggered:tile.packageManager() }
    }
    MouseArea {
        id:mouse; anchors.fill:parent; hoverEnabled:true
        acceptedButtons:Qt.LeftButton|Qt.RightButton|Qt.MiddleButton; cursorShape:Qt.PointingHandCursor
        onClicked:function(e){if(e.button===Qt.RightButton)menu.popup();else if(e.button===Qt.MiddleButton || (e.modifiers&Qt.ShiftModifier))tile.alternateLaunch();else tile.launch()}
    }
    // Internal drag only, using the pin's desktop ID, not arbitrary external data.
    Item {
        id:proxy
        width:1;height:1;x:tile.width/2;y:tile.height/2
        Drag.source:tile
        Drag.keys:["smooth-start-pin"]
        Drag.supportedActions:Qt.MoveAction
        Drag.hotSpot.x:0;Drag.hotSpot.y:0
    }
    DragHandler {
        id:pinDrag
        enabled:tile.pinDragEnabled && !!tile.app.id
        target:null
        onTranslationChanged:{if(active){proxy.x=centroid.position.x;proxy.y=centroid.position.y}}
        acceptedButtons:Qt.LeftButton
        onActiveChanged:{
            if(active){proxy.x=centroid.position.x;proxy.y=centroid.position.y;proxy.Drag.active=true}
            else if(proxy.Drag.active){proxy.Drag.drop();proxy.Drag.active=false;proxy.x=tile.width/2;proxy.y=tile.height/2}
        }
        onCanceled:{proxy.Drag.cancel();proxy.Drag.active=false}
    }
    Item {
        id:launcherDragSource
        Drag.dragType:Drag.Automatic
        Drag.supportedActions:Qt.CopyAction
        Drag.mimeData:{"text/uri-list":"applications:"+tile.app.id+"\r\n"}
    }
    DragHandler {
        enabled:!tile.pinDragEnabled&&!tile.category&&!tile.app.steam&&/^[A-Za-z0-9._+-]{1,160}\.desktop$/.test(tile.app.id||"")
        target:null
        acceptedButtons:Qt.LeftButton
        onActiveChanged:if(active)launcherDragSource.Drag.active=true;else launcherDragSource.Drag.active=false
        onCanceled:launcherDragSource.Drag.cancel()
    }
    DropArea {
        id:drop; anchors.fill:parent; enabled:tile.pinDragEnabled
        keys:["smooth-start-pin"]
        onEntered:function(e){if(!e.source||e.source===tile||!e.source.pinDragEnabled||!e.source.app?.id)e.accepted=false}
        onDropped:function(e){
            if(!e.source||e.source===tile||!e.source.pinDragEnabled||!e.source.app?.id)return
            const f=tile.listMode?e.y/Math.max(height,1):e.x/Math.max(width,1)
            tile.pinDropped(e.source.app.id,tile.app.id,f<.30?"before":f>.70?"after":"folder")
            e.accept(Qt.MoveAction)
        }
    }
    Rectangle {
        visible:tile.dragMode==="before"||tile.dragMode==="after"
        color:tile.accent;radius:2
        x:tile.listMode?4:tile.dragMode==="before"?0:tile.width-width
        y:tile.listMode?(tile.dragMode==="before"?0:tile.height-height):5
        width:tile.listMode?tile.width-8:3
        height:tile.listMode?3:tile.height-10
    }
}
