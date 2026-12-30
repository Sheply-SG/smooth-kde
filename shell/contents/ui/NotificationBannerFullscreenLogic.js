// SPDX-License-Identifier: GPL-3.0-only
.pragma library
function rect(r){return !!r&&[r.x,r.y,r.width,r.height].every(Number.isFinite)&&r.width>0&&r.height>0}
function overlap(a,b){return a.x<b.x+b.width&&b.x<a.x+a.width&&a.y<b.y+b.height&&b.y<a.y+a.height}
// Inputs are only native booleans, a model row index (not a window identifier),
// and output rectangles for fullscreen windows. No window identity or content.
function evaluate(knownShape,rows,activeIndex,ownScreen,showDesktop){
    if(knownShape!==true||!Array.isArray(rows)||rows.length>256||!Number.isInteger(activeIndex)||activeIndex< -1||activeIndex>=rows.length||!rect(ownScreen))return "unknown"
    let active=-1,conflict=false,uncertain=false
    for(let i=0;i<rows.length;i++){
        const w=rows[i]
        if(!w||typeof w.isWindow!=="boolean")return "unknown"
        if(w.isWindow===false){if(w.active===true)return "unknown";continue}
        if(typeof w.active!=="boolean"||typeof w.fullscreen!=="boolean"||typeof w.minimized!=="boolean")return "unknown"
        if(w.active){
            if(active!==-1||w.minimized)return "unknown"
            active=i
        }
        // A visible/possibly visible fullscreen task is a veto, never positive
        // evidence of clearance. We intentionally count across desktops/activities.
        if(w.fullscreen&&!w.minimized){
            if(w.active)conflict=true
            else if(!rect(w.screen))uncertain=true
            else if(overlap(w.screen,ownScreen))conflict=true
        }
    }
    if(active!==activeIndex)return "unknown"
    if(conflict)return "fullscreen"
    if(uncertain)return "unknown"
    if(active>=0)return rows[active].fullscreen===false?"clear":"unknown"
    // An empty/invalid active task is NOT proof of desktop; only compositor's
    // authoritative explicit "show desktop" state can provide that evidence.
    return showDesktop===true?"clear":"unknown"
}
function expectedFilter(f){
    return !!f&&typeof f.filterSkipTaskbar==="boolean"&&typeof f.filterSkipPager==="boolean"&&
      typeof f.filterByScreen==="boolean"&&typeof f.filterByVirtualDesktop==="boolean"&&typeof f.filterByActivity==="boolean"&&
      typeof f.filterMinimized==="boolean"&&typeof f.filterNotMinimized==="boolean"&&typeof f.filterNotMaximized==="boolean"&&typeof f.filterHidden==="boolean"&&
      typeof f.filterByRegion==="number"
}
function unfiltered(f){
    return expectedFilter(f)&&f.filterSkipTaskbar===false&&f.filterSkipPager===false&&f.filterByScreen===false&&
       f.filterByVirtualDesktop===false&&f.filterByActivity===false&&f.filterMinimized===false&&f.filterNotMinimized===false&&
       f.filterNotMaximized===false&&f.filterHidden===false&&f.filterByRegion===0
}
