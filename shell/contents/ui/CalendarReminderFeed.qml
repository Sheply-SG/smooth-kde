// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import org.kde.plasma.plasma5support as Plasma5Support
import "CalendarReminderLogic.js" as Reminder

// Dedicated two-day window independent of whichever month the user is browsing.
// No source read unless opt-in AND selected/enabled source. Never opens a meeting.
Item {
    id:feed
    visible:false
    property string binary:""
    property bool enabledFeed:false
    property string file:""
    property bool remote:false
    property date now:new Date()
    property var localRows:[]
    property var remoteRows:[]
    readonly property var rows:enabledFeed?localRows.concat(remoteRows):[]
    readonly property string day:Qt.formatDate(now,"yyyy-MM-dd")
    property int serial:0
    property string localRequest:""
    property string remoteRequest:""
    property bool localPending:false
    property bool remotePending:false
    property int localSerial:-1
    property int remoteSerial:-1
    readonly property string nonce:String(Date.now())+String(Math.floor(10000000+Math.random()*90000000))
    function hex(s) {return encodeURIComponent(s).replace(/%([0-9A-Fa-f]{2})|./g,function(m,h){return h?h.toLowerCase():("0"+m.charCodeAt(0).toString(16)).slice(-2)})}
    function endDay(){const d=new Date(now.getFullYear(),now.getMonth(),now.getDate()+2);return Qt.formatDate(d,"yyyy-MM-dd")}
    function reset(){
        serial++;localRows=[];remoteRows=[]
        localPending=enabledFeed&&!!file;remotePending=enabledFeed&&remote
        Qt.callLater(startLocal);Qt.callLater(startRemote)
    }
    onEnabledFeedChanged:reset()
    onFileChanged:reset()
    onRemoteChanged:reset()
    onDayChanged:reset()
    Component.onCompleted:reset()
    function startLocal(){
        if(!enabledFeed||!file||!localPending||localRequest||!binary)return
        localPending=false;localSerial=serial
        localRequest=binary+" --calendar-file "+hex(file)+" "+day+" "+endDay()+" "+nonce+String(++requestCount)
        localEngine.connectSource(localRequest)
    }
    function startRemote(){
        if(!enabledFeed||!remote||!remotePending||remoteRequest||!binary)return
        remotePending=false;remoteSerial=serial
        remoteRequest=binary+" --calendar-subscriptions "+day+" "+endDay()+" "+nonce+String(++requestCount)
        remoteEngine.connectSource(remoteRequest)
    }
    property int requestCount:0
    function decode(data,source){try{if(data["exit code"]===0){const v=JSON.parse(data.stdout);if(v.available===true)return Reminder.externalRows(v.events,source,s=>Qt.md5(s))}}catch(e){}return []}
    Timer{interval:60000;repeat:true;running:feed.enabledFeed&&!!feed.file;onTriggered:{feed.localPending=true;feed.startLocal()}}
    Timer{interval:1800000;repeat:true;running:feed.enabledFeed&&feed.remote;onTriggered:{feed.remotePending=true;feed.startRemote()}}
    Plasma5Support.DataSource{
        id:localEngine;engine:"executable";connectedSources:[]
        onNewData:function(source,data){
            localEngine.disconnectSource(source);if(source!==feed.localRequest)return
            feed.localRequest=""
            if(feed.enabledFeed&&feed.file&&feed.localSerial===feed.serial)feed.localRows=feed.decode(data,"file:"+Qt.md5(feed.file))
            if(feed.localPending)Qt.callLater(feed.startLocal)
        }
    }
    Plasma5Support.DataSource{
        id:remoteEngine;engine:"executable";connectedSources:[]
        onNewData:function(source,data){
            remoteEngine.disconnectSource(source);if(source!==feed.remoteRequest)return
            feed.remoteRequest=""
            if(feed.enabledFeed&&feed.remote&&feed.remoteSerial===feed.serial)feed.remoteRows=feed.decode(data,"subscription")
            if(feed.remotePending)Qt.callLater(feed.startRemote)
        }
    }
}
