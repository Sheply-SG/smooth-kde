// SPDX-License-Identifier: GPL-3.0-only
.pragma library
// Klipper UUID is opaque; never interpret as a path or expose as a label.
function identity(v) {
    const s=typeof v==="string"?v:String(v??"")
    return /^[A-Za-z0-9{}-]{16,128}$/.test(s)?s:""
}
function type(v){return v===4||v==="4"?"image":v===8||v==="8"?"files":""}
function imageSize(v){
    const w=Number(v?.width),h=Number(v?.height)
    return Number.isInteger(w)&&Number.isInteger(h)&&w>0&&h>0&&w<=8192&&h<=8192&&w*h<=32000000?{w:w,h:h}:null
}
function localUri(value){
    const s=typeof value==="string"?value:String(value??"")
    if(s.length<9||s.length>4096||!s.startsWith("file:///")||/[\x00-\x20\x7f?#\\]/.test(s))return ""
    try{
        const path=decodeURIComponent(s.slice(7))
        if(!path.startsWith("/")||path.startsWith("//")||/[\x00-\x1f\x7f\\]/.test(path)||path.split("/").some(p=>p===".."||p==="."))return ""
        return s
    }catch(e){return ""}
}
function fileNames(value){
    if(typeof value!=="string"||!value.length||value.length>16384)return null
    const raw=value.split(/ +/)
    if(!raw.length||raw.length>32)return null
    const names=[]
    for(const s of raw){
        const uri=localUri(s)
        if(!uri)return null
        const base=decodeURIComponent(uri.split("/").filter(Boolean).pop()||"")
        if(!base||base.length>255||/[\x00-\x1f\x7f\/\\]/.test(base)||base===".."||base===".")return null
        names.push(base)
    }
    return names
}
function same(row,id,kind){return !!row&&identity(row.uuid)===id&&type(row.type)===kind}
