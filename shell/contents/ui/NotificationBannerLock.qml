// SPDX-License-Identifier: GPL-3.0-only
// Only a single read-only session lock bit; no lock/unlock actions or session metadata.
import QtQuick
import org.kde.plasma.workspace.dbus as DBus
Item {
    id:probe;width:0;height:0
    property string stateValue:"unknown"
    property var pending:null
    property double lastVerified:0
    DBus.DBusServiceWatcher{id:watcher;busType:DBus.BusType.Session;watchedService:"org.freedesktop.ScreenSaver";onRegisteredChanged:{probe.stateValue="unknown";probe.lastVerified=0;probe.pending=null;if(registered)probe.sample()}}
    function finish(reply){
        if(pending!==reply)return
        pending=null
        const v=reply.value
        const bit=typeof v==="boolean"?v:(v&&typeof v.value==="boolean"?v.value:undefined)
        if(watcher.registered&&reply.isValid&&!reply.isError&&typeof bit==="boolean"){
            stateValue=bit?"locked":"unlocked";lastVerified=Date.now()
        }else{stateValue="unknown";lastVerified=0}
    }
    function sample(){
        if(Date.now()-lastVerified>1000)stateValue="unknown"
        if(!watcher.registered||pending)return
        try{
            const r=DBus.SessionBus.asyncCall({service:"org.freedesktop.ScreenSaver",path:"/ScreenSaver",iface:"org.freedesktop.ScreenSaver",member:"GetActive",arguments:[]})
            if(!r){stateValue="unknown";return}
            pending=r
            if(r.isFinished)finish(r)
            else r.finished.connect(()=>finish(r))
        }catch(e){stateValue="unknown";pending=null;lastVerified=0}
    }
    Timer{interval:400;repeat:true;running:probe.visible;triggeredOnStart:true;onTriggered:probe.sample()}
}
