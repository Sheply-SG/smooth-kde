// SPDX-License-Identifier: GPL-3.0-only
// Model-view adapter; metadata only until explicit selected preview/copy.
// All native selection uses UUID; no contents copied through a text fallback.
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import "TypedClipboardLogic.js" as Typed

ColumnLayout {
    id:pane
    Layout.fillWidth:true;Layout.minimumWidth:0
    spacing:colors.unit(5)
    ThemePalette{id:colors}
    property var historyModel:null
    property var nativeMove:null
    property string kindFilter:"all"
    property string selectedUuid:""
    property string selectedKind:""
    property int selectedGeneration:-1
    property int generation:0
    property string previewImage:""
    property var previewNames:[]
    property var previewSize:null
    property string previewStatus:""
    property string status:""
    signal nativeRequested()
    signal copied()
    signal closeRequested()
    signal previewRevealed(var item)
    objectName:"typedClipboardPane"
    readonly property bool hasSelection:selectedUuid.length>0&&selectedGeneration===generation
    readonly property bool previewVisible:previewStatus.length>0
    onPreviewVisibleChanged:if(previewVisible)previewScroll.restart();else previewScroll.stop()
    // Wait for the new card and its parent ScrollView to settle their layout.
    Timer{id:previewScroll;interval:80;repeat:false;onTriggered:if(pane.previewVisible)pane.previewRevealed(previewCard)}
    function clearPreview(){previewImage="";previewNames=[];previewSize=null;previewStatus=""}
    function clearSelection(){
        selectedUuid="";selectedKind="";selectedGeneration=-1;clearPreview();rows.currentIndex=-1
    }
    function invalidate(){generation++;clearSelection();status=i18n("История изменилась. Выберите запись заново.")}
    function select(row){
        clearPreview()
        const id=Typed.identity(row?.uuid),kind=Typed.type(row?.type)
        if(!id||!kind){clearSelection();return}
        selectedUuid=id;selectedKind=kind;selectedGeneration=generation
        rows.currentIndex=row.index;status=""
    }
    function currentRow(){
        const row=rows.currentItem
        // Model reorders/resets and delegate turnover invalidate selection.
        if(!hasSelection||!row||row.index!==rows.currentIndex||!Typed.same(row,selectedUuid,selectedKind))return null
        return row
    }
    function previewCurrent(){
        const row=currentRow()
        if(!row){invalidate();return}
        if(previewVisible){clearPreview();return}
        clearPreview()
        if(selectedKind==="image"){
            // Read only explicitly selected native image role after dimension guard.
            const size=Typed.imageSize(row.nativeSize())
            if(!size){previewStatus="unavailable";return}
            const value=Typed.localUri(row.nativeImage())
            if(!value){previewStatus="unavailable";return}
            previewSize=size;previewImage=value;previewStatus="image"
        }else if(selectedKind==="files"){
            // Native URL display role only upon explicit Preview, only local URIs.
            // Filenames, not file contents, no remote provider or file scan.
            const names=Typed.fileNames(row.nativeFiles())
            if(!names){previewStatus="unavailable";return}
            previewNames=names;previewStatus="files"
        }
    }
    function copyCurrent(){
        const row=currentRow()
        if(!row||typeof nativeMove!=="function"){invalidate();return}
        const id=selectedUuid,kind=selectedKind
        // Do not turn URL history into text. Reject unknown/remote URL rows and
        // re-check exact selected item; native moveToTop retains the actual MIME.
        if(kind==="files"&&!Typed.fileNames(row.nativeFiles())){
            status=i18n("Доступны только локальные файлы.");return
        }
        if(!Typed.same(currentRow(),id,kind)){invalidate();return}
        clearSelection()
        try{nativeMove(id)}catch(e){status=i18n("Запись недоступна. Откройте Klipper.");return}
        // moveToTop is void, not a confirmed copy readback. Avoid re-reading the
        // clipboard to verify. Do not send Ctrl+V or focus another application.
        status=i18n("Запись выбрана в Klipper. Вставьте вручную (Ctrl+V).")
        copied()
    }
    onKindFilterChanged:{generation++;clearSelection();status=""}
    Connections {
        target:pane.historyModel;ignoreUnknownSignals:true
        function onRowsAboutToBeInserted(){pane.invalidate()}
        function onRowsAboutToBeRemoved(){pane.invalidate()}
        function onRowsAboutToBeMoved(){pane.invalidate()}
        function onModelAboutToBeReset(){pane.invalidate()}
        function onLayoutAboutToBeChanged(){pane.invalidate()}
        function onDataChanged(){pane.invalidate()}
    }
    Text{Layout.fillWidth:true;text:i18n("Файлы и изображения KDE");color:colors.fg;font.family:colors.fontFamily;font.bold:true;wrapMode:Text.WrapAtWordBoundaryOrAnywhere}
    Text{Layout.fillWidth:true;Layout.minimumWidth:0;text:i18n("Содержимое открывается только по вашему выбору. Копирование сохраняет тип записи; вставка выполняется вручную.");font.family:colors.fontFamily;color:colors.muted;font.pixelSize:colors.px(11);wrapMode:Text.WrapAtWordBoundaryOrAnywhere}
    ActionFlow{
        Layout.fillWidth:true
        ActionButton{text:i18n("Все");checkable:true;checked:pane.kindFilter==="all";onClicked:pane.kindFilter="all"}
        ActionButton{text:i18n("Изображения");checkable:true;checked:pane.kindFilter==="image";onClicked:pane.kindFilter="image"}
        ActionButton{text:i18n("Файлы");checkable:true;checked:pane.kindFilter==="files";onClicked:pane.kindFilter="files"}
        ActionButton{text:"Klipper";onClicked:{pane.clearSelection();pane.nativeRequested()}}
        ActionButton{text:i18n("Закрыть");onClicked:{pane.clearSelection();pane.closeRequested()}}
    }
    ListView {
        id:rows
        objectName:"typedClipboardRows"
        Layout.fillWidth:true;Layout.minimumWidth:0
        Layout.preferredHeight:Math.min(contentHeight,colors.unit(230))
        clip:true;spacing:colors.unit(3)
        visible:count>0
        model:pane.historyModel
        currentIndex:-1;keyNavigationEnabled:false
        boundsBehavior:Flickable.StopAtBounds
        QQC2.ScrollBar.vertical:QQC2.ScrollBar{policy:QQC2.ScrollBar.AsNeeded}
        delegate:QQC2.ItemDelegate{
            id:row
            required property int index
            required property var model
            required property var uuid
            required property var type
            readonly property string kind:Typed.type(type)
            // Expose payload only via explicit selected action, no role bindings.
            function nativeSize(){return model.imageSize}
            function nativeImage(){return model.decoration}
            function nativeFiles(){return model.display}
            width:ListView.view.width
            height:kind?Math.max(colors.unit(44),contentItem.implicitHeight+colors.unit(10)):0
            visible:!!kind
            hoverEnabled:true
            highlighted:pane.selectedUuid===Typed.identity(uuid)&&pane.hasSelection
            Accessible.name:(kind==="image"?i18n("Изображение"):i18n("Файлы"))+" · "+(index+1)
            background:Rectangle{radius:9;color:row.highlighted?Qt.rgba(colors.accentColor.r,colors.accentColor.g,colors.accentColor.b,.15):row.hovered?colors.hover:colors.tile;border.width:row.highlighted?1:0;border.color:colors.accentColor}
            contentItem:RowLayout{
                Layout.minimumWidth:0
                SystemGlyph{source:row.kind==="image"?"preferences-desktop-wallpaper":"smooth-clipboard-local-folder";fallbackMask:true;ink:colors.fg;Layout.preferredWidth:colors.unit(22);Layout.preferredHeight:colors.unit(22)}
                Text{Layout.fillWidth:true;Layout.minimumWidth:0;text:row.Accessible.name;font.family:colors.fontFamily;color:colors.fg;elide:Text.ElideRight}
            }
            onClicked:pane.select(row)
            Keys.onReturnPressed:event=>{pane.select(row);event.accepted=true}
            Keys.onSpacePressed:event=>{if(pane.currentRow()===row)pane.previewCurrent();else pane.select(row);event.accepted=true}
            Keys.onEscapePressed:event=>{pane.clearSelection();event.accepted=true}
        }
    }
    Text{visible:!rows.count;Layout.fillWidth:true;text:i18n("Нет подходящих записей");font.family:colors.fontFamily;color:colors.muted;wrapMode:Text.WrapAtWordBoundaryOrAnywhere}
    ActionFlow{
        Layout.fillWidth:true;visible:pane.hasSelection
        ActionButton{objectName:"typedPreview";text:pane.previewVisible?i18n("Закрыть просмотр"):i18n("Просмотр");onClicked:pane.previewCurrent()}
        ActionButton{objectName:"typedCopy";text:i18n("Копировать");onClicked:pane.copyCurrent()}
    }
    Rectangle{
        id:previewCard;visible:pane.previewVisible;Layout.fillWidth:true;Layout.minimumWidth:0
        implicitHeight:previewBox.implicitHeight+colors.unit(12);color:colors.tile;radius:9
        ColumnLayout{id:previewBox;anchors.left:parent.left;anchors.right:parent.right;anchors.top:parent.top;anchors.margins:colors.unit(6);spacing:4
            Text{visible:pane.previewStatus==="image"&&!!pane.previewSize;Layout.fillWidth:true;text:visible?pane.previewSize.w+" × "+pane.previewSize.h:"";font.family:colors.fontFamily;font.pixelSize:colors.px(11);color:colors.muted}
            Text{visible:pane.previewStatus==="unavailable";Layout.fillWidth:true;Layout.minimumWidth:0;text:i18n("Локальный просмотр недоступен. Откройте запись в Klipper.");font.family:colors.fontFamily;color:colors.muted;wrapMode:Text.WrapAtWordBoundaryOrAnywhere}
            Loader{
                active:pane.previewStatus==="image"&&!!pane.previewImage;visible:active
                Layout.fillWidth:true;Layout.preferredHeight:active?colors.unit(160):0
                sourceComponent:Image{source:pane.previewImage;sourceSize:Qt.size(400,280);cache:false;asynchronous:true;fillMode:Image.PreserveAspectFit}
            }
            Repeater{
                model:pane.previewStatus==="files"?pane.previewNames:[]
                Text{required property string modelData;Layout.fillWidth:true;Layout.minimumWidth:0;text:modelData;textFormat:Text.PlainText;font.family:colors.fontFamily;color:colors.fg;elide:Text.ElideMiddle}
            }
        }
    }
    Text{Layout.fillWidth:true;Layout.minimumWidth:0;visible:!!pane.status;text:pane.status;font.family:colors.fontFamily;color:colors.muted;wrapMode:Text.WrapAtWordBoundaryOrAnywhere}
}
