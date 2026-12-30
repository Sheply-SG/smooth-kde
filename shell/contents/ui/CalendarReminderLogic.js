// SPDX-License-Identifier: GPL-3.0-only
.pragma library

// External timestamps already represent local wall time from the ICS adapter.
function externalRows(rows, source, digest) {
    return (Array.isArray(rows)?rows:[]).filter(e=>e&&e.all_day===false&&typeof e.title==="string"&&typeof e.start==="string"&&/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}$/.test(e.start)).map(e=>{
        const at=new Date(e.start).getTime()
        const sourceName=source+":"+String(e.source||"")
        return {at:at,title:e.title.slice(0,200),link:meeting(e.link),
            key:digest(JSON.stringify([sourceName,e.identity||e.title,e.start]))}
    }).filter(e=>Number.isFinite(e.at))
}
// Match only the known video-call host suffixes used by the Rust ICS parser;
// disallow credentials, ports, percent escapes in authority, controls and backslashes.
function meeting(raw) {
    if(typeof raw!=="string"||raw.length>2048||/[\s\x00-\x1f\x7f\\<>"']/.test(raw))return ""
    const m=/^https:\/\/([A-Za-z0-9.-]+)(?:[\/?#]|$)/.exec(raw)
    if(!m)return ""
    const host=m[1].toLowerCase()
    const known=["zoom.us","meet.google.com","teams.microsoft.com","teams.live.com","webex.com","whereby.com","meet.jit.si","gotomeeting.com","discord.gg","telemost.yandex.ru","meeting.tencent.com","vc.feishu.cn"]
    return known.some(h=>host===h||host.endsWith("."+h))?raw:""
}
function collect(now, minutes, local, external, previous, digest) {
    const lead=Math.max(5,Math.min(60,Number(minutes)||5))*60000
    const saved={}
    for(const k of Object.keys(previous||{})){
        const t=previous[k]
        if(/^[a-f0-9]{32}$/.test(k)&&Number.isFinite(t)&&t>=now-172800000&&t<=now+86400000)saved[k]=t
    }
    const due=[]
    function mark(key,at,title,already) {
        if(already||Object.prototype.hasOwnProperty.call(saved,key)||at<now-60000||at-now>lead)return false
        saved[key]=at
        due.push({key:key,title:title})
        return true
    }
    let changed=false
    const updated=local.map(e=>{
        const key=digest(JSON.stringify(["smooth",e.at,e.title]))
        const seen=e.notified===true||Object.prototype.hasOwnProperty.call(saved,key)
        if(seen||mark(key,e.at,e.title,false)){
            if(!e.notified){changed=true;return Object.assign({},e,{notified:true})}
        }
        return e
    })
    for(const e of external)mark(e.key,e.at,e.title,false)
    const keys=Object.keys(saved).sort((a,b)=>saved[b]-saved[a])
    for(const key of keys.slice(2048))delete saved[key]
    return {local:updated,localChanged:changed,due:due,seen:saved}
}
