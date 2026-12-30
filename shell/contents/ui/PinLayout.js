.pragma library
// SPDX-License-Identifier: GPL-3.0-only
// Pure proposals. The caller commits both state fields only after confirmation.
function id(v) { return typeof v === "string" && v.length <= 160 && v.endsWith(".desktop") && !/[;\/\r\n]/.test(v) }
function pin(v) { return "applications:" + v }
function ungrouped(pins, folders, a, b) {
    return id(a) && id(b) && a !== b && pins.includes(pin(a)) && pins.includes(pin(b))
        && !folders.some(f => f.apps.includes(a) || f.apps.includes(b))
}
function move(pins, folders, a, b, mode) {
    if (!ungrouped(pins,folders,a,b) || !["before","after"].includes(mode)) return null
    const next = pins.slice()
    next.splice(next.indexOf(pin(a)),1)
    next.splice(next.indexOf(pin(b))+(mode==="after"?1:0),0,pin(a))
    return next
}
function folder(pins,folders,a,b,name) {
    const n=String(name).trim()
    if (!ungrouped(pins,folders,a,b) || folders.length>=12 || !n || n.length>40 || /[\r\n]/.test(n) || folders.some(f=>f.name===n)) return null
    return folders.map(f=>({name:f.name,apps:f.apps.slice()})).concat([{name:n,apps:[b,a]}])
}
function letter(name) {
    const a=String(name||"").trim().charAt(0).toUpperCase()
    return /^[A-ZА-ЯЁ]$/.test(a) ? a : "#"
}
