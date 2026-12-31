// SPDX-License-Identifier: GPL-3.0-only
// Existing native history only; never owns the notification service or edits KDE settings.
import QtQuick
import org.kde.plasma.core as PlasmaCore
import org.kde.notificationmanager as Notifications
import "NotificationBannerLogic.js" as Logic
import "NotificationRules.js" as Rules
import "OtpIdentity.js" as Identity
import "NativeNotificationActions.js" as Native
Item {
    id:controller;width:0;height:0
    property string appRules:"{}"
    property string bannerRules:"{}"
    property bool quiet:false
    property bool compositorEvidence:false
    property bool animated:true
    property int durationSeconds:15
    property string placement:"top-right"
    property rect screenGeometry:Qt.rect(0,0,0,0)
    property rect availableArea:Qt.rect(0,0,0,0)
    signal openHistory()
    readonly property var prefs:Logic.clean(bannerRules)
    readonly property var rules:Rules.clean(appRules)
    readonly property bool nativeDnd:Notifications.Server.inhibited||nativeSettings.notificationsInhibitedByApplication||
        (nativeSettings.inhibitNotificationsWhenScreensMirrored&&nativeSettings.screensMirrored)||
        (Number.isFinite(nativeSettings.notificationsInhibitedUntil?.getTime())&&nativeSettings.notificationsInhibitedUntil.getTime()>Date.now())
    readonly property string bridgeReadiness:!compositorEvidence?"disabled":!Object.keys(prefs).length?"inactive":focusBridge.status===Loader.Error?"unavailable":focusBridge.item?.readiness??"waiting"
    readonly property string fullscreenEvidence:Logic.fullscreenEvidence(compositorEvidence,fullscreenProbe.item?.stateValue??"unknown",focusBridge.item?.evidence??"unknown")
    readonly property bool permitted:Logic.allowed(lockProbe.item?.stateValue??"unknown",fullscreenEvidence,nativeDnd,Notifications.Server.valid,quiet)
    readonly property string guardState:permitted?"ready":nativeDnd||quiet?"quiet":"unavailable"
    property var known:[]
    property bool hasBaseline:false
    property var current:null
    property double shownAt:0
    property double timeNow:0
    readonly property int duration:Math.max(4,Math.min(60,Number(durationSeconds)||15))*1000
    readonly property bool showing:!!current&&permitted&&timeNow<shownAt+duration&&availableArea.width>=200&&availableArea.height>=180
    function clear(){current=null;shownAt=0}
    function reset(){clear();known=[];hasBaseline=false}
    onPermittedChanged:reset()
    onBannerRulesChanged:reset()
    onAppRulesChanged:reset()
    onDurationSecondsChanged:clear()
    onAvailableAreaChanged:clear()
    // Native privacy settings are read-only; live means follow KDE updates.
    Notifications.Settings{id:nativeSettings;live:true}
    Connections{target:nativeSettings;function onSettingsChanged(){controller.reset()}}
    Loader{id:lockProbe;active:true;source:"NotificationBannerLock.qml"}
    Loader{id:fullscreenProbe;active:true;source:"NotificationBannerFullscreen.qml";onLoaded:item.ownScreen=Qt.binding(()=>controller.screenGeometry)}
    Loader{id:focusBridge;active:controller.compositorEvidence&&Object.keys(controller.prefs).length>0;source:"FocusBridge.qml";onLoaded:item.receiverEnabled=true}
    Notifications.Notifications{
        id:history;showExpired:false;showDismissed:false;showJobs:false;showAddedDuringInhibition:false
        sortMode:Notifications.Notifications.SortByDate;sortOrder:Qt.DescendingOrder
        groupMode:Notifications.Notifications.GroupDisabled;limit:30
    }
    readonly property var r:({id:Notifications.Notifications.IdRole,type:Notifications.Notifications.TypeRole,
        created:Notifications.Notifications.CreatedRole,updated:Notifications.Notifications.UpdatedRole,
        group:Notifications.Notifications.IsGroupRole,expired:Notifications.Notifications.ExpiredRole,
        hasDefault:Notifications.Notifications.HasDefaultActionRole,notification:Notifications.Notifications.NotificationType,
        ungrouped:Notifications.Notifications.GroupDisabled,none:Notifications.Notifications.None})
    function role(i,k){try{return history.data(history.index(i,0),k)}catch(e){return undefined}}
    function record(i){
        if(role(i,r.group)===true)return null
        return Identity.record(role(i,r.id),role(i,r.type),role(i,r.created),role(i,r.updated),r.notification)
    }
    function keyFor(i){return Rules.identity(role(i,Notifications.Notifications.DesktopEntryRole),role(i,Notifications.Notifications.NotifyRcNameRole))}
    function nativeAllowed(key,i){
        if(!Rules.safeKey(key)||!Number.isInteger(i)||i<0)return false
        const parts=key.split(":"),id=parts[1],desktop=parts[0]==="desktop"
        const popup=desktop?nativeSettings.popupBlacklistedApplications:nativeSettings.popupBlacklistedServices
        const app=role(i,Notifications.Notifications.DesktopEntryRole),service=role(i,Notifications.Notifications.NotifyRcNameRole)
        const hiddenApps=nativeSettings.historyBlacklistedApplications,hiddenServices=nativeSettings.historyBlacklistedServices
        if(!popup||!hiddenApps||!hiddenServices||typeof app!=="string"||typeof service!=="string")return false
        // Native history can be hidden under EITHER identity, never just the selected one.
        const historyAllowed=!Array.from(hiddenApps).includes(app)&&!Array.from(hiddenServices).includes(service)
        return Logic.nativeEligibility(key,Array.from(popup).includes(id),historyAllowed,Rules.mode(rules,key))
    }
    function rowFor(expected){
        if(!expected)return -1
        let hit=-1
        for(let i=0;i<Math.min(30,history.count);i++)if(Identity.equal(record(i),expected)){
            if(hit!==-1)return -1
            hit=i
        }
        return hit
    }
    function eligible(i,rec){
        if(!permitted||!rec||!Logic.fresh(rec.created,Date.now())||role(i,Notifications.Notifications.ReadRole)!==false||
           role(i,r.expired)!==false||role(i,Notifications.Notifications.DismissedRole)===true||
           role(i,Notifications.Notifications.WasAddedDuringInhibitionRole)!==false)return null
        const key=keyFor(i),mode=Logic.mode(prefs,key),urgency=role(i,Notifications.Notifications.UrgencyRole)
        if(mode==="off"||!nativeAllowed(key,i)||(urgency!==Notifications.Notifications.NormalUrgency&&urgency!==Notifications.Notifications.CriticalUrgency&&!(urgency===Notifications.Notifications.LowUrgency&&nativeSettings.lowPriorityPopups)))return null
        if(!Identity.equal(record(i),rec)||keyFor(i)!==key)return null
        const name=Logic.plain(role(i,Notifications.Notifications.ApplicationNameRole),64)
        if(!name)return null
        const icon=Logic.safeIcon(role(i,Notifications.Notifications.ApplicationIconNameRole))
        // Only a freshly identified notification of an app explicitly opted into preview.
        let preview={}
        if(mode==="preview"&&permitted&&Identity.equal(record(i),rec)&&keyFor(i)===key)
            preview=Logic.preview(role(i,Notifications.Notifications.SummaryRole),role(i,Notifications.Notifications.BodyRole))
        if(!permitted||!Identity.equal(record(i),rec)||keyFor(i)!==key||!nativeAllowed(key,i))return null
        return {record:rec,key:key,name:name,icon:icon,title:preview.title||"",body:preview.body||"",
            critical:urgency===Notifications.Notifications.CriticalUrgency,target:Native.snapshot(history,i,r)}
    }
    function sample(){
        timeNow=Date.now()
        if(current&&(!showing||!nativeAllowed(current.key,rowFor(current.record))||rowFor(current.record)<0))clear()
        if(!permitted){reset();return}
        let rows=[],seen=[]
        for(let i=0;i<Math.min(30,history.count);i++){
            const rec=record(i)
            if(!rec)continue
            // Same native id+creation is one event, even when its text is subsequently replaced.
            const stable=rec.key.split(":").slice(0,2).join(":")
            if(seen.includes(stable))continue
            seen.push(stable);if(hasBaseline&&!known.includes(stable))rows.push({index:i,record:rec})
        }
        known=seen.concat(known.filter(k=>!seen.includes(k))).slice(0,128)
        if(!hasBaseline){hasBaseline=true;return}
        // One banner at a time; don't queue old private previews.
        if(current)return
        for(const row of rows){
            const candidate=eligible(row.index,row.record)
            if(candidate){shownAt=timeNow;current=candidate;break}
        }
    }
    function invoke(w){
        // Only a deliberate card activation while the privacy guard is still valid.
        if(!showing||!current||!permitted)return false
        const c=current,i=rowFor(c.record)
        // The native default target must refer to the displayed exact record.
        // On absent/stale/mismatched identity, open history rather than guess a window.
        const ok=i>=0&&keyFor(i)===c.key&&nativeAllowed(c.key,i)&&Identity.equal(c.record,c.target)&&Native.request(history,r,c.target,w)
        clear()
        if(!ok)openHistory()
        return ok
    }
    Timer{interval:400;repeat:true;running:controller.visible;triggeredOnStart:true;onTriggered:controller.sample()}
    PlasmaCore.Dialog{
        id:popup
        type:PlasmaCore.Dialog.Notification;location:PlasmaCore.Types.Floating
        backgroundHints:PlasmaCore.Dialog.NoBackground
        // Native notification type, no explicit focus request on arrival. Keyboard focus can be assigned by accessibility/compositor.
        flags:Qt.FramelessWindowHint|Qt.WindowDoesNotAcceptFocus
        hideOnWindowDeactivate:false
        visible:controller.showing
        // Explicit screen-local corner, matching KDE's native available-area positioning.
        readonly property var point:Logic.point(controller.availableArea,width,height,controller.placement,14)
        x:point.x;y:point.y
        mainItem:NotificationBannerCard{
            width:Math.max(1,Math.min(implicitWidth,controller.availableArea.width-28))
            height:implicitHeight
            appName:controller.current?.name??"";iconName:controller.current?.icon??"dialog-information"
            title:controller.current?.title??"";body:controller.current?.body??""
            critical:controller.current?.critical??false;hasDefault:!!controller.current?.target
            animated:controller.animated;countingDown:controller.showing;countdownMs:controller.duration;remaining:controller.current?Math.max(0,Math.min(1,(controller.shownAt+controller.duration-controller.timeNow)/controller.duration)):0
            onExpired:controller.clear()
            onDismiss:controller.clear()
            onActivate:w=>controller.invoke(w)
        }
    }
}
