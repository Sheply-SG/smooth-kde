// SPDX-License-Identifier: GPL-3.0-only
.pragma library
.import "NotificationRules.js" as Rules
.import "Codes.js" as Codes
function clean(value) {
    let v;try{v=JSON.parse(String(value))}catch(e){return {}}
    if(!v||typeof v!=="object"||Array.isArray(v))return {}
    let out={}
    for(const k of Object.keys(v).sort().slice(0,128))
        if(Rules.safeKey(k)&&["metadata","preview"].includes(v[k]))out[k]=v[k]
    return out
}
function mode(prefs,key){return Rules.safeKey(key)&&["metadata","preview"].includes(prefs[key])?prefs[key]:"off"}
function edit(prefs,key,want){
    const p=clean(prefs)
    if(!Rules.safeKey(key)||!["off","metadata","preview"].includes(want))return JSON.stringify(p)
    if(want==="off")delete p[key]
    else if(key in p||Object.keys(p).length<128)p[key]=want
    return JSON.stringify(p)
}
function nativeEligibility(key,nativePopupDisabled,nativeHistoryAllowed,capsuleMode){
    return Rules.safeKey(key)&&nativePopupDisabled===true&&nativeHistoryAllowed===true&&capsuleMode==="normal"
}
// An enabled bridge requires its own fresh positive evidence. An independent native veto wins.
function fullscreenEvidence(enabled,nativeState,bridgeState){
    if(enabled!==true)return nativeState
    if(nativeState==="fullscreen"||bridgeState==="fullscreen")return "fullscreen"
    return ["normal","desktop","null-clear"].includes(bridgeState)?"clear":"unknown"
}
function allowed(lock,fullscreen,dnd,nativeValid,quiet){
    return lock==="unlocked"&&fullscreen==="clear"&&dnd===false&&nativeValid===true&&quiet===false
}
function fresh(created,now){return Number.isSafeInteger(created)&&Number.isSafeInteger(now)&&now>=created&&now-created<=5000}
function plain(v,max){
    if(typeof v!=="string")return ""
    return v.slice(0,4096).replace(/<[^>]*>/g," ").replace(/&(?:nbsp|amp|lt|gt|quot|apos|#\d+|#x[0-9a-f]+);/gi," ")
        .replace(/[\x00-\x1f\x7f\u202a-\u202e\u2066-\u2069]/g," ").replace(/\s+/g," ").trim().slice(0,max)
}
function preview(title,body){
    // Refuse rather than partly disclose any suspected authentication message.
    // These conservative heuristics are not a general secret detector.
    if(typeof title!=="string"||typeof body!=="string"||title.length>4096||body.length>4096)return {}
    const a=plain(title,4096),b=plain(body,4096),all=a+" "+b
    if(Codes.find(all)||/(?:\b(?:otp|2fa|password|passcode|verification code|one.time|secret|token|api.key|login code)\b|парол[ьяю]|секрет|код подтверждения|одноразов|验证码|認証コード|인증번호)/i.test(all)||/(?:^|\D)\d{4,8}(?:\D|$)/.test(all))return {}
    return {title:a.slice(0,160),body:b.slice(0,420)}
}
function safeIcon(s){return typeof s==="string"&&/^[a-zA-Z0-9][a-zA-Z0-9_.-]{0,80}$/.test(s)?s:"dialog-information"}
function point(area,w,h,placement,margin){
    const x=placement.endsWith("left")?area.x+margin:area.x+area.width-w-margin
    const y=placement.startsWith("bottom")?area.y+area.height-h-margin:area.y+margin
    return {x:Math.max(area.x,Math.min(x,area.x+Math.max(0,area.width-w))),y:Math.max(area.y,Math.min(y,area.y+Math.max(0,area.height-h)))}
}
