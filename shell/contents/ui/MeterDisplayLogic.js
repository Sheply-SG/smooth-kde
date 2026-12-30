// SPDX-License-Identifier: GPL-3.0-only
.pragma library
function mode(v){return ["full","compact","number"].includes(v)?v:"full"}
function gpuMode(v){return ["load","memory","temperature"].includes(v)?v:"load"}
function batteryMode(v){return ["always","low","never"].includes(v)?v:"always"}
function percent(v){return Number.isFinite(v)&&v>=0&&v<=100?v:null}
function batteryTextVisible(v,m){return batteryMode(m)==="always"||batteryMode(m)==="low"&&percent(v)!==null&&v<=20}
function percentText(v){return percent(v)===null?"—":Math.round(v)+"%"}
// The kernel collector omits explicitly absent batteries; null means unavailable.
function clockBattery(stats){
    const cards=Array.isArray(stats?.batteries)?stats.batteries:[]
    const value=percent(stats?.battery)
    const present=cards.length>0||value!==null
    const status=cards.map(b=>b?.status)
    const charging=status.includes("Charging")
    const state=charging?"Charging":status.includes("Discharging")?"Discharging":status.length>0&&status.every(s=>s==="Full")?"Full":status.includes("Not charging")?"Not charging":"Unknown"
    return {present:present,value:value,charging:charging,status:state}
}
function bytes(v){return Number.isFinite(v)&&v>=0?v:null}
function vramCard(card){const u=bytes(card?.vram_used_bytes),t=bytes(card?.vram_total_bytes);return u!==null&&t!==null&&t>0&&u<=t?{used:u,total:t,percent:u/t*100}:null}
function gpu(stats,selected,kind){
    const cards=Array.isArray(stats?.gpus)?stats.gpus:[],card=selected?cards.find(g=>g.id===selected):cards[0];kind=gpuMode(kind)
    if(kind==="load")return {value:percent(selected?card?.busy:stats?.gpu),temp:null,memory:null,card:selected?(card?.model||selected):""}
    if(kind==="memory"){const memory=vramCard(card);return {value:memory?.percent??null,temp:null,memory:memory,card:card?.model||card?.id||selected||""}}
    const t=card?.temperature_c;return {value:null,temp:Number.isFinite(t)&&t>=-40&&t<=200?t:null,memory:null,card:card?.model||card?.id||selected||""}
}
function degree(v){return Number.isFinite(v)?Math.round(v)+"°C":"—"}
function gib(v){return bytes(v)===null?"—":(v/1073741824).toFixed(1)}
function compactRate(v){if(bytes(v)===null)return "—";if(v>=1073741824)return (v/1073741824).toFixed(1)+"G/s";if(v>=1048576)return (v/1048576).toFixed(1)+"M/s";if(v>=1024)return Math.round(v/1024)+"K/s";return Math.round(v)+"B/s"}
