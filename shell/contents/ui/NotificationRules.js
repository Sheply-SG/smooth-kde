.pragma library
function safeKey(k) {return typeof k==="string"&&/^(desktop|notifyrc):[A-Za-z0-9][A-Za-z0-9_.-]{0,127}$/.test(k)}
function identity(desktop,notifyrc) {
    if(typeof desktop==="string"&&safeKey("desktop:"+desktop))return "desktop:"+desktop
    if(typeof notifyrc==="string"&&safeKey("notifyrc:"+notifyrc))return "notifyrc:"+notifyrc
    return ""
}
function clean(s) {
    let v;try{v=JSON.parse(String(s))}catch(e){return {}}
    if(!v||typeof v!=="object"||Array.isArray(v))return {}
    let out={}
    for(const k of Object.keys(v).sort().slice(0,128))if(safeKey(k)&&["quiet","mute"].includes(v[k]))out[k]=v[k]
    return out
}
function mode(prefs,key) {return safeKey(key)&&["quiet","mute"].includes(prefs[key])?prefs[key]:"normal"}
function edit(prefs,key,want) {
    let p=clean(prefs)
    if(!safeKey(key)||!["normal","quiet","mute"].includes(want))return JSON.stringify(p)
    if(want==="normal")delete p[key]
    else if(Object.keys(p).length<128||key in p)p[key]=want
    return JSON.stringify(p)
}
