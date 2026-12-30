// SPDX-License-Identifier: GPL-3.0-only
// KDE's real XDG menu tree. Keeps Kali subcategories rather than flattening every tool.
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.private.kicker as Kicker
ColumnLayout {
    id:view
    ThemePalette{id:colors}
    required property var appletInterface
    property color accent:"#805cf6"
    property bool animated:true
    property bool listMode:false
    property var hiddenIds:[]
    signal hideRequested(string desktopId)
    property var stack:[]
    property var currentModel:menu
    property string title:""
    readonly property int itemCount:currentModel?.count??0
    readonly property bool rootAvailable:menu.count>0
    signal launched(string desktopId)
    signal pinRequested(string desktopId)
    signal folderRequested(string desktopId)
    signal revealRequested(string desktopId)
    signal managerRequested()
    property var isPinned:function(id){return false}
    Kicker.RootModel {
        id:menu
        autoPopulate:false
        appletInterface:view.appletInterface
        flat:false
        sorted:true
        showSeparators:false
        showTopLevelItems:true
        showAllApps:false
        showAllAppsCategorized:false
        showRecentApps:false
        showRecentDocs:false
        showPowerSession:false
        showFavoritesPlaceholder:false
        Component.onCompleted:refresh()
        onRefreshed:{view.stack=[];view.currentModel=menu;view.title=""}
    }
    function desktopId(row){
        let s=String(row?.favoriteId||row?.url||"")
        if(s.startsWith("applications:"))s=s.slice(13)
        else if(s.startsWith("file:///"))s=decodeURIComponent(s.split("/").pop())
        else if(s.startsWith("app:"))s=s.slice(4)
        return /^[A-Za-z0-9._+-]{1,160}\.desktop$/.test(s)?s:""
    }
    function enter(row,name){
        const child=currentModel.modelForRow(row)
        if(!child)return
        stack=stack.concat([{model:currentModel,title:title}]);currentModel=child;title=name
    }
    function back(){
        if(!stack.length)return
        const prev=stack[stack.length-1];stack=stack.slice(0,-1);currentModel=prev.model;title=prev.title
    }
    RowLayout{Layout.minimumWidth:0;
        Layout.fillWidth:true
        GlassButton{text:qsTr("‹ Назад");visible:view.stack.length>0;onClicked:view.back()}
        AdaptiveText{Layout.minimumWidth:0;font.family:colors.fontFamily;text:view.title||qsTr("Все приложения — категории");color:colors.muted;font.pixelSize:colors.px(12);Layout.fillWidth:true;elide:Text.ElideRight}
    }
    Flow {Layout.minimumWidth:0;
        Layout.fillWidth:true
        spacing:4
        Repeater {
            model:view.currentModel
            AppTile {
                id:entry
                required property var model
                required property int index
                readonly property bool isCategory:model.hasChildren===true
                readonly property string nativeId:view.desktopId(model)
                visible:model.isSeparator!==true&&model.disabled!==true&&(isCategory||!nativeId||!view.hiddenIds.includes(nativeId))
                app:({id:nativeId,name:model.display||"",icon:model.decoration||"folder",steam:isCategory||!nativeId})
                canReveal:!!nativeId&&!isCategory;canManagePackages:!isCategory;canHideFromStart:!!nativeId&&!isCategory
                pinned:!!nativeId&&view.isPinned(nativeId)
                accent:view.accent;animated:view.animated;listMode:view.listMode;listWidth:view.width;category:entry.isCategory
                onLaunch: {
                    if(isCategory){view.enter(index,model.display)}
                    else if((!nativeId||!view.hiddenIds.includes(nativeId))&&view.currentModel.trigger(index,"",null)!==false)view.launched(nativeId)
                }
                onHideFromStart:if(nativeId)view.hideRequested(nativeId)
                onPin:if(nativeId)view.pinRequested(nativeId)
                onFolder:if(nativeId)view.folderRequested(nativeId)
                onReveal:if(nativeId)view.revealRequested(nativeId)
                onPackageManager:view.managerRequested()
            }
        }
    }
    Text{Layout.minimumWidth:0;wrapMode:Text.WrapAtWordBoundaryOrAnywhere;font.family:colors.fontFamily;visible:view.itemCount===0;text:qsTr("Нет приложений в этой категории");color:colors.muted;Layout.fillWidth:true}
}
