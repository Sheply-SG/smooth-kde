// SPDX-License-Identifier: GPL-3.0-only
// Group geometry inspired by Smooth's three-row model; logical axis works both horizontally and vertically.
.pragma library

var zones=["start","middle","end"]
function clean(order,raw){
    let source=raw
    try{if(typeof raw==="string")source=JSON.parse(raw)}catch(e){source={}}
    if(!source||typeof source!=="object"||Array.isArray(source))source={}
    const out={start:[],middle:[],end:[]},seen=[]
    for(const z of zones)for(const key of (Array.isArray(source[z])?source[z]:[])){
        if(order.includes(key)&&!seen.includes(key)){out[z].push(key);seen.push(key)}
    }
    for(const key of order)if(!seen.includes(key))out.middle.push(key)
    return out
}
function zone(groups,key){return zones.find(z=>groups[z].includes(key))||"middle"}
function flatten(groups,allowed){const out=[];for(const z of zones)for(const k of groups[z])if(allowed.includes(k))out.push(k);return out}
function move(groups,key,to,index){
    if(!zones.includes(to)||!zones.some(z=>groups[z].includes(key)))return groups
    const out={start:groups.start.filter(x=>x!==key),middle:groups.middle.filter(x=>x!==key),end:groups.end.filter(x=>x!==key)}
    const row=out[to];row.splice(Math.max(0,Math.min(row.length,index)),0,key)
    return out
}
function put(groups,key,to){
    if(!zones.includes(to)||zone(groups,key)===to)return groups
    const row=groups[to];return move(groups,key,to,to==="end"&&key!=="showDesktop"?0:row.length)
}
function preset(order,mode){
    if(mode==="windows")return {start:order.filter(k=>k==="dock"),middle:order.filter(k=>k==="pill"),end:order.filter(k=>k!=="dock"&&k!=="pill")}
    return {start:[],middle:order.slice(),end:[]}
}
function model(groups,displayed){
    const keys=flatten(groups,displayed),out=[]
    for(const k of keys){out.push("@"+k);out.push(k)}
    out.push("@tail")
    return out
}
function empty(){return {widths:{},gaps:{},positions:[],omitted:[],extent:0}}
function number(x,fallback){return Number.isFinite(x)?Math.max(0,x):fallback}
// Preferred sizes come from the same existing delegates, not a second set of widgets.
// At a tight extent, shrink to stated minima, then omit optional islands. Keep dock,
// clock and active pill; last-resort compression maintains non-overlap even at tiny extents.
function plan(entries,groups,extent,gap,protectedKey){
    extent=Math.floor(number(extent,0));gap=Math.floor(number(gap,0))
    const result=empty();result.extent=extent
    const by={}
    for(const e of entries){if(e&&typeof e.key==="string"){
        const pref=Math.max(1,Math.ceil(number(e.preferred,90)))
        by[e.key]={key:e.key,pref:pref,min:Math.max(1,Math.min(pref,Math.ceil(number(e.minimum,44))))}
    }}
    const all=flatten(groups,Object.keys(by))
    for(const k of all){result.widths[k]=0;result.gaps["@"+k]=0}
    let active=all.slice()
    const fixed=k=>["dock","pill","clock"].includes(k)||k===protectedKey
    const distance=k=>Math.abs(all.indexOf(k)-Math.max(0,all.indexOf("pill")))
    const rank=k=>(["tray","desktops","showDesktop"].includes(k)?0:1000)+distance(k)
    const minimum=()=>active.reduce((s,k)=>s+by[k].min,0)+Math.max(0,active.length-1)*gap
    while(active.length>1&&minimum()>extent){
        const optional=active.filter(k=>!fixed(k)).sort((a,b)=>rank(b)-rank(a))
        if(!optional.length)break
        const k=optional[0];active=active.filter(x=>x!==k);result.omitted.push(k)
    }
    if(!active.length){result.gaps["@tail"]=extent;return result}
    // Avoid negative usable space even when a panel is arbitrarily tiny.
    if(active.length>1&&minimum()>extent)gap=Math.min(gap,Math.floor(extent/(active.length-1)))
    const budget=Math.max(0,extent-Math.max(0,active.length-1)*gap)
    const pref=active.reduce((s,k)=>s+by[k].pref,0),min=active.reduce((s,k)=>s+by[k].min,0)
    for(const k of active){
        let size=pref<=budget?by[k].pref:budget>=min&&pref>min?by[k].pref-(pref-budget)*(by[k].pref-by[k].min)/(pref-min):min>0?budget*by[k].min/min:0
        result.widths[k]=Math.max(0,Math.floor(size+0.00001))
    }
    active=active.filter(k=>result.widths[k]>0)
    for(const k of all)if(!active.includes(k)&&!result.omitted.includes(k))result.omitted.push(k)
    const pieces=zones.map(z=>groups[z].filter(k=>active.includes(k)))
    const lengths=pieces.map(row=>row.reduce((s,k)=>s+result.widths[k],0)+Math.max(0,row.length-1)*gap)
    const [l,m,r]=lengths
    // Original Smooth anchors the endpoints and moves the centre only to avoid collisions.
    const lo=l+(l&&m?gap:0),hi=extent-r-m-(r&&m?gap:0)
    const middle=Math.max(lo,Math.min(Math.round((extent-m)/2),Math.max(lo,hi)))
    const starts=[0,middle,Math.max(0,extent-r)]
    let end=0
    pieces.forEach((row,z)=>{
        let x=starts[z]
        for(const k of row){
            x=Math.max(x,end)
            const w=Math.min(result.widths[k],Math.max(0,extent-x))
            result.widths[k]=w
            result.gaps["@"+k]=Math.max(0,x-end)
            result.positions.push({key:k,start:x,size:w,zone:zones[z]})
            end=x+w;x=end+gap
        }
    })
    result.gaps["@tail"]=Math.max(0,extent-end)
    return result
}
// Original Smooth's drop_at: compare the held item's centre in every possible
// destination, with a one-pixel preference for its current slot on a crowded bar.
function dropAt(groups,key,x,entries,extent,gap){
    if(!Number.isFinite(x)||!entries.some(e=>e.key===key)||!zones.some(z=>groups[z].includes(key)))return groups
    const current=zone(groups,key),at=groups[current].indexOf(key)
    let best=groups,score=Infinity
    for(const z of zones){
        const n=groups[z].filter(k=>k!==key).length
        for(let i=0;i<=n;i++){
            const candidate=move(groups,key,z,i),p=plan(entries,candidate,extent,gap,key).positions.find(o=>o.key===key)
            if(!p||p.size<=0)continue
            const d=Math.abs(p.start+p.size/2-x)-(z===current&&i===at?1:0)
            if(d<score){score=d;best=candidate}
        }
    }
    return best
}
