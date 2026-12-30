// SPDX-License-Identifier: GPL-3.0-only
.pragma library
function desktopId(value) {
    const s=String(value||"")
    return /^applications:[A-Za-z0-9._+-]{1,152}\.desktop$/.test(s)?s.slice(13):""
}
function bareId(value) {
    const s=String(value||"")
    return /^[A-Za-z0-9._+-]{1,152}\.desktop$/.test(s)?s:""
}
function cleanLabel(value) {
    return typeof value==="string"&&value.length<=240&&!/[\x00-\x1f\x7f]/.test(value)?value.trim():""
}
function staticActions(raw) {
    if(!raw||!Number.isInteger(raw.length)||raw.length>128)return []
    return Array.from(raw).filter(a=>a&&typeof a==="object"&&a.separator!==true&&!(typeof a.isSeparator==="function"&&a.isSeparator())&&a.enabled===true&&typeof a.trigger==="function"&&!!cleanLabel(a.text)).slice(0,12)
}
function localRecentArg(arg) {
    if(!arg||arg.length!==2||typeof arg[0]!=="string"||typeof arg[1]!=="string")return null
    const resource=arg[0],mime=arg[1]
    if(resource.length>4096||mime.length>128||/[\x00-\x1f\x7f]/.test(resource)||
       !/^[A-Za-z0-9.+_-]+\/[A-Za-z0-9.+_-]+$/.test(mime)||
       /(?:desktop|executable|shellscript|sharedlib|msdownload|x-msdos-program)/i.test(mime))return null
    let path=resource
    if(resource.startsWith("file:///")){
        if(/[?#]/.test(resource))return null
        try{path=decodeURIComponent(resource.slice(7))}catch(_){return null}
    }
    if(!/^\/[^/]/.test(path)||/[\x00-\x1f\x7f]/.test(path)||path.split("/").some(p=>p==="."||p==="..")||/\.(?:desktop|exe|bat|cmd|sh)$/i.test(path))return null
    return [resource,mime]
}
function recentActions(raw) {
    if(!raw||!Number.isInteger(raw.length)||raw.length>128)return []
    const out=[]
    for(const action of raw){
        // Native Kicker also provides edit/add/uninstall/forget. Never expose them.
        if(!action||action.actionId!=="_kicker_recentDocument")continue
        const title=cleanLabel(action.text),arg=localRecentArg(action.actionArgument)
        if(title&&arg&&!out.some(x=>x.arg[0]===arg[0]))out.push({title:title,arg:arg})
        if(out.length>=5)break
    }
    return out
}
