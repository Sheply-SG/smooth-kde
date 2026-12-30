// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import "StartMenuLogic.js" as Start
ColumnLayout{
    id:pane
    property var apps:[]
    property var hiddenIds:[]
    property bool listMode:false
    property bool animated:true
    property int maxColumns:6
    property color accent:"#a88bff"
    property var isPinned:id=>false
    readonly property int columns:listMode?1:Math.max(1,Math.min(maxColumns,Math.floor((width+4)/(colors.unit(92)+4))))
    readonly property var groups:Start.groups(apps,hiddenIds)
    readonly property var rows:Start.rows(groups,columns)
    signal launchRequested(string token)
    signal pinRequested(string desktopId)
    signal folderRequested(string desktopId)
    signal revealRequested(string desktopId)
    signal hideRequested(string desktopId)
    signal managerRequested()
    ThemePalette{id:colors}
    function jump(letter){
        const index=rows.findIndex(r=>r.header&&r.letter===letter)
        if(index<0)return false
        list.positionViewAtIndex(index,ListView.Beginning);return true
    }
    RowLayout{
        Layout.fillWidth:true;Layout.minimumWidth:0
        Text{Layout.fillWidth:true;Layout.minimumWidth:0;text:i18n("Все приложения — по алфавиту");font.family:colors.fontFamily;color:colors.muted;wrapMode:Text.WordWrap}
        SmoothComboBox{
            id:letters;Layout.maximumWidth:Math.max(80,pane.width*.4)
            model:[i18n("А–Я / A–Z")].concat(pane.groups.map(g=>g.letter));currentIndex:0
            onActivated:{if(currentIndex>0){pane.jump(pane.groups[currentIndex-1].letter);currentIndex=0}}
        }
    }
    AdaptiveText{visible:pane.rows.length===0;Layout.fillWidth:true;text:i18n("Нет отображаемых приложений");color:colors.muted;wrapMode:Text.WordWrap}
    ListView{
        id:list;Layout.fillWidth:true;Layout.minimumWidth:0;Layout.minimumHeight:0
        Layout.preferredHeight:Math.max(60,Math.min(colors.unit(400),contentHeight||colors.unit(180)))
        visible:pane.rows.length>0
        clip:true;spacing:4;model:pane.rows;cacheBuffer:150
        QQC2.ScrollBar.vertical:QQC2.ScrollBar{id:alphabetScroll}
        delegate:Item{
            id:row
            required property var modelData
            width:list.width
            height:modelData.header?colors.unit(30):Math.max(colors.unit(pane.listMode?44:86),rowFlow.implicitHeight)
            ActionButton{visible:row.modelData.header;text:row.modelData.letter;onClicked:letters.popup.open()}
            Flow{
                id:rowFlow;visible:!row.modelData.header
                width:Math.max(1,parent.width-(alphabetScroll.visible?alphabetScroll.width:0));spacing:4
                Repeater{
                    model:row.modelData.apps
                    AppTile{
                        required property var modelData;app:modelData
                        pinned:pane.isPinned(modelData.id);listMode:pane.listMode;listWidth:rowFlow.width
                        accent:pane.accent;animated:pane.animated;canHideFromStart:true;canReveal:true;canManagePackages:true
                        onLaunch:if(!pane.hiddenIds.includes(modelData.id))pane.launchRequested(modelData.token)
                        onPin:pane.pinRequested(modelData.id);onFolder:pane.folderRequested(modelData.id)
                        onReveal:pane.revealRequested(modelData.id);onPackageManager:pane.managerRequested()
                        onHideFromStart:pane.hideRequested(modelData.id)
                    }
                }
            }
        }
    }
}
