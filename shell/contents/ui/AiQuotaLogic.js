// SPDX-License-Identifier: GPL-3.0-only
.pragma library
function detail(v){return ["current","rings","apart","numbers","marks","names"].includes(v)?v:"current"}
function selection(v){return ["first","fullest","session","week"].includes(v)?v:"first"}
function count(v){return v==="used"?"used":"left"}
function text(v,fallback){return typeof v==="string"?v.replace(/[\x00-\x1f\x7f\u202a-\u202e\u2066-\u2069]/g," ").replace(/</g,"‹").replace(/>/g,"›").trim().slice(0,64)||fallback:fallback}
function provider(v){
    const s=text(v,"other").toLowerCase()
    const aliases=[["claude","anthropic"],["codex","openai","chatgpt"],["cursor"],["copilot"],["opencode"],["gemini"],["mistral"],["deepseek"],["openrouter"],["t3"],["antigravity"]]
    for(const a of aliases)if(a.some(k=>s===k||s.startsWith(k+" ")||s.endsWith(" "+k)))return a[0]
    return "other"
}
function serviceName(p,maker){return ({claude:"Claude",codex:"Codex / OpenAI",cursor:"Cursor",copilot:"GitHub Copilot",opencode:"OpenCode",gemini:"Gemini",mistral:"Mistral",deepseek:"DeepSeek",openrouter:"OpenRouter",t3:"T3",antigravity:"Antigravity"})[p]||maker}
function mark(p){return ["claude","codex","cursor","copilot","opencode","gemini","mistral","deepseek","openrouter"].includes(p)?p:""}
function percent(n){return typeof n==="number"&&Number.isFinite(n)&&n>=0&&n<=100?n:null}
function timestamp(v){
    if(typeof v==="number"&&Number.isFinite(v)&&v>0&&v<253402300800000)return v>=1e11?v/1000:v
    if(typeof v==="string"&&/^\d{4}-\d\d-\d\dT\d\d:\d\d(?::\d\d(?:\.\d+)?)?(?:Z|[+-]\d\d:\d\d)$/.test(v)){
        const n=Date.parse(v);return Number.isFinite(n)?n/1000:null
    }
    return null
}
function balance(raw,unit){
    const v=raw&&typeof raw==="object"?raw.amount:raw
    const u=raw&&typeof raw==="object"?raw.currency:unit
    if(typeof u!=="string"||!/^([A-Za-z]{3}|credits|tokens)$/.test(u))return null
    const n=typeof v==="number"?v:typeof v==="string"&&/^[+-]?\d+(?:\.\d+)?$/.test(v)&&v.length<=24?Number(v):NaN
    return Number.isFinite(n)&&Math.abs(n)<1e10?{amount:n,currency:u.length===3?u.toUpperCase():u}:null
}
function balanceText(b,locale){
    if(!b)return ""
    const digits=["JPY","KRW","VND"].includes(b.currency)?0:Math.abs(b.amount)>0&&Math.abs(b.amount)<.01?4:2
    return Number(b.amount).toLocaleString(locale,"f",digits)+" "+b.currency
}
function windows(raw,origin,now){
    const result=[]
    for(const w of (Array.isArray(raw)?raw:[]).slice(0,32)){
        if(!w||typeof w!=="object")continue
        let left=percent(w.remaining_percent)
        if(left===null&&origin!=="status"){
            const used=percent(w.used_percent)
            if(used!==null)left=100-used
            else if(typeof w.used==="number"&&Number.isFinite(w.used)&&w.used>=0){
                const divisor=typeof w.of==="number"&&Number.isFinite(w.of)&&w.of>0?w.of:100
                if(w.used<=divisor)left=100-w.used/divisor*100
            }
        }
        const reset=timestamp(w.resets_at),seen=timestamp(w.observed_at)
        let minutes=w.window_minutes??w.minutes
        if(typeof minutes!=="number"||!Number.isFinite(minutes)||minutes<1||minutes>525600)minutes=null
        const expired=w.expired_snapshot===true||(reset!==null&&reset<=now)||(reset===null&&seen!==null&&minutes!==null&&seen+minutes*60<=now)
        if(expired)left=null
        result.push({label:text(w.label,""),left:left,minutes:minutes,reset:reset,resetText:typeof w.resets_at==="string"?w.resets_at:"",expired:expired,
            pace:!expired&&typeof w.usage_percent_per_hour==="number"&&Number.isFinite(w.usage_percent_per_hour)?w.usage_percent_per_hour:null,
            projected:!expired&&typeof w.projected_used_percent_at_reset==="number"&&Number.isFinite(w.projected_used_percent_at_reset)?w.projected_used_percent_at_reset:null,
            exhaustion:!expired?timestamp(w.estimated_exhaustion_at):null})
    }
    return result
}
function seats(raw){
    let o;try{o=JSON.parse(String(raw))}catch(e){return {}}
    const out={}
    if(!o||Array.isArray(o)||typeof o!=="object")return out
    for(const k of Object.keys(o).slice(0,64))if(/^[a-f0-9]{32}$/.test(k)&&["bar","panel","hidden"].includes(o[k]))out[k]=o[k]
    return out
}
function setSeat(raw,key,value){const s=seats(raw);if(/^[a-f0-9]{32}$/.test(key)&&["bar","panel","hidden"].includes(value)&&(s[key]||Object.keys(s).length<64))s[key]=value;return JSON.stringify(s)}
function plans(status,exported,local,seatMap,now,keyer){
    const out=[]
    function add(a,origin){
        if(!a||typeof a!=="object")return
        const label=text(origin==="status"?a.account_label:a.name,"")
        if(!label)return
        const maker=text(a.provider||a.maker||a.name,"other"),p=provider(maker)
        const key=keyer(origin+"\u001f"+maker+"\u001f"+label)
        const ws=windows(a.windows,origin,now),b=balance(a.balance,a.currency)
        const session=origin==="status"?a.sessions:null
        if(!ws.length&&!b&&!session)return
        out.push({key:key,label:label,maker:maker,provider:p,groupKey:p==="other"?maker.toLowerCase():p,groupLabel:serviceName(p,maker),origin:origin,windows:ws,balance:b,balanceObserved:timestamp(a.observed_at??a.seen),sessions:session,seat:seatMap[key]||(origin==="local"?"panel":"bar")})
    }
    for(const a of (status||[]).slice(0,16))add(a,"status")
    for(const a of (exported||[]).slice(0,16))add(a,"export")
    for(const a of (local||[]).slice(0,16))add(a,"local")
    return out
}
function choose(ws,mode){
    if(!ws.length)return null
    if(mode==="first")return ws[0]
    // Prefer unspecialized periods to named model scopes; never invent missing metadata.
    let pool=ws.filter(w=>w.left!==null)
    if(!pool.length)pool=ws
    const general=pool.filter(w=>!w.label||/^(primary|secondary|session|week|weekly|monthly|overall|[57] (?:hours|days)|individual|daily)$/i.test(w.label))
    if(general.length)pool=general
    if(mode==="fullest")return pool.slice().sort((a,b)=>(a.left??101)-(b.left??101))[0]||null
    const known=pool.filter(w=>w.minutes!==null)
    if(!known.length)return null
    return known.slice().sort((a,b)=>mode==="session"?a.minutes-b.minutes:Math.abs(a.minutes-10080)-Math.abs(b.minutes-10080))[0]
}
function value(w,mode){return !w||w.left===null?null:mode==="used"?100-w.left:w.left}
function selected(plan,mode,both,show){
    const ws=both?[choose(plan.windows,"session"),choose(plan.windows,"week")]:[choose(plan.windows,mode)]
    return ws.filter((w,i)=>w&&ws.indexOf(w)===i).map(w=>({label:w.label,left:w.left,value:value(w,show),minutes:w.minutes}))
}
function barRows(plans,mode,both,show,form){
    const bar=plans.filter(p=>p.seat==="bar").map(p=>Object.assign({},p,{selected:selected(p,mode,both,show)})).filter(p=>p.selected.length||p.balance||p.windows.length)
    if(form==="rings"&&!both){
        const first=bar.filter(p=>p.selected.length).slice(0,3)
        const ring=first.length?[{key:"combined",label:"",provider:"other",selected:first.map(p=>Object.assign({},p.selected[0],{label:p.label+(p.selected[0].label?" · "+p.selected[0].label:"")})),balance:null}]:[]
        return ring.concat(bar.filter(p=>!p.selected.length&&p.balance))
    }
    return bar
}
function panel(plans,grouped){
    const visible=plans.filter(p=>p.seat!=="hidden")
    return grouped?visible.slice().sort((a,b)=>a.groupKey.localeCompare(b.groupKey)||a.label.localeCompare(b.label)):visible
}
