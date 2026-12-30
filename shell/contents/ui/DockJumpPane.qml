// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import "DockJumpLogic.js" as Logic
Item {
    id:pane
    required property string desktopId
    required property var isCurrent
    property string caption:""
    signal back()
    signal invoked()
    signal newWindow()
    signal reveal()
    // Synthetic QA may supply a local mock; production uses the optional KDE backend.
    property var serviceOverride:null
    property var recentOverride:null
    property var backend:null
    property var recentBackend:null
    property var staticEntries:[]
    property var recentEntries:[]
    property bool recentRequested:false
    property bool recentReady:false
    property string note:""
    ThemePalette{id:colors}
    readonly property bool current:allowed()
    function allowed(){return !!Logic.bareId(desktopId)&&isCurrent()}
    function prepare(){
        if(!allowed())return false
        staticEntries=[]
        // Stock backend special-cases systemsettings with usage history.
        // Leave this optional app's dynamic actions to the explicit recents disclosure.
        if(/^systemsettings\.desktop$/i.test(desktopId))return false
        if(serviceOverride)backend=serviceOverride
        else {
            const c=Qt.createComponent("org.kde.plasma.private.taskmanager","Backend")
            if(c.status===Component.Ready)backend=c.createObject(pane)
            c.destroy()
        }
        if(!backend||typeof backend.jumpListActions!=="function")return false
        staticEntries=Logic.staticActions(backend.jumpListActions("applications:"+desktopId,pane))
        return true
    }
    function runStatic(index){
        if(!allowed()||!Number.isInteger(index)||index<0||index>=staticEntries.length)return false
        const action=staticEntries[index]
        if(!Logic.staticActions([action]).length)return false
        action.trigger();invoked();return true
    }
    function loadRecent(){
        if(!allowed()||recentRequested)return false
        recentRequested=true
        if(recentOverride)recentBackend=recentOverride
        else{
            const c=Qt.createComponent(Qt.resolvedUrl("NativeDockRecent.qml"))
            if(c.status===Component.Ready)recentBackend=c.createObject(pane,{desktopId:desktopId})
            c.destroy()
        }
        if(!recentBackend||typeof recentBackend.read!=="function")return false
        recentReady=recentBackend.read()===true
        if(recentReady)recentEntries=recentBackend.entries
        return recentReady
    }
    function runRecent(index){
        if(!allowed()||!recentRequested||!recentReady||!recentBackend||
           !Number.isInteger(index)||index<0||index>=recentEntries.length)return false
        if(recentBackend.run(index,recentEntries[index])!==true){note=i18n("Действие недоступно");return false}
        invoked();return true
    }
    Component.onCompleted:prepare()
    Rectangle{anchors.fill:parent;radius:15;color:colors.surface;border.color:colors.border;border.width:1}
    ColumnLayout{
        anchors.fill:parent;anchors.margins:10;spacing:5
        RowLayout{
            Layout.fillWidth:true
            GlassButton{text:i18n("Назад");onClicked:pane.back()}
            AdaptiveText{Layout.fillWidth:true;Layout.minimumWidth:0;text:pane.caption;color:colors.fg;font.family:colors.fontFamily;font.bold:true;elide:Text.ElideRight}
        }
        GlassButton{Layout.fillWidth:true;text:i18n("Новое окно");leadingLabel:true;enabled:pane.current;onClicked:pane.newWindow()}
        GlassButton{Layout.fillWidth:true;text:i18n("Показать ярлык приложения");leadingLabel:true;enabled:pane.current;onClicked:pane.reveal()}
        SmoothScrollView{
            Layout.fillWidth:true;Layout.fillHeight:true
            ColumnLayout{
                width:parent.width;spacing:4
                Text{Layout.fillWidth:true;text:i18n("Действия приложения");font.family:colors.fontFamily;color:colors.muted;font.bold:true}
                Repeater{
                    model:pane.staticEntries
                    GlassButton{
                        required property int index
                        required property var modelData
                        Layout.fillWidth:true;Layout.minimumWidth:0
                        enabled:pane.current&&modelData.enabled
                        text:Logic.cleanLabel(modelData.text);leadingLabel:true;compactLabel:true
                        onClicked:pane.runStatic(index)
                    }
                }
                AdaptiveText{visible:pane.staticEntries.length===0;Layout.fillWidth:true;text:i18n("Нет доступных действий KDE");color:colors.muted;wrapMode:Text.WordWrap}
                GlassButton{objectName:"revealRecents";visible:!pane.recentRequested;Layout.fillWidth:true;enabled:pane.current;text:i18n("Показать недавние файлы");leadingLabel:true;onClicked:pane.loadRecent()}
                AdaptiveText{visible:pane.recentRequested;Layout.fillWidth:true;text:i18n("Недавние файлы этого приложения");color:colors.muted;font.bold:true;wrapMode:Text.WordWrap}
                Repeater{
                    model:pane.recentEntries
                    GlassButton{
                        required property int index
                        required property var modelData
                        Layout.fillWidth:true;Layout.minimumWidth:0;enabled:pane.current
                        text:modelData.title;leadingLabel:true;compactLabel:true
                        onClicked:pane.runRecent(index)
                    }
                }
                AdaptiveText{visible:pane.recentRequested&&pane.recentEntries.length===0;Layout.fillWidth:true;text:pane.recentReady?i18n("Нет недавних файлов KDE"):i18n("Недавние файлы недоступны");color:colors.muted;wrapMode:Text.WordWrap}
                AdaptiveText{visible:!!pane.note;Layout.fillWidth:true;text:pane.note;color:colors.warningText;wrapMode:Text.WordWrap}
            }
        }
    }
}
