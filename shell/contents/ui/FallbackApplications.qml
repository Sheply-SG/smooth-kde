// SPDX-License-Identifier: GPL-3.0-only
// Local .desktop category fallback when Kicker is unavailable or has no root.
import QtQuick
import QtQuick.Layouts
import "PinLayout.js" as Pins
ColumnLayout {
    id:view
    ThemePalette{id:colors}
    property var apps:[]
    property var path:[]
    property color accent:"#805cf6"
    property bool animated:true
    property bool listMode:false
    property var isPinned:function(id){return false}
    signal hideRequested(string desktopId)
    signal launchRequested(string token)
    signal pinRequested(string desktopId)
    signal folderRequested(string desktopId)
    signal revealRequested(string desktopId)
    signal managerRequested()
    function directApps(){
        return apps.filter(a=>{const p=a.categoryPath?.length?a.categoryPath:[qsTr("Прочее")];return path.every((c,i)=>p[i]===c)&&p.length===path.length}).sort((a,b)=>a.name.localeCompare(b.name))
    }
    function groups(){
        const seen=Object.create(null)
        for(const a of apps){const p=a.categoryPath?.length?a.categoryPath:[qsTr("Прочее")];if(p.length>path.length&&path.every((c,i)=>p[i]===c)){const k=p[path.length];seen[k]=(seen[k]||0)+1}}
        return Object.keys(seen).sort((a,b)=>a.localeCompare(b)).map(n=>({name:n,count:seen[n]}))
    }
    RowLayout{Layout.minimumWidth:0;
        Layout.fillWidth:true
        GlassButton{text:qsTr("‹ Назад");visible:view.path.length>0;onClicked:view.path=view.path.slice(0,-1)}
        AdaptiveText{Layout.minimumWidth:0;font.family:colors.fontFamily;text:view.path.length?view.path.join(" / "):qsTr("Все приложения — категории");color:colors.muted;font.pixelSize:colors.px(12);Layout.fillWidth:true;elide:Text.ElideRight}
    }
    Flow {Layout.minimumWidth:0;Layout.fillWidth:true;spacing:4
        Repeater{model:view.groups();AppTile{required property var modelData;app:({name:modelData.name+" ("+modelData.count+")",icon:"folder",steam:true});animated:view.animated;accent:view.accent;listMode:view.listMode;listWidth:view.width;category:true;onLaunch:view.path=view.path.concat([modelData.name])}}
        Repeater{model:view.directApps()
            ColumnLayout {
                required property var modelData
                required property int index
                spacing:1
                Text {Layout.minimumWidth:0;wrapMode:Text.WrapAtWordBoundaryOrAnywhere;font.family:colors.fontFamily;
                    visible:view.listMode&&(index===0||Pins.letter(view.directApps()[index-1].name)!==Pins.letter(modelData.name))
                    text:Pins.letter(modelData.name);font.bold:true;color:colors.muted
                    Layout.leftMargin:12;Layout.fillWidth:true
                }
                AppTile {
                    app:modelData;pinned:view.isPinned(modelData.id);animated:view.animated;accent:view.accent
                    listMode:view.listMode;listWidth:view.width;canReveal:true;canManagePackages:true;canHideFromStart:true
                    onHideFromStart:view.hideRequested(modelData.id);onLaunch:view.launchRequested(modelData.token);onPin:view.pinRequested(modelData.id);onFolder:view.folderRequested(modelData.id)
                    onReveal:view.revealRequested(modelData.id);onPackageManager:view.managerRequested()
                }
            }}
    }
}
