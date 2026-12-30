// SPDX-License-Identifier: GPL-3.0-only
.pragma library
function snapshot(screens) {
    if(!screens||screens.length<2||screens.length>32)return null
    const list=[]
    for(const s of screens) {
        const name=String(s?.name??"")
        const x=Number(s?.virtualX),y=Number(s?.virtualY),w=Number(s?.width),h=Number(s?.height)
        if(!/^[A-Za-z0-9._-]{1,64}$/.test(name)||list.some(o=>o.name===name)||
            ![x,y,w,h].every(Number.isFinite)||Math.abs(x)>1000000||Math.abs(y)>1000000||
            w<=0||h<=0||w>100000||h>100000)return null
        list.push({name,x,y,w,h})
    }
    return list.sort((a,b)=>a.name<b.name?-1:a.name>b.name?1:0)
}
function at(list,p) {
    if(!list||!p||!Number.isFinite(p.x)||!Number.isFinite(p.y))return ""
    const matches=list.filter(o=>p.x>=o.x&&p.x<o.x+o.w&&p.y>=o.y&&p.y<o.y+o.h)
    return matches.length===1?matches[0].name:""
}
function direct(saved,current,release,originNow,cardSize) {
    if(!saved||!saved.screens||!current||JSON.stringify(saved.screens)!==JSON.stringify(current)||
        !originNow||!cardSize||saved.origin.x!==originNow.x||saved.origin.y!==originNow.y||
        saved.width!==cardSize.width||saved.height!==cardSize.height)return ""
    const origin=at(saved.screens,saved.press)
    if(!origin||origin!==saved.screen)return ""
    const dest=at(current,release)
    return dest&&dest!==origin?dest:""
}
function sameWindow(saved,uuid,pid) {
    return !!saved&&saved.uuid===uuid&&saved.pid===pid&&Number.isInteger(pid)&&pid>0&&
        typeof uuid==="string"&&/^\{?[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\}?$/i.test(uuid)&&
        uuid.startsWith("{")===uuid.endsWith("}")
}
