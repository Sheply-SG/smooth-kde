// SPDX-License-Identifier: GPL-3.0-only
.pragma library

function dateKey(d) {
    return String(d.getFullYear()).padStart(4,"0")+"-"+String(d.getMonth()+1).padStart(2,"0")+"-"+String(d.getDate()).padStart(2,"0")
}
function localDate(key) {
    if(typeof key!=="string"||!/^\d{4}-\d{2}-\d{2}$/.test(key))return null
    const a=key.split("-").map(Number)
    if(a[0]<1900||a[0]>2200)return null
    const d=new Date(a[0],a[1]-1,a[2],12)
    return dateKey(d)===key?d:null
}
function shift(key,n){const d=localDate(key);if(!d)return "";d.setDate(d.getDate()+n);return dateKey(d)}
function own(o,k){return o&&typeof o==="object"&&!Array.isArray(o)&&Object.prototype.hasOwnProperty.call(o,k)}
function day(data,key){
    if(!localDate(key)||!own(data,key))return {known:false,rows:[],total:null}
    const m=data[key]
    if(!m||typeof m!=="object"||Array.isArray(m))return {known:false,rows:[],total:null}
    const keys=Object.keys(m)
    const rows=keys.filter(k=>typeof k==="string"&&k.length>0&&Number.isFinite(m[k])&&m[k]>=0&&m[k]<=86400).map(k=>({name:k,seconds:m[k]}))
    // Corrupt/partially corrupt data isn't a known zero or an exact total.
    if(rows.length!==keys.length)return {known:false,rows:[],total:null}
    rows.sort((a,b)=>b.seconds-a.seconds||a.name.localeCompare(b.name))
    return {known:true,rows:rows,total:rows.reduce((s,r)=>s+r.seconds,0)}
}
function available(data,today){
    const out=Object.keys(data||{}).filter(k=>k<=today&&day(data,k).known).sort()
    if(localDate(today)&&!out.includes(today))out.push(today)
    return out
}
function week(data,selected,today,firstDay){
    const d=localDate(selected)
    if(!d)return []
    const offset=(d.getDay()-(Number(firstDay)%7)+7)%7
    const first=shift(selected,-offset)
    return Array.from({length:7},(_,i)=>{
        const key=shift(first,i)
        const v=key<=today?day(data,key):{known:false,rows:[],total:null}
        return {key:key,known:v.known,total:v.total,future:key>today}
    })
}
