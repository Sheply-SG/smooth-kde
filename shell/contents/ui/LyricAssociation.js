// SPDX-License-Identifier: GPL-3.0-only
// Session-memory association only. Never save paths, lyrics or track history.
.pragma library
const maxEntries = 8
const maxBytes = 512 * 1024
function validPlayer(p){return typeof p==="string"&&/^org\.mpris\.MediaPlayer2\.[A-Za-z_-][A-Za-z0-9_-]*(\.[A-Za-z_-][A-Za-z0-9_-]*)*$/.test(p)&&p.length<=255}
function validOwner(o){return typeof o==="string"&&/^:[0-9]+(?:\.[0-9]+)+$/.test(o)&&o.length<=100}
function validTrack(t){return typeof t==="string"&&t.length<=1024&&/^\/[A-Za-z0-9_]+(?:\/[A-Za-z0-9_]+)*$/.test(t)&&t!=="/org/mpris/MediaPlayer2/TrackList/NoTrack"}
function identity(m){
    if(!m||m.available!==true||!validPlayer(m.player)||!validOwner(m.owner))return ""
    return JSON.stringify([m.player,m.owner,validTrack(m.track)?m.track:"",String(m.title||""),String(m.artist||""),Number.isFinite(m.duration)?m.duration:null])
}
function key(m){return m&&validTrack(m.track)?identity(m):""}
function forget(entries,k){return Array.isArray(entries)?entries.filter(e=>e&&e.key!==k):[]}
function recall(entries,k){if(!k||!Array.isArray(entries))return [];const found=entries.find(e=>e&&e.key===k);return found?found.lines:[]}
function remember(entries,k,lines){
    const rest=forget(entries,k)
    if(!k||!Array.isArray(lines)||!lines.length||lines.length>1000)return rest
    // Backend already validates each line; repeated check keeps memory bounded.
    let bytes=2*k.length, prev=-1
    for(const l of lines){
        if(!l||!Number.isFinite(l.at)||l.at<prev||l.at<0||l.at>604800||typeof l.text!=="string"||l.text.length>2000)return rest
        prev=l.at;bytes+=2*l.text.length+32
        if(bytes>maxBytes)return rest
    }
    const next=[{key:k,lines:lines,bytes:bytes}].concat(rest).slice(0,maxEntries)
    let total=0
    return next.filter(e=>{total+=e.bytes||maxBytes;return total<=maxBytes})
}
