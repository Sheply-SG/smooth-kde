.pragma library
// Logical pixels only. Qt and the compositor apply the display DPI exactly once.
function preferredCell(cross) {return Math.max(1,Math.min(52,Math.floor(cross-4)))}
function minimumCell(cross){const p=preferredCell(cross);return Math.max(1,Math.min(p,Math.max(28,Math.round(p*.90))))}
function trashReserve(enabled){return enabled===true?41:0}
function preferredIsland(count,cross,available,trash){
    const base=94+trashReserve(trash), cap=Math.max(base,Math.min(720,Math.round(available*.52)))
    return Math.max(base,Math.min(cap,base+Math.max(0,count)*(preferredCell(cross)+1)))
}
function minimumIsland(count,cross,trash){const extra=trashReserve(trash);return count>0?Math.max(108+extra,94+extra+minimumCell(cross)):94+extra}
function layout(count,span,cross){
    count=Math.max(0,Math.floor(count));span=Math.max(0,Math.floor(span));const p=preferredCell(cross),m=minimumCell(cross),gap=1
    if(!count||!span)return {slots:0,cell:0,gap:gap,view:0,overflow:0}
    const cap=Math.floor((span+gap)/(m+gap))
    if(count<=cap){
        const c=Math.max(1,Math.min(p,Math.floor((span-(count-1)*gap)/count)))
        return {slots:count,cell:c,gap:gap,view:count*c+(count-1)*gap,overflow:0}
    }
    // Reserve a single compact cyclic page control. Always preserve at least one
    // actionable task cell whenever two logical pixels are available.
    const button=Math.max(1,Math.min(span-1,span<48?Math.round(span*.32):Math.max(18,Math.min(28,Math.round(span*.18)))))
    const between=span>2?1:0,rest=Math.max(0,span-button-between)
    if(rest<=0)return {slots:0,cell:0,gap:gap,view:0,overflow:span}
    let slots=Math.max(1,Math.min(count,Math.floor((rest+gap)/(m+gap))))
    const c=Math.max(1,Math.min(p,Math.floor((rest-(slots-1)*gap)/slots)))
    return {slots:slots,cell:c,gap:gap,view:slots*c+(slots-1)*gap,overflow:button}
}
function artwork(w,h){
    // Leave room for app glyphs' hover/hop and for the selected indicator.
    return Math.max(0,Math.min(40,Math.floor(Math.min(w,h)*.78)))
}
