// SPDX-License-Identifier: GPL-3.0-only
// Native KDE notification history. Loaded by explicit click. Only application
// metadata displayed initially. Summary/body/OTP are accessed solely by a
// per-row Reveal or Copy action, never on creation, hover or polling.
import QtQuick
import QtQuick.Window
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.notificationmanager as Notifications
import "Codes.js" as Codes
import "NotificationRules.js" as Rules
import "OtpIdentity.js" as Otp
import "NativeNotificationActions.js" as Native
import "NotificationBannerLogic.js" as Banner

ColumnLayout {
    id:pane
    ThemePalette{id:colors}
    property bool codesEnabled:false
    property string appRules:"{}"
    property bool bannerEnabled:false
    property string bannerRules:"{}"
    readonly property var bannerPrefs:Banner.clean(bannerRules)
    signal bannerRulesEdited(string value)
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
    property double otpNow:Date.now()
    readonly property bool copyAvailable:secretClipboard.status===Loader.Ready&&secretClipboard.item?.available===true
    // Only while the user has opened this pane and opted in. This timer does
    // not access notification contents; it merely expires the 45-second action.
    Timer{interval:1000;repeat:true;running:pane.visible&&pane.codesEnabled;triggeredOnStart:true;onTriggered:pane.otpNow=Date.now()}
    Loader{id:secretClipboard;active:pane.codesEnabled;source:"SecretClipboardBridge.qml"}
    function nativeRecord(index){
        try{
            if(!Number.isInteger(index)||index<0||index>=history.count)return null
            const i=history.index(index,0),read=k=>history.data(i,k)
            return Otp.record(read(Notifications.Notifications.IdRole),read(Notifications.Notifications.TypeRole),read(Notifications.Notifications.CreatedRole),read(Notifications.Notifications.UpdatedRole),Notifications.Notifications.NotificationType)
        }catch(e){return null}
    }
    function plain(s){return String(s||"").replace(/<[^>]*>/g," ").replace(/&nbsp;/gi," ").replace(/[\x00-\x08\x0b\x0c\x0e-\x1f\x7f]/g,"").slice(0,2000)}
    function safeIcon(s){s=String(s||"");return /^[a-zA-Z0-9][a-zA-Z0-9_.-]{0,80}$/.test(s)?s:"dialog-information"}
    function code(s){return Codes.find(plain(s))}
    function readBody(model){
        // This function has only explicit user-action callers.
        const summary=plain(model.summary),body=plain(model.body)
        return {summary:summary,body:body,otp:codesEnabled?code(summary+" "+body):""}
    }
    function copyCode(row){
        // No body read until explicit click on a current, fresh native row and
        // the protected local clipboard bridge is ready. Index alone is never identity.
        if(!codesEnabled||!copyAvailable||!row)return false
        const expected=row.otpRecord,before=nativeRecord(row.index)
        if(!Otp.equal(expected,before)||!Otp.fresh(before,Date.now())){testResult=i18n("Уведомление изменилось или код устарел");return false}
        let c=""
        try{
            const i=history.index(row.index,0)
            const summary=plain(history.data(i,Notifications.Notifications.SummaryRole)),body=plain(history.data(i,Notifications.Notifications.BodyRole))
            c=code(summary+" "+body)
        }catch(e){c=""}
        const after=nativeRecord(row.index)
        if(!Otp.equal(before,after)||!Otp.fresh(after,Date.now())){c="";testResult=i18n("Уведомление изменилось или код устарел");return false}
        if(!c){testResult=qsTr("Код не найден");return false}
        let copiedOk=false
        try{copiedOk=secretClipboard.item.copyCode(c)===true}catch(e){}
        c=""
        if(!copiedOk){testResult=i18n("Защищённое копирование не подтверждено");return false}
        testResult="";copied();return true
    }
    readonly property var nativeRoles:({
            id:Notifications.Notifications.IdRole,type:Notifications.Notifications.TypeRole,
            created:Notifications.Notifications.CreatedRole,updated:Notifications.Notifications.UpdatedRole,
            group:Notifications.Notifications.IsGroupRole,expired:Notifications.Notifications.ExpiredRole,
            hasDefault:Notifications.Notifications.HasDefaultActionRole,notification:Notifications.Notifications.NotificationType,
            ungrouped:Notifications.Notifications.GroupDisabled,none:Notifications.Notifications.None
        })
    function openNative(expected){
        if(!Native.request(history,nativeRoles,expected,pane.Window.window)){
            testResult=i18n("Уведомление изменилось или действие недоступно")
            return false
        }
        return true
    }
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
    Text{Layout.minimumWidth:0;visible:pane.codesEnabled;Layout.fillWidth:true;font.family:colors.fontFamily;font.pixelSize:colors.px(11);color:colors.muted;wrapMode:Text.WordWrap;text:i18n("Код можно скопировать только 45 секунд после получения выбранного уведомления. Klipper получает метку секрета для исключения из истории; службы синхронизации буфера могут передать код другим устройствам.")}
    Text{Layout.minimumWidth:0;visible:pane.codesEnabled&&!pane.copyAvailable;Layout.fillWidth:true;font.family:colors.fontFamily;font.pixelSize:colors.px(11);color:colors.muted;wrapMode:Text.WordWrap;text:i18n("Защищённое копирование недоступно; обычное копирование кода отключено.")}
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
            readonly property var otpRecord:pane.codesEnabled?Otp.record(model.id,model.type,model.created,model.updated,Notifications.Notifications.NotificationType):null
            readonly property var nativeActionRecord:model.hasDefaultAction===true&&model.expired===false&&model.isGroup!==true?Otp.record(model.id,model.type,model.created,model.updated,Notifications.Notifications.NotificationType):null
            readonly property bool otpFresh:Otp.fresh(otpRecord,pane.otpNow)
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
                        syncIndex:["normal","quiet","mute"].indexOf(Rules.mode(pane.rules,row.appKey))
                        onActivated:index=>pane.rulesEdited(Rules.edit(pane.appRules,row.appKey,["normal","quiet","mute"][index]))
                    }
                }
                RowLayout{
                    Layout.fillWidth:true;visible:pane.showRules&&pane.bannerEnabled&&!!row.appKey
                    Text{Layout.fillWidth:true;Layout.minimumWidth:0;text:i18n("Баннер Smooth:");color:colors.muted;font.family:colors.fontFamily;font.pixelSize:colors.px(11);wrapMode:Text.WordWrap}
                    SmoothComboBox{
                        Layout.fillWidth:true
                        model:[i18n("Выключен"),i18n("Только приложение"),i18n("Текст уведомления (личные данные)")]
                        syncIndex:["off","metadata","preview"].indexOf(Banner.mode(pane.bannerPrefs,row.appKey))
                        onActivated:index=>pane.bannerRulesEdited(Banner.edit(pane.bannerRules,row.appKey,["off","metadata","preview"][index]))
                    }
                }
                AdaptiveText{Layout.minimumWidth:0;font.family:colors.fontFamily;visible:row.revealed;Layout.fillWidth:true;wrapMode:Text.WordWrap;color:colors.fg;text:row.shownSummary;maximumLineCount:2;elide:Text.ElideRight;textFormat:Text.PlainText}
                AdaptiveText{Layout.minimumWidth:0;font.family:colors.fontFamily;visible:row.revealed&&!!row.shownBody;Layout.fillWidth:true;wrapMode:Text.WordWrap;color:colors.muted;text:row.shownBody;maximumLineCount:4;elide:Text.ElideRight;textFormat:Text.PlainText}
                ActionFlow{Layout.minimumWidth:0;
                    Layout.fillWidth:true
                    ActionButton{visible:pane.codesEnabled&&!!row.otpRecord;enabled:pane.copyAvailable&&row.otpFresh;text:qsTr("Копировать код");onClicked:pane.copyCode(row)}
                    ActionButton{text:qsTr("Открыть");visible:!!row.model.hasDefaultAction;enabled:!!row.nativeActionRecord;onClicked:pane.openNative(row.nativeActionRecord)}
                }
            }
        }
    }
}
