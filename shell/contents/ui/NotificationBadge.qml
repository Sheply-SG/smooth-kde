// SPDX-License-Identifier: GPL-3.0-only
// Existing KDE notification model, read-only. Count is default; optional
// new-item application name/theme icon/critical metadata, never title/body,
// actions, URLs, sender text or codes. No history changes.
import QtQuick
import org.kde.notificationmanager as Notifications
import "NotificationRules.js" as Rules

Item {
    id:badge;width:0;height:0
    signal increase(int count,string applicationName,string iconName,bool critical,string appKey)
    property bool includeMetadata:false
    property string appRules:"{}"
    property bool quiet:false
    readonly property var rules:Rules.clean(appRules)
    readonly property bool filtering:Object.keys(rules).length>0
    signal suppress()
    property bool hasBaseline:false
    property int previous:0
    property var known:[]
    Notifications.Notifications{
        id:history
        showExpired:true;showDismissed:true;showJobs:false
        sortMode:Notifications.Notifications.SortByDate
        sortOrder:Qt.DescendingOrder
        groupMode:Notifications.Notifications.GroupDisabled
        limit:30
    }
    function safeName(s){return String(s||"").replace(/[\x00-\x1f\x7f]/g,"").replace(/[<>&]/g,c=>({"<":"＜",">":"＞","&":"＆"})[c]).trim().slice(0,48)}
    function safeIcon(s){s=String(s||"");return /^[a-zA-Z0-9][a-zA-Z0-9_.-]{0,80}$/.test(s)?s:"dialog-information"}
    function role(i,k){try{return history.data(history.index(i,0),k)}catch(e){return undefined}}
    function readKeys(){
        let a=[]
        const count=Math.max(0,Math.min(30,Number(history.count)||0))
        for(let i=0;i<count;i++){
            const id=role(i,Notifications.Notifications.IdRole)
            if(id===null||id===undefined||!/^[0-9]{1,20}$/.test(String(id)))continue
            const read=role(i,Notifications.Notifications.ReadRole)
            const type=role(i,Notifications.Notifications.TypeRole)
            if(type!==Notifications.Notifications.NotificationType)continue
            a.push({key:String(id),unread:read===false,index:i})
        }
        return a
    }
    function readIdentity(row){
        if(!row||String(role(row.index,Notifications.Notifications.IdRole))!==row.key)return ""
        return Rules.identity(role(row.index,Notifications.Notifications.DesktopEntryRole),role(row.index,Notifications.Notifications.NotifyRcNameRole))
    }
    function readMetadata(row){
        if(!includeMetadata||!row)return {}
        // Recheck identity in case the model was reset after enumeration.
        if(String(role(row.index,Notifications.Notifications.IdRole))!==row.key)return {}
        return {name:safeName(role(row.index,Notifications.Notifications.ApplicationNameRole)),
                icon:safeIcon(role(row.index,Notifications.Notifications.ApplicationIconNameRole)),
                critical:role(row.index,Notifications.Notifications.UrgencyRole)===Notifications.Notifications.CriticalUrgency}
    }
    function consume(n,rows,lookup,identityLookup){
        if(!Number.isFinite(n)||n<0)return
        n=Math.round(Math.min(n,100000))
        rows=Array.isArray(rows)?rows:[]
        if(hasBaseline&&!quiet&&(filtering||n>previous)){
            if(filtering) {
                // Rules are explicit opt-in. Read only stable app IDs for fresh
                // unread notifications; no contents, name/icon/urgency if quiet/muted.
                const fresh=rows.filter(r=>r.unread===true&&!known.includes(r.key))
                const eligible=fresh.map(r=>({row:r,mode:(()=>{const key=identityLookup?identityLookup(r):"";return key?Rules.mode(rules,key):"quiet"})()})).filter(r=>r.mode!=="mute")
                if(eligible.length){
                    const normal=eligible.find(r=>r.mode==="normal")
                    let m={},key=""
                    if(normal&&includeMetadata){m=lookup(normal.row)||{};const candidate=identityLookup?identityLookup(normal.row):"";if(Rules.safeKey(candidate))key=candidate}
                    // The count refers only to these fresh, non-muted items, not the global KDE total.
                    increase(eligible.length,safeName(m.name),safeIcon(m.icon),m.critical===true,safeName(m.name)?key:"")
                }
            }else{
                let m={},key=""
                if(includeMetadata){
                    const fresh=rows.find(r=>r.unread===true&&!known.includes(r.key))
                    if(fresh){m=lookup(fresh)||{};const candidate=identityLookup?identityLookup(fresh):"";if(Rules.safeKey(candidate))key=candidate}
                }
                increase(n,safeName(m.name),safeIcon(m.icon),m.critical===true,safeName(m.name)?key:"")
            }
        }
        previous=n;hasBaseline=true
        known=(includeMetadata||filtering)?rows.map(r=>r.key).slice(0,30):[]
    }
    function refresh(){
        const n=history.unreadNotificationsCount
        consume(n,(includeMetadata||filtering)&&!quiet?readKeys():[],row=>readMetadata(row),row=>readIdentity(row))
    }
    function resetBaseline(){hasBaseline=false;known=[];suppress()}
    onIncludeMetadataChanged:resetBaseline()
    onAppRulesChanged:resetBaseline()
    onQuietChanged:resetBaseline()
    Timer{interval:1000;repeat:true;running:badge.visible;triggeredOnStart:true;onTriggered:badge.refresh()}
}
