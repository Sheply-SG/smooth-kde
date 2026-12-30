// SPDX-License-Identifier: GPL-3.0-only
.pragma library
function launcherDrop(urls) {
    return Array.isArray(urls) && urls.length>0 && urls.length<=16 && urls.every(u=>typeof u==="string"&&u.length<=1024&&(/^(?:applications:)[A-Za-z0-9._+-]{1,160}\.desktop$/.test(u)||/^file:\/\/\/[^\r\n?#]+\.desktop$/.test(u)))
}
function uniquePid(pids) {
    if(!Array.isArray(pids)||!pids.length||pids.length>256)return 0
    const pid=pids[0]
    return Number.isInteger(pid)&&pid>1&&pids.every(p=>p===pid)?pid:0
}
function uniqueStream(streams,pid){
    if(!Number.isInteger(pid)||pid<=1)return null
    const matches=streams.filter(s=>s&&s.pid===pid&&!s.portalAppId&&!s.virtual)
    return matches.length===1?matches[0]:null
}
function nextVolume(current,normal,direction){
    if(!Number.isFinite(current)||!Number.isFinite(normal)||normal<=0||Math.abs(direction)!==1)return null
    return Math.max(0,Math.min(normal,Math.round(current+direction*normal*.05)))
}

// MIME shape only: do not read URLs or the filesystem during hover.
function ordinaryFileDrag(raw) {
    if(!raw||!Number.isInteger(raw.length)||raw.length<1||raw.length>64)return false
    return Array.from(raw).every(u=>{
        const t=String(u)
        if(t.length>2048||!/^file:\/\/\/[^/]/.test(t)||/[\x00-\x1f\x7f?#]/.test(t))return false
        let path;try{path=decodeURIComponent(t.slice(7))}catch(_){return false}
        return !/[\x00-\x1f\x7f]/.test(path)&&!path.split("/").some(part=>part==="."||part==="..")&&!/\.desktop$/i.test(path)
    })
}
function windowKey(ids,pid){
    if(!ids||ids.length!==1||!Number.isInteger(pid)||pid<=0)return ""
    const id=ids[0]
    if(typeof id==="number"&&Number.isSafeInteger(id)&&id>0)return "x11:"+id+":"+pid
    if(typeof id==="string"&&/^\{?[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\}?$/i.test(id)&&id.startsWith("{")===id.endsWith("}"))return "wayland:"+id+":"+pid
    return ""
}
