// SPDX-License-Identifier: GPL-3.0-only
.pragma library
function timeMode(mode){return ["auto","24","12"].includes(mode)?mode:"24"}
function dateMode(mode){return ["current","day","short","full","off"].includes(mode)?mode:"current"}
function restMode(mode){return ["current","greeting","date","weather","words","dot","hidden"].includes(mode)?mode:"current"}
function timeText(date,locale,mode,seconds,shortFormat){
    const m=timeMode(mode)
    const twelve=m==="12"||(m==="auto"&&/[aA][pP]/.test(locale.timeFormat(shortFormat)))
    return date.toLocaleTimeString(locale,(twelve?"h:mm":"HH:mm")+(seconds?":ss":"")+(twelve?" AP":""))
}
function dateText(date,locale,mode,shortFormat){
    switch(dateMode(mode)){
    case "off":return ""
    case "day":return date.toLocaleDateString(locale,"ddd d")
    case "short":return date.toLocaleDateString(locale,shortFormat)
    case "full":return date.toLocaleDateString(locale,"ddd")+" "+date.toLocaleDateString(locale,shortFormat)
    default:return date.toLocaleDateString(locale,"ddd dd.MM")
    }
}
function greetingKind(date){const h=date.getHours();return h>=5&&h<12?"morning":h>=12&&h<18?"day":h>=18&&h<23?"evening":"night"}
function words(value){
    const text=String(value||"").replace(/[\x00-\x1f\x7f\u202a-\u202e\u2066-\u2069]/g," ").trim()
    let out="",count=0
    for(let i=0;i<text.length&&count<48;i++){
        const c=text.charCodeAt(i)
        if(c>=0xd800&&c<=0xdbff){
            const next=text.charCodeAt(i+1)
            if(next>=0xdc00&&next<=0xdfff){out+=text.slice(i,i+2);i++;count++}
        }else if(c<0xdc00||c>0xdfff){out+=text[i];count++}
    }
    return out
}
function hasWeather(info){return !!info&&info.available===true&&typeof info.temperature==="number"&&Number.isFinite(info.temperature)}
function active(values){return values.some(Boolean)}
