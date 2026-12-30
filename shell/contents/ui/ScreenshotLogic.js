// SPDX-License-Identifier: GPL-3.0-only
.pragma library
function safeUrl(row, folder) {
    if (!row || row.safe !== true || typeof row.url !== "string" ||
        !row.url.startsWith("file:///") || !Number.isSafeInteger(row.bytes) ||
        row.bytes < 1 || row.bytes > 20*1024*1024 ||
        !Number.isSafeInteger(row.modified) || typeof folder !== "string" ||
        !folder.startsWith("/") || /[\x00-\x1f\x7f]/.test(folder)) return ""
    let path
    try { path=decodeURIComponent(row.url.slice(7)) } catch(e) { return "" }
    if (/[\x00-\x1f\x7f]/.test(path) || path.includes("/../") || path.includes("/./")) return ""
    const prefix=folder.replace(/\/+$/, "")+"/"
    if (!path.startsWith(prefix)) return ""
    const name=path.slice(prefix.length)
    if (!name || name.startsWith(".") || name.includes("/") ||
        !/\.(?:png|jpe?g|bmp|tiff?|webp)$/i.test(name)) return ""
    return row.url
}
function observe(rows, folder, previous, pending, baseline, nowSeconds) {
    const seen={},waiting={}
    let notice=null
    for (const row of (Array.isArray(rows)?rows:[]).slice(0,12)) {
        const url=safeUrl(row,folder)
        if (!url) continue
        const fp=row.modified+":"+row.bytes
        seen[url]=fp
        if (!baseline || row.modified>nowSeconds+5 || nowSeconds-row.modified>=180) continue
        if (previous[url]===fp) {
            if (pending[url]===fp && !notice) notice={name:String(row.name||"").slice(0,255),url:url,modified:row.modified,bytes:row.bytes,safe:true}
        } else waiting[url]=fp
    }
    return {seen:seen,waiting:waiting,notice:notice}
}
