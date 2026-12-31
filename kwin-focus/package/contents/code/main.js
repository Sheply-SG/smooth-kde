// SPDX-License-Identifier: GPL-3.0-only
// Research only. The caller exports one enum, never a window object, title,
// ID, name, geometry, desktop identity, or window count.
function compositorFocusEvidence(ws) {
    try {
        if(!ws||typeof ws.windowList!=="function")return "unknown"
        const active=ws.activeWindow
        if(active===undefined)return "unknown"
        const windows=ws.windowList()
        if(!windows||!Number.isInteger(windows.length)||windows.length<0||windows.length>512)return "unknown"
        let found=active===null,uncertain=false
        for(let i=0;i<windows.length;i++){
            const w=windows[i]
            if(!w||typeof w.fullScreen!=="boolean"||typeof w.minimized!=="boolean"){uncertain=true;continue}
            // Global conservative veto: all managed windows, including windows
            // hidden on another desktop/activity, unless actually minimized.
            if(w.fullScreen===true&&w.minimized===false)return "fullscreen"
            if(w===active)found=true
        }
        if(uncertain||!found||ws.activeWindow!==active)return "unknown"
        if(active===null)return "null-clear"
        if(active.active!==true||active.minimized!==false||active.fullScreen!==false||
           typeof active.desktopWindow!=="boolean"||typeof active.normalWindow!=="boolean")return "unknown"
        if(active.desktopWindow===true&&active.normalWindow===false)return "desktop"
        if(active.normalWindow===true&&active.desktopWindow===false)return "normal"
        return "unknown"
    } catch(e) {return "unknown"}
}

// A manually enabled KPackage, no dynamic script load/run/unload requests.
// Discover only the existing plasmashell service; no arbitrary endpoints.
(function(){
    const path="/SmoothFocusEvidence", iface="online.zombold.SmoothFocusEvidence";
    const shell="org.kde.plasmashell";
    let timer=new QTimer(), generation=0, endpoint="", nonce="", missed=0, phase="idle", wait=0, tracked=[], last="", subscriptions=false;
    function forget(){tracked.forEach(w=>{try{w.fullScreenChanged.disconnect(changed)}catch(e){};try{w.minimizedChanged.disconnect(changed)}catch(e){}});tracked=[]}
    function idle(){
        generation++;phase="idle";wait=0;endpoint="";nonce="";missed=0;last="";subscriptions=false;
        try{workspace.windowActivated.disconnect(changed)}catch(e){};try{workspace.windowAdded.disconnect(changed)}catch(e){};try{workspace.windowRemoved.disconnect(changed)}catch(e){};
        forget();timer.interval=2000;
    }
    function syncWindows(){
        try{
            const windows=workspace.windowList();if(!windows||!Number.isInteger(windows.length)||windows.length<0||windows.length>512)return false;
            const next=[];for(let i=0;i<windows.length;i++){if(!windows[i])return false;next.push(windows[i])}
            if(next.length===tracked.length&&next.every(w=>tracked.indexOf(w)>=0))return true;
            forget();for(const w of next){tracked.push(w);w.fullScreenChanged.connect(changed);w.minimizedChanged.connect(changed)}return true;
        }catch(e){forget();return false}
    }
    function publish(force){
        if(phase!=="active")return;
        const valid=syncWindows()&&subscriptions;let state=compositorFocusEvidence(workspace);
        if(!valid&&state!=="fullscreen")state="unknown";
        if(!force&&state===last)return;last=state;
        const token=generation;
        try{callDBus(endpoint,path,iface,"Report",nonce,state,ack=>{if(token!==generation||phase!=="active")return;if(ack===true)missed=0;else idle()})}catch(e){}
    }
    function changed(){publish(false)}
    function discover(){
        phase="discover";wait=0;const token=++generation;
        try{callDBus("org.freedesktop.DBus","/org/freedesktop/DBus","org.freedesktop.DBus","GetNameOwner",shell,owner=>{
            if(token!==generation||phase!=="discover")return;
            if(typeof owner!=="string"||!/^:\d+\.\d+$/.test(owner)){idle();return}
            endpoint=owner;
            try{callDBus(endpoint,path,iface,"Hello",n=>{
                if(token!==generation||phase!=="discover")return;
                if(typeof n!=="string"||!/^[a-f0-9]{32}$/.test(n)){idle();return}
                nonce=n;phase="active";missed=0;timer.interval=400;
                try{workspace.windowActivated.connect(changed);workspace.windowAdded.connect(changed);workspace.windowRemoved.connect(changed);subscriptions=true;publish(true)}catch(e){idle()}
            })}catch(e){idle()}
        })}catch(e){idle()}
    }
    timer.interval=2000;timer.timeout.connect(()=>{
        if(phase==="idle"){discover();return}
        if(phase==="discover"){if(++wait>=2)idle();return}
        if(++missed>=6){idle();return}publish(true);
    });timer.start();discover();
})();
