// SPDX-License-Identifier: GPL-3.0-only
// Native KDE notification history. Loaded by explicit click. Only application
// metadata displayed initially. Summary/body/OTP are accessed solely by a
// per-row Reveal or Copy action, never on creation, hover or polling.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.notificationmanager as Notifications
import "Codes.js" as Codes
import "NotificationRules.js" as Rules

ColumnLayout {
    id:pane
    ThemePalette{id:colors}
    property bool codesEnabled:false
    property string appRules:"{}"
    property bool quiet:false
    property bool isRu:Qt.locale().name.startsWith("ru")
    function trLabel(ru,en){return isRu?ru:en}
    readonly property var rules:Rules.clean(appRules)
    signal rulesEdited(string value)
    signal quietEdited(bool value)
    signal nativeSettings()
    property bool showRules:false
    property string testResult:""
    signal copied()
    function plain(s){return String(s||"").replace(/<[^>]*>/g," ").replace(/&nbsp;/gi," ").replace(/[\x00-\x08\x0b\x0c\x0e-\x1f\x7f]/g,"").slice(0,2000)}
    function safeIcon(s){s=String(s||"");return /^[a-zA-Z0-9][a-zA-Z0-9_.-]{0,80}$/.test(s)?s:"dialog-information"}
    function code(s){return Codes.find(plain(s))}
    function readBody(model){
        // This function has only explicit user-action callers.
        const summary=plain(model.summary),body=plain(model.body)
        return {summary:summary,body:body,otp:codesEnabled?code(summary+" "+body):""}
    }
    function copyCode(model){
        if(!codesEnabled)return false
        let info=readBody(model);const c=info.otp
        if(!c){testResult=qsTr("Код не найден");return false}
        // No external command, file, log, automatic clipboard or persistence.
        clip.text=c;clip.selectAll();clip.copy();clip.text="";info=null
        testResult="";copied();return true
    }
    TextEdit{id:clip;visible:false}
    Notifications.Notifications{
        id:history
        showExpired:true;showDismissed:true;showJobs:true;sortMode:Notifications.Notifications.SortByDate
        groupMode:Notifications.Notifications.GroupDisabled
        limit:30
    }
    RowLayout{Layout.minimumWidth:0;
        Layout.fillWidth:true
        Text{Layout.minimumWidth:0;wrapMode:Text.WrapAtWordBoundaryOrAnywhere;font.family:colors.fontFamily;text:i18n("Уведомления · %1",history.unreadNotificationsCount);color:colors.fg;font.bold:true;Layout.fillWidth:true}
        Text{font.family:colors.fontFamily;text:qsTr("Текст скрыт");font.pixelSize:colors.px(11);color:colors.muted}
        GlassButton{text:i18n("Правила");checkable:true;checked:pane.showRules;onClicked:pane.showRules=!pane.showRules}
    }
    Loader {
        Layout.fillWidth:true;active:pane.showRules;sourceComponent:Component{
            NotificationRulesPane{
                appRules:pane.appRules;quiet:pane.quiet
                onRulesEdited:v=>pane.rulesEdited(v)
                onQuietEdited:v=>pane.quietEdited(v)
                onNativeSettings:pane.nativeSettings()
            }
        }
    }
    Text{Layout.minimumWidth:0;font.family:colors.fontFamily;visible:!!pane.testResult;text:pane.testResult;color:colors.muted;Layout.fillWidth:true;wrapMode:Text.WordWrap}
    Text{Layout.minimumWidth:0;font.family:colors.fontFamily;visible:history.count===0;text:qsTr("Нет уведомлений KDE");color:colors.muted;Layout.fillWidth:true;wrapMode:Text.WordWrap}
    Repeater{
        model:history
        Rectangle{
            id:row
            required property int index
            required property var model
            // Id/time are non-content metadata; replacement clears prior reveal.
            readonly property string identity:String(model.id??index)+":"+String(model.updated??"")
            readonly property string appKey:pane.showRules?Rules.identity(model.desktopEntry,model.notifyRcName):""
            property bool revealed:false
            property string shownSummary:""
            property string shownBody:""
            function clear(){revealed=false;shownSummary="";shownBody=""}
            onIdentityChanged:clear()
            function reveal(){
                if(revealed){clear();return}
                const value=pane.readBody(model)
                shownSummary=value.otp?qsTr("Код подтверждения скрыт"):value.summary
                shownBody=value.otp?"":value.body
                revealed=true
            }
            Component.onDestruction:clear()
            Connections{target:pane;function onCodesEnabledChanged(){row.clear()}}
            Layout.fillWidth:true
            implicitHeight:box.implicitHeight+12
            radius:12;color:colors.tile
            ColumnLayout{
                id:box;anchors.left:parent.left;anchors.right:parent.right;anchors.top:parent.top;anchors.margins:6;spacing:4
                RowLayout{Layout.minimumWidth:0;
                    Layout.fillWidth:true
                    Kirigami.Icon{source:pane.safeIcon(row.model.applicationIconName);Layout.preferredWidth:22;Layout.preferredHeight:22}
                    AdaptiveText{Layout.minimumWidth:0;font.family:colors.fontFamily;text:row.model.applicationName||qsTr("KDE");textFormat:Text.PlainText;color:colors.fg;Layout.fillWidth:true;elide:Text.ElideRight;font.bold:true}
                    GlassButton{text:row.revealed?qsTr("Скрыть"):qsTr("Текст");onClicked:row.reveal()}
                    GlassButton{text:"×";enabled:row.model.closable!==false;Accessible.name:qsTr("Закрыть уведомление");onClicked:history.close(history.index(row.index,0))}
                }
                RowLayout {
                    Layout.fillWidth:true;visible:pane.showRules&&!!row.appKey
                    Text{Layout.fillWidth:true;text:i18n("Капсула:");color:colors.muted;font.family:colors.fontFamily;font.pixelSize:colors.px(11)}
                    SmoothComboBox {
                        id:modePicker
                        Layout.fillWidth:true
                        model:[i18n("Обычно"),i18n("Только число"),i18n("Не показывать")]
                        currentIndex:["normal","quiet","mute"].indexOf(Rules.mode(pane.rules,row.appKey))
                        onActivated:index=>pane.rulesEdited(Rules.edit(pane.appRules,row.appKey,["normal","quiet","mute"][index]))
                    }
                }
                AdaptiveText{Layout.minimumWidth:0;font.family:colors.fontFamily;visible:row.revealed;Layout.fillWidth:true;wrapMode:Text.WordWrap;color:colors.fg;text:row.shownSummary;maximumLineCount:2;elide:Text.ElideRight;textFormat:Text.PlainText}
                AdaptiveText{Layout.minimumWidth:0;font.family:colors.fontFamily;visible:row.revealed&&!!row.shownBody;Layout.fillWidth:true;wrapMode:Text.WordWrap;color:colors.muted;text:row.shownBody;maximumLineCount:4;elide:Text.ElideRight;textFormat:Text.PlainText}
                ActionFlow{Layout.minimumWidth:0;
                    Layout.fillWidth:true
                    ActionButton{visible:pane.codesEnabled;text:qsTr("Копировать код");onClicked:pane.copyCode(row.model)}
                    ActionButton{text:qsTr("Открыть");visible:!!row.model.hasDefaultAction;onClicked:history.invokeDefaultAction(history.index(row.index,0),Notifications.Notifications.None)}
                }
            }
        }
    }
}
