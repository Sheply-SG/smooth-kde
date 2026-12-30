// SPDX-License-Identifier: GPL-3.0-only
// Visual/controller only. No directory listing, file read, shell or deletion.
// Calls the supplied KDE backend solely on explicit user click/drop.
import QtQuick
import QtQuick.Window
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.draganddrop as DragDrop
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami
Item {
    id:entry
    ThemePalette{id:colors}
    property var service:null
    property bool optedIn:false
    property bool interactionEnabled:true
    property color accent:colors.accentColor
    property int panelLocation:PlasmaCore.Types.BottomEdge
    readonly property bool ready:optedIn&&service!==null&&service.available===true
    readonly property bool canAct:ready&&interactionEnabled&&visible
    readonly property bool canModify:canAct&&service.supportsOperations===true
    property bool dragging:false
    property bool confirming:false
    readonly property bool menuVisible:menu.visible
    property string message:""
    Accessible.role:Accessible.Button
    Accessible.name:i18n("Корзина")
    Accessible.description:ready?(canModify?i18n("Открыть корзину"):i18n("Открыть корзину в файловом менеджере")):i18n("Корзина KDE недоступна")
    activeFocusOnTab:canAct

    // Pure MIME shape check, not a filesystem probe. Never accept remote,
    // trash://, data:, text selections, duplicate paths or a root URL.
    function localUrls(urls) {
        if(!urls||!Number.isInteger(urls.length)||urls.length<1||urls.length>32)return []
        const seen=[];const decoded=[];const accepted=[];let total=0
        for(const url of urls){
            const s=String(url)
            if(!/^file:\/\/\/[^/]/.test(s)||/[\x00-\x1f\x7f]/.test(s)||s.length>2048||seen.includes(s))return []
            // Reject URL fragments/query and dot segments including encoded forms.
            if(/[?#]/.test(s))return []
            let path;try{path=decodeURIComponent(s.slice(7))}catch(_){return []}
            if(path==="/"||decoded.includes(path)||path.split("/").some(part=>part==="."||part===".."))return []
            decoded.push(path)
            total+=s.length;if(total>8192)return []
            seen.push(s);accepted.push(url)
        }
        return accepted
    }
    function openNative(){
        if(!canAct)return false
        menu.visible=false;confirming=false
        return service.openTrash()===true
    }
    function openMenu(){
        if(!canAct)return false
        message="";confirming=false;menu.visible=true
        return true
    }
    function requestEmpty(){
        if(!canModify||!menu.visible)return false
        confirming=true
        Qt.callLater(()=>{if(menu.visible&&confirming)cancelButton.forceActiveFocus()})
        return true
    }
    function confirmEmpty(){
        if(!canModify||!menu.visible||!confirming)return false
        confirming=false;menu.visible=false
        // Explicit confirm in Smooth even if KDE's default confirmation was
        // disabled by the user. Native KIO still applies its own policy.
        return service.emptyTrash()===true
    }
    function cancel(){
        confirming=false;menu.visible=false;message=""
    }
    function requestDrop(urls){
        if(!canModify)return false
        const local=localUrls(urls)
        if(!local.length)return false
        // Native all-or-none writability/trashable validation is only done
        // after the user's actual drop, never on hover or drag-enter.
        return service.trashFiles(local)===true
    }
    onCanActChanged:if(!canAct){cancel();dragging=false}
    onCanModifyChanged:if(!canModify){confirming=false;dragging=false}
    Keys.onPressed:e=>{
        if(!canAct)return
        if(e.key===Qt.Key_Return||e.key===Qt.Key_Enter||e.key===Qt.Key_Space){e.accepted=openNative()}
        else if(e.key===Qt.Key_Menu||(e.key===Qt.Key_F10&&(e.modifiers&Qt.ShiftModifier))){e.accepted=openMenu()}
        else if(e.key===Qt.Key_Escape&&menu.visible){cancel();e.accepted=true}
    }
    Rectangle{
        anchors.fill:parent;anchors.margins:Math.min(3,Math.max(0,Math.min(parent.width,parent.height)/7))
        radius:Math.min(12,width/2,height/2)
        color:entry.dragging?Qt.rgba(entry.accent.r,entry.accent.g,entry.accent.b,.22):hit.containsMouse&&entry.canAct?colors.hover:"transparent"
        border.width:entry.activeFocus||entry.dragging?1:0;border.color:entry.accent
    }
    // Same neutral outline in light/dark; independent of installed icon themes.
    Canvas{
        id:glyph;anchors.centerIn:parent
        width:Math.max(0,Math.min(24,entry.width-10,entry.height-10));height:width
        property color ink:entry.dragging?entry.accent:colors.fg
        opacity:entry.ready?1:.40
        onInkChanged:requestPaint()
        onWidthChanged:requestPaint()
        onPaint:{
            if(width<=0||height<=0)return
            const c=getContext("2d");c.reset();c.scale(width/24,height/24);c.strokeStyle=ink;c.lineWidth=1.6;c.lineCap="round";c.lineJoin="round"
            c.beginPath();c.moveTo(4,6);c.lineTo(20,6);c.moveTo(9,6);c.lineTo(10,3);c.lineTo(14,3);c.lineTo(15,6);c.moveTo(6,7);c.lineTo(7.5,20);c.lineTo(16.5,20);c.lineTo(18,7);c.moveTo(10,10);c.lineTo(10.5,17);c.moveTo(14,10);c.lineTo(13.5,17);c.stroke()
        }
    }
    MouseArea{
        id:hit;anchors.fill:parent
        hoverEnabled:true;acceptedButtons:Qt.LeftButton|Qt.RightButton
        cursorShape:entry.canAct?Qt.PointingHandCursor:Qt.ArrowCursor
        onClicked:e=>{
            if(!entry.canAct)return
            entry.forceActiveFocus()
            if(e.button===Qt.RightButton)entry.openMenu();else entry.openNative()
        }
        QQC2.ToolTip.visible:containsMouse&&!entry.menuVisible
        QQC2.ToolTip.delay:550
        QQC2.ToolTip.text:entry.ready?(entry.canModify?i18n("Корзина"):i18n("Открыть корзину в файловом менеджере")):i18n("Корзина KDE недоступна")
    }
    DragDrop.DropArea {
        anchors.fill:parent
        enabled:entry.canModify
        preventStealing:true
        onDragEnter:event=>{entry.dragging=entry.canModify&&entry.localUrls(event.mimeData.urls).length>0}
        onDragLeave:entry.dragging=false
        onDrop:event=>{
            entry.dragging=false
            // Match KDE's own Trash applet: accepted move only when native
            // trash job was requested. Invalid MIME must not spawn an applet.
            if(entry.requestDrop(event.mimeData.urls))event.accept(Qt.MoveAction)
            else event.accept(Qt.IgnoreAction)
        }
    }
    PlasmaCore.Dialog{
        id:menu;objectName:"trashMenu"
        visible:false;visualParent:entry;location:entry.panelLocation
        type:PlasmaCore.Dialog.PopupMenu;backgroundHints:PlasmaCore.Dialog.NoBackground
        hideOnWindowDeactivate:true
        onVisibleChanged:if(!visible){entry.confirming=false;entry.message=""}
        mainItem:FocusScope{
            width:Math.min(282,Math.max(120,Screen.width>16?Screen.width-16:282))
            height:panel.implicitHeight+20
            Keys.onEscapePressed:entry.cancel()
            Rectangle{anchors.fill:parent;radius:12;color:colors.surface;border.width:1;border.color:colors.border}
            ColumnLayout{
                id:panel;anchors.left:parent.left;anchors.right:parent.right;anchors.top:parent.top;anchors.margins:10;spacing:5
                Text{Layout.fillWidth:true;Layout.minimumWidth:0;font.family:colors.fontFamily;font.pixelSize:colors.px(14);font.bold:true;text:i18n("Корзина");color:colors.fg}
                GlassButton{objectName:"trashOpen";visible:!entry.confirming;Layout.fillWidth:true;icon.name:"document-open";text:i18n("Открыть");leadingLabel:true;onClicked:entry.openNative()}
                GlassButton{objectName:"trashEmpty";visible:!entry.confirming;enabled:entry.canModify;Layout.fillWidth:true;icon.name:"edit-delete";text:i18n("Очистить корзину");leadingLabel:true;onClicked:entry.requestEmpty()}
                Text{
                    visible:!entry.confirming&&!entry.canModify;Layout.fillWidth:true;Layout.minimumWidth:0
                    font.family:colors.fontFamily;font.pixelSize:colors.px(12);color:colors.muted
                    text:i18n("Очистка и перемещение доступны в файловом менеджере.");textFormat:Text.PlainText;wrapMode:Text.WordWrap
                }
                Text{
                    visible:entry.confirming;Layout.fillWidth:true;Layout.minimumWidth:0
                    font.family:colors.fontFamily;font.pixelSize:colors.px(12);color:colors.fg
                    text:i18n("Содержимое корзины будет удалено без возможности восстановления.");textFormat:Text.PlainText;wrapMode:Text.WordWrap
                }
                GlassButton{id:cancelButton;objectName:"trashCancel";visible:entry.confirming;Layout.fillWidth:true;text:i18n("Отмена");onClicked:entry.cancel()}
                GlassButton{objectName:"trashConfirm";visible:entry.confirming;Layout.fillWidth:true;text:i18n("Очистить корзину");accent:colors.light?"#ad2930":"#ff777d";onClicked:entry.confirmEmpty()}
            }
        }
    }
}
