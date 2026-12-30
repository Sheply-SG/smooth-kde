// SPDX-License-Identifier: GPL-3.0-only
.pragma library
.import "OtpIdentity.js" as Identity
// No action URLs or body reads; only the native sender-provided default action.
function snapshot(model,i,r) {
    try {
        if(model.groupMode!==r.ungrouped||i<0||i>=model.count)return null
        const idx=model.index(i,0),get=k=>model.data(idx,k)
        if(get(r.group)===true||get(r.expired)!==false||get(r.hasDefault)!==true)return null
        return Identity.record(get(r.id),get(r.type),get(r.created),get(r.updated),r.notification)
    } catch(e) {return null}
}
function resolve(model,r,expected) {
    if(!expected)return -1
    let match=-1
    for(let i=0;i<Math.min(30,model.count);i++) {
        if(Identity.equal(snapshot(model,i,r),expected)){
            if(match!==-1)return -1
            match=i
        }
    }
    return match
}
function request(model,r,expected,activationWindow) {
    if(!activationWindow)return false
    const row=resolve(model,r,expected)
    if(row<0)return false
    let previous
    try {
        previous=model.window
        model.window=activationWindow
        if(resolve(model,r,expected)!==row)return false
        model.invokeDefaultAction(model.index(row,0),r.none)
        return true
    } catch(e) {return false}
    finally {try{model.window=previous}catch(e){}}
}
