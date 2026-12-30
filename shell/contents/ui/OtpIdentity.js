// SPDX-License-Identifier: GPL-3.0-only
.pragma library
// Metadata only. No notification text or clipboard operations.
function timestamp(v) {
    if(v===null||v===undefined||v==="")return null
    const n=typeof v==="number"?v:(v instanceof Date?v.getTime():Date.parse(String(v)))
    return Number.isSafeInteger(n)&&n>0?n:null
}
function record(id,type,created,updated,notificationType) {
    const key=String(id??"")
    if(type!==notificationType||! /^(?:[1-9][0-9]{0,9})$/.test(key)||Number(key)>4294967295)return null
    const c=timestamp(created),u=timestamp(updated)
    if(c===null||(u!==null&&u<c))return null
    return {key:key+":"+c+":"+(u===null?"-":u),created:c}
}
function fresh(r,now) {return !!r&&Number.isSafeInteger(now)&&now>=r.created&&now-r.created<45000}
function equal(a,b) {return !!a&&!!b&&a.key===b.key}
