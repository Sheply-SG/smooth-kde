.pragma library
function position(v){return ["pill","top-left","top-right","bottom-left","bottom-right"].includes(v)?v:"pill"}
function seconds(v){return Math.max(4,Math.min(60,Number.isFinite(Number(v))&&Number(v)>0?Math.round(Number(v)):15))}
function rectangle(r){return !!r&&[r.x,r.y,r.width,r.height].every(Number.isFinite)&&r.width>0&&r.height>0}
function sameScreen(a,b){return rectangle(a)&&rectangle(b)&&a.x===b.x&&a.y===b.y&&a.width===b.width&&a.height===b.height}
function fullscreenState(active,window,fullscreen,screen,ownScreen){
    if(active!==true||window!==true||typeof fullscreen!=="boolean"||!rectangle(screen)||!rectangle(ownScreen))return "unknown"
    return fullscreen&&sameScreen(screen,ownScreen)?"fullscreen":"clear"
}
function active(enabled,quiet,fullscreen,until,now){return enabled===true&&!quiet&&fullscreen!=="fullscreen"&&Number.isFinite(until)&&Number.isFinite(now)&&until>now}
function cornerVisible(display,flyoutOpen,eventActive){return eventActive===true&&flyoutOpen===true&&position(display)!=="pill"}
