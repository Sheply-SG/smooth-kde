// SPDX-License-Identifier: GPL-3.0-only
.pragma library
function indexOf(ids,current){return Array.from(ids||[]).map(String).indexOf(String(current))}
function uuid(id){return typeof id==="string"&&/^\{?[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\}?$/i.test(id)&&id.startsWith("{")===id.endsWith("}")}
function step(current,count,direction,wrap){
 if(!Number.isInteger(current)||current<0||current>=count||count<2||Math.abs(direction)!==1)return -1
 const next=current+direction
 return wrap?(next+count)%count:Math.max(0,Math.min(count-1,next))
}
function rows(count,current,compact,slots){
 if(!Number.isInteger(count)||count<=0)return []
 const n=Math.min(count,compact?Math.max(1,Math.min(3,Number.isInteger(slots)?slots:3)):20),start=compact?Math.max(0,Math.min(count-n,current-Math.floor(n/2))):0
 return Array.from({length:n},(_,i)=>start+i)
}
function matches(proposal,id,count){return !!proposal&&uuid(id)&&proposal.id===id&&proposal.count===count}
