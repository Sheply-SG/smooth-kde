.pragma library
// SPDX-License-Identifier: GPL-3.0-only
// Title formats from by-sonic/smooth-ru commit 0232d09d8bbf1d596956d978af0ad560f07ec1ad
// crates/core/src/tasks.rs unread(); narrower exact Linux desktop allowlist.
// https://github.com/by-sonic/smooth-ru/blob/0232d09d8bbf1d596956d978af0ad560f07ec1ad/crates/core/src/tasks.rs
// Never returns or stores a title; only an integer, 0 for absent/unsupported.
function kind(id, launcher) {
    const known = {
        "org.telegram.desktop":"Telegram","telegramdesktop":"Telegram","telegram-desktop":"Telegram","telegram":"Telegram",
        "com.discordapp.discord":"Discord","discord":"Discord",
        "com.whatsapp.whatsapp":"WhatsApp","whatsapp":"WhatsApp","whatsapp-desktop":"WhatsApp"
    }
    const ids=[id,launcher].map(v=>String(v||"").trim().toLowerCase().replace(/^applications:/,""))
    for(const key of ids){
        // Do not infer identity from arbitrary paths, substrings or a window title.
        if(!/^[a-z0-9._-]{1,128}$/.test(key))continue
        const base=key.endsWith(".desktop")?key.slice(0,-8):key
        if(Object.prototype.hasOwnProperty.call(known,key))return known[key]
        if(Object.prototype.hasOwnProperty.call(known,base))return known[base]
    }
    return ""
}
function number(s) {
    if(!/^\d{1,10}\+?$/.test(s))return 0
    const n=Number(s.replace(/\+$/,""))
    return Number.isInteger(n)&&n>=0&&n<=4294967295?n:0
}
function unread(text, app) {
    if(!["Telegram","Discord","WhatsApp"].includes(app)||typeof text!=="string"||text.length>4096)return 0
    const t=text.replace(/^[\s\u200e\u200f\u2068\u2069]+|[\s\u200e\u200f\u2068\u2069]+$/g,"")
    const first=t.match(/^\(([0-9]{1,10}\+?)\) (.*)$/)
    if(first&&(first[2]===app||first[2].startsWith(app+" ")||first[2].startsWith(app+"|")))return number(first[1])
    const last=t.match(/^(.*)\(([^()]*)\)$/)
    if(last&&(app==="Telegram"||last[1].replace(/\s+$/,"")===app))return number(last[2])
    return 0
}
function nativeCount(visible, count) {
    const n=Number(count)
    return visible&&Number.isInteger(n)&&n>0?Math.min(n,4294967295):0
}
function label(n) { return n>99?"99+":String(n) }
