// SPDX-License-Identifier: GPL-3.0-only
.pragma library
.import "DesktopPagerMath.js" as Pager
function mode(value){return ["none","volume","desktops"].includes(value)?value:"none"}
// Conservative gap geometry. Exclude full tile ranges (including rounded corners
// and tiny margins); fail closed until the island layout has actual bounds.
function clearAt(value,extent,ranges){
 if(!Number.isFinite(value)||!Number.isFinite(extent)||extent<=0||value<0||value>=extent||!Array.isArray(ranges)||!ranges.length)return false
 let seen=false
 for(const r of ranges){
  if(!Number.isFinite(r?.start)||!Number.isFinite(r?.size)||r.size<0)return false
  if(r.size===0)continue
  if(r.start < -2||r.start+r.size>extent+2)return false
  seen=true
  if(value>=r.start-2&&value<r.start+r.size+2)return false
 }
 return seen
}
function step(remainder,delta){
 if(!Number.isFinite(remainder)||Math.abs(remainder)>=120||!Number.isInteger(delta)||delta===0||Math.abs(delta)>2400)return {remainder:0,direction:0,valid:false}
 const n=remainder+delta
 return Math.abs(n)>=120?{remainder:n%120,direction:n>0?1:-1,valid:true}:{remainder:n,direction:0,valid:true}
}
function desktopTarget(ids,current,count,wrap,direction){
 if(!Array.isArray(ids)||ids.length!==count||count<2||count>20||!Pager.uuid(current)||Math.abs(direction)!==1)return null
 if(ids.some(v=>!Pager.uuid(v))||new Set(ids).size!==count)return null
 const row=Pager.indexOf(ids,current),next=Pager.step(row,count,-direction,wrap===true)
 if(row<0||next<0||next===row)return null
 return {target:ids[next],current:current,count:count}
}
