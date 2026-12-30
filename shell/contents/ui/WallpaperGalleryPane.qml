// SPDX-License-Identifier: GPL-3.0-only
// Gallery is opt-in. The only thumbnails are native current image and one explicit file.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import QtQuick.Dialogs as QD
import org.kde.plasma.plasma5support as Plasma5Support
import org.kde.plasma.plasmoid

ColumnLayout {
    id:pane
    Layout.fillWidth:true;Layout.minimumWidth:0
    spacing:colors.unit(7)
    ThemePalette{id:colors}
    property bool galleryOpen:false
    property int panelId:-1
    property int widgetId:-1
    property string undoJson:""
    signal undoEdited(string value)
    signal openingAgain()
    signal wallpaperChanged()
    property var current:null
    property string currentPreview:""
    property string selected:""
    property string selectedPreview:""
    property string status:""
    property bool busy:false
    property bool picking:false
    property string command:""
    property var pending:null
    property var confirmation:null
    readonly property var undo:{
        try{const x=JSON.parse(undoJson);return x&&x.expected&&x.previous?x:null}catch(e){return null}
    }
    readonly property bool canUndo:!!current&&!!undo&&same(current,undo.expected)
    readonly property string program:{
        const path=decodeURIComponent(Qt.resolvedUrl("../tools/wallpaper-gallery.py").toString().replace(/^file:\/\//,""))
        return "/usr/bin/python3 '"+path.replace(/'/g,"'\\''")+"' "
    }
    function hex(s){return encodeURIComponent(s).replace(/%([0-9A-Fa-f]{2})|./g,(m,h)=>h?h.toLowerCase():("0"+m.charCodeAt(0).toString(16)).slice(-2))}
    function same(a,b){return !!a&&!!b&&["screen","desktop","activity","image","plugin"].every(k=>a[k]===b[k])}
    function localUrl(s){return typeof s==="string"&&s.startsWith("file:///")&&s.length<=8192}
    function shortName(s){try{return decodeURIComponent(String(s).split("/").filter(Boolean).pop()||"")}catch(e){return ""}}
    function send(r){
        if(busy)return false
        if(r.op!=="preview"){
            if(panelId<0||widgetId<0){status=i18n("Панель не найдена. Измените обои штатными средствами KDE.");return false}
            r.panel=panelId;r.widget=widgetId
        }
        let h
        try{h=hex(JSON.stringify(r))}catch(e){status=i18n("Изображение недоступно");return false}
        if(!h||h.length>32768)return false
        pending=r;busy=true;status="";command=program+h;engine.connectSource(command);return true
    }
    function refresh(){
        current=null;currentPreview="";confirmation=null;send({op:"query"})
    }
    function openGallery(){
        galleryReady=true;refresh()
    }
    property bool galleryReady:false
    function closeGallery(){
        confirmation=null
        if(!picking&&!busy){selected="";selectedPreview="";current=null;currentPreview="";galleryReady=false}
    }
    onGalleryOpenChanged:if(galleryOpen&&!galleryReady&&!picking&&!busy)openGallery();else if(!galleryOpen)closeGallery()
    function previewFile(path){
        if(!localUrl(path))return
        selected="";selectedPreview="";confirmation=null
        send({op:"preview",path:path})
    }
    function proposeApply(){
        if(!galleryOpen||busy||!current||!selectedPreview||selectedPreview===currentPreview)return
        confirmation={op:"apply",expected:current,path:selectedPreview}
    }
    function proposeUndo(){
        if(!galleryOpen||busy||!canUndo)return
        confirmation={op:"undo",expected:current,previous:undo.previous}
    }
    function confirm(){
        if(!galleryOpen||busy||!confirmation||!same(current,confirmation.expected))return
        const local=confirmation;confirmation=null
        // Save rollback before native write. If the reply is lost, the previous
        // image is still available after a fresh query of the exact screen.
        if(local.op==="apply"){
            const next=Object.assign({},local.expected,{image:local.path})
            undoEdited(JSON.stringify({expected:next,previous:local.expected}))
        }
        send(local)
    }
    function receive(v,r){
        if(!r)return
        if(v?.ok===true){
            if(r.op==="preview"){
                if(localUrl(v.image)){selected=r.path;selectedPreview=v.image;status=""}
            }else if(v.state&&typeof v.state.image==="string"){
                current=v.state;currentPreview=localUrl(v.preview)?v.preview:""
                if(r.op==="apply"&&same(v.previous,r.expected)){
                    undoEdited(JSON.stringify({expected:v.state,previous:v.previous}))
                    status=i18n("Обои изменены на этом мониторе")
                    selected="";selectedPreview="";wallpaperChanged()
                }else if(r.op==="undo"){
                    undoEdited("");status=i18n("Прежние обои восстановлены");selected="";selectedPreview="";wallpaperChanged()
                }
            }
        }else{
            status=v?.status==="stale"?i18n("Обои или монитор изменились. Обновите список."):v?.status==="invalid"?i18n("Изображение недоступно"):v?.status==="not_confirmed"?i18n("Изменение не подтверждено; проверьте настройки KDE"):i18n("Измените обои штатными средствами KDE.")
            if(r.op!=="preview"){current=null;currentPreview=""}
        }
        if(!galleryOpen&&!picking)closeGallery()
    }
    Plasma5Support.DataSource {id:engine;engine:"executable";connectedSources:[]
        onNewData:function(source,data){
            engine.disconnectSource(source);if(source!==pane.command)return
            let v
            try{v=JSON.parse(data.stdout)}catch(e){v={ok:false,status:"unavailable"}}
            const r=pane.pending;pane.command="";pane.pending=null;pane.busy=false
            pane.receive(v,r)
        }
    }
    QD.FileDialog{
        id:picker;title:i18n("Выбрать локальные обои");fileMode:QD.FileDialog.OpenFile
        nameFilters:["Images (*.png *.jpg *.jpeg *.webp *.bmp *.avif)"]
        onAccepted:{pane.picking=false;pane.openingAgain();pane.previewFile(String(selectedFile))}
        onRejected:{pane.picking=false;if(!pane.galleryOpen)pane.closeGallery()}
    }
    Text{Layout.fillWidth:true;text:i18n("Обои этого монитора");font.family:colors.fontFamily;color:colors.fg;font.bold:true;wrapMode:Text.WrapAtWordBoundaryOrAnywhere}
    Text{Layout.fillWidth:true;Layout.minimumWidth:0;text:i18n("Только текущие обои и выбранный вами локальный файл. Другие экраны и стиль стекла не меняются.");font.family:colors.fontFamily;color:colors.muted;font.pixelSize:colors.px(11);wrapMode:Text.WrapAtWordBoundaryOrAnywhere}
    GridLayout{
        Layout.fillWidth:true;Layout.minimumWidth:0;columns:width>=colors.unit(230)?2:1
        columnSpacing:colors.unit(6);rowSpacing:colors.unit(6);uniformCellWidths:true
        Repeater{
            model:[{label:i18n("Текущие"),source:pane.currentPreview,display:pane.shortName(pane.current?.image??"")},{label:i18n("Выбранные"),source:pane.selectedPreview,display:pane.shortName(pane.selectedPreview)}]
            Rectangle{
                required property var modelData
                Layout.fillWidth:true;Layout.minimumWidth:0;implicitHeight:tile.implicitHeight+colors.unit(12)
                color:colors.tile;radius:10
                ColumnLayout{
                    id:tile;anchors.left:parent.left;anchors.right:parent.right;anchors.top:parent.top;anchors.margins:colors.unit(6);spacing:3
                    Text{Layout.fillWidth:true;text:modelData.label;color:colors.fg;font.family:colors.fontFamily;font.bold:true;font.pixelSize:colors.px(12);elide:Text.ElideRight}
                    Rectangle{
                        Layout.fillWidth:true;Layout.preferredHeight:colors.unit(88);color:colors.field;radius:6;clip:true
                        Image{anchors.fill:parent;source:pane.localUrl(modelData.source)?modelData.source:"";sourceSize.width:320;sourceSize.height:180;asynchronous:true;cache:false;fillMode:Image.PreserveAspectFit}
                        Text{anchors.centerIn:parent;visible:!modelData.source;text:"—";color:colors.muted;font.family:colors.fontFamily}
                    }
                    Text{Layout.fillWidth:true;Layout.minimumWidth:0;text:modelData.display||"—";textFormat:Text.PlainText;font.family:colors.fontFamily;color:colors.muted;elide:Text.ElideMiddle;font.pixelSize:colors.px(11)}
                }
            }
        }
    }
    ActionFlow{
        Layout.fillWidth:true
        ActionButton{objectName:"wallpaperPick";text:i18n("Выбрать изображение");enabled:!pane.busy;onClicked:{pane.picking=true;picker.open()}}
        ActionButton{objectName:"wallpaperApply";text:i18n("Применить");enabled:!pane.busy&&!!pane.current&&!!pane.selectedPreview&&pane.selectedPreview!==pane.currentPreview;onClicked:pane.proposeApply()}
        ActionButton{objectName:"wallpaperUndo";text:i18n("Вернуть прежние обои");enabled:!pane.busy&&pane.canUndo;onClicked:pane.proposeUndo()}
        ActionButton{text:i18n("Обновить");enabled:!pane.busy;onClicked:pane.refresh()}
    }
    Rectangle{
        Layout.fillWidth:true;Layout.minimumWidth:0;visible:!!pane.confirmation;implicitHeight:confirmBox.implicitHeight+colors.unit(12);color:colors.tile;radius:9
        ColumnLayout{id:confirmBox;anchors.left:parent.left;anchors.right:parent.right;anchors.top:parent.top;anchors.margins:colors.unit(6)
            Text{Layout.fillWidth:true;Layout.minimumWidth:0;text:pane.confirmation?.op==="undo"?i18n("Восстановить прежние обои только на этом мониторе?"):i18n("Установить выбранные обои только на этом мониторе?");font.family:colors.fontFamily;color:colors.fg;wrapMode:Text.WrapAtWordBoundaryOrAnywhere}
            ActionFlow{
                Layout.fillWidth:true
                ActionButton{text:i18n("Отмена");onClicked:pane.confirmation=null}
                ActionButton{objectName:"wallpaperConfirm";text:i18n("Подтвердить");onClicked:pane.confirm()}
            }
        }
    }
    Text{Layout.fillWidth:true;Layout.minimumWidth:0;visible:pane.busy||!!pane.status;text:pane.busy?i18n("Обновление…"):pane.status;font.family:colors.fontFamily;color:colors.muted;wrapMode:Text.WrapAtWordBoundaryOrAnywhere}
}
