// SPDX-License-Identifier: GPL-3.0-only
.pragma library
function id(v){return typeof v==="string"&&/^[A-Za-z0-9._+-]{1,160}\.desktop$/.test(v)}
function hidden(raw){
    let a;try{a=JSON.parse(String(raw))}catch(e){return []}
    return Array.isArray(a)?a.filter((v,i)=>id(v)&&a.indexOf(v)===i).slice(0,128):[]
}
function setHidden(ids,appId,on){
    if(!id(appId)||!Array.isArray(ids))return ids
    const a=ids.filter(v=>v!==appId)
    if(on&&a.length<128)a.push(appId)
    return a
}
function size(v){return ["small","normal","large"].includes(v)?v:"normal"}
function geometry(v){switch(size(v)){case "small":return {width:510,height:490,columns:5};case "large":return {width:790,height:650,columns:8};default:return {width:620,height:565,columns:6}}}
function letter(name){
    const text=String(name||"").trim()
    if(!text)return "#"
    const c=text.charAt(0),upper=c.toUpperCase(),lower=c.toLowerCase(),n=c.charCodeAt(0)
    if(n>=0x2e80&&n<=0x9fff||n>=0xac00&&n<=0xd7af||n>=0xf900&&n<=0xfaff)return "…"
    if(upper!==lower){
       const folded=upper.normalize?upper.normalize("NFD").replace(/[\u0300-\u036f]/g,""):upper
       return folded.charAt(0)
    }
    // Uncased writing systems (Arabic, Hebrew etc.) still get a useful letter.
    if(n>=0x0590&&n<=0x08ff||n>=0x0900&&n<=0x0dff)return c
    return "#"
}
function groups(apps,ids){
    const map=Object.create(null)
    for(const a of apps||[]){
        if(!a||!id(a.id)||ids.includes(a.id)||typeof a.name!=="string")continue
        const l=letter(a.name)
        if(!map[l])map[l]=[]
        map[l].push(a)
    }
    const keys=Object.keys(map).sort((a,b)=>a==="#"?-1:b==="#"?1:a==="…"?1:b==="…"?-1:a.localeCompare(b))
    return keys.map(l=>({letter:l,apps:map[l].sort((a,b)=>a.name.localeCompare(b.name)||a.id.localeCompare(b.id))}))
}
function rows(groups,columns){
    const cols=Math.max(1,Math.min(8,Math.floor(columns)||1)),out=[]
    for(const g of groups){
        out.push({header:true,letter:g.letter,apps:[]})
        for(let i=0;i<g.apps.length;i+=cols)out.push({header:false,letter:g.letter,apps:g.apps.slice(i,i+cols)})
    }
    return out
}

// Optional Start art and native edge-popup anchors. Invalid preferences fall
// back to the existing squares + panel-centred placement.
function buttonStyle(v){return ["squares","smooth","picture"].includes(v)?v:"squares"}
function placement(v){return ["middle","button","pill"].includes(v)?v:"middle"}
function pictureUrl(value){
    const s=String(value||"")
    if(s.length>2048||!/^file:\/\/\/[^/]/.test(s)||/[\x00-\x1f\x7f?#]/.test(s))return ""
    let path;try{path=decodeURIComponent(s.slice(7))}catch(_){return ""}
    if(!/^\/[^/]/.test(path)||/[\x00-\x1f\x7f]/.test(path)||path.split("/").some(part=>part==="."||part==="..")||!/\.(?:png|jpe?g|webp)$/i.test(path))return ""
    return s
}
function usableAnchor(item,panel){
    if(!item||!panel||!item.visible||!(item.width>0)||!(item.height>0))return false
    // Only items in our own panel; never move a separate window or inspect another.
    let p=item
    for(let i=0;p&&i<64;i++,p=p.parent){if(p===panel)return true;if(!p.visible)return false}
    return false
}
function nativeAnchor(mode,panel,button,pill){
    const wanted=placement(mode)==="button"?button:placement(mode)==="pill"?pill:panel
    return usableAnchor(wanted,panel)?wanted:panel
}
