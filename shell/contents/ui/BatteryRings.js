.pragma library
function validKey(key) { return typeof key==="string" && /^bt-[a-f0-9]{16}$/.test(key) }
function rows(info) {
    if (!info || info.available!==true || !Array.isArray(info.devices)) return []
    let seen={}, result=[]
    for (const d of info.devices) {
        if (!d || !validKey(d.key) || seen[d.key] || typeof d.battery!=="number" ||
            !Number.isInteger(d.battery) || d.battery<0 || d.battery>100) continue
        seen[d.key]=true
        result.push({key:d.key,name:typeof d.name==="string"&&d.name.trim()?d.name:"Bluetooth",battery:d.battery})
    }
    return result.sort((a,b)=>a.key.localeCompare(b.key))
}
function selected(pref) {
    if (pref==="auto") return null
    if (typeof pref!=="string") return []
    return [...new Set(pref.split(",").filter(validKey))].slice(0,128)
}
function visible(info,pref,limit) {
    const devices=rows(info), keys=selected(pref)
    return (keys===null?devices:keys.map(k=>devices.find(d=>d.key===k)).filter(Boolean)).slice(0,limit)
}
function edit(pref, key, enable, info) {
    if (!validKey(key)) return pref
    let keys=selected(pref)
    if(keys===null) keys=rows(info).map(d=>d.key)
    if(enable && !keys.includes(key)) keys.push(key)
    if(!enable) keys=keys.filter(k=>k!==key)
    return keys.slice(0,128).join(",")
}
function tooltip(s) {return s.replace(/&/g,"&amp;").replace(/</g,"&lt;").replace(/>/g,"&gt;")}
