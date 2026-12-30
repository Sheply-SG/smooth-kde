.pragma library
// SPDX-License-Identifier: GPL-3.0-only
// QML in-process adaptation of Smooth 0.7.1 core/src/codes.rs. No I/O.
var HINTS=["code", "otp", "one-time", "one time", "passcode", "verification", "verify", "login", "log in", "sign in", "sign-in", "2fa", "kod", "kodu", "kodem", "hasło jednorazowe", "weryfik", "logowani", "autoryz", "uwierzyteln", "código", "codigo", "codice", "bestätigung", "bestatigung", "код", "kód", "doğrulama", "şifre", "sifre", "dogrulama", "parolanız", "parolaniz", "tek kullanımlık", "tek kullanimlik", "tek seferlik", "mã xác", "验证码", "校验码", "动态码", "确认码", "安全码", "登录码", "一次性密码", "驗證碼", "動態碼", "確認碼", "安全碼", "一次性密碼", "認証", "確認コード", "確認番号", "ワンタイム", "パスコード", "인증번호", "인증 번호", "인증코드", "인증 코드", "확인 코드"];
var PLAIN=["code", "verify", "kod", "kodu", "kodem", "código", "codigo", "codice", "код", "kód"];
var NAMES=["code", "otp", "kod", "código", "codigo", "codice", "код", "kód", "kodu", "kodunuz", "şifreniz", "sifreniz", "parolanız", "parolaniz", "mã xác minh", "mã xác thực", "码", "碼", "コード", "番号", "번호"];
var YOURS=["is your", "to twój", "to twoj", "ist dein", "ist ihr", "est votre", "est ton", "es tu", "es su", "è il tuo", "è il suo", "é o seu", "é o teu", "je váš"];
function small(t){return String(t).replace(/İ/g,"I").toLowerCase()}
function signIn(words){return HINTS.some(h=>PLAIN.indexOf(h)<0&&words.indexOf(h)>=0)}
function dig(s){return /^[0-9]+$/.test(s)}
function plausible(s){return (dig(s)&&s.length>=4&&s.length<=8)||(/^[A-Z0-9]{6,8}$/.test(s)&&/[0-9]/.test(s))}
function saidBefore(before,after){
    if(/^[-/:]/.test(after)||/^\.\d/.test(after))return false
    const b=small(before).replace(/\s+$/,"")
    return [":","："," is"," to","是","为","為","は"].some(s=>b.endsWith(s)&&NAMES.some(n=>b.slice(0,-s.length).replace(/\s+$/,"").endsWith(n)))
}
function saidAfter(after){
    const sentence=small(after).split(/[.,:;!?\n]/)[0]
    const prefix=YOURS.find(y=>sentence.startsWith(" "+y+" "))
    if(!prefix)return ""
    const words=sentence.slice(prefix.length+2).trim().split(/\s+/)
    const n=words.slice(0,4).findIndex(w=>NAMES.some(x=>w.endsWith(x)))
    return n<0?"":words.slice(0,Math.min(words.length,n+2)).join(" ")
}
function find(value){
    const t=String(value||"").slice(0,2000),chars=Array.from(t),low=small(t)
    const hits=HINTS.map(h=>low.indexOf(h)).filter(i=>i>=0)
    if(!hits.length)return ""
    const first=Math.min(...hits)
    let hint=0,len=0
    for(const c of chars){len+=small(c).length;if(len>first)break;hint++}
    const part=(a,b)=>chars.slice(a,b).join("")
    let tokens=[]
    for(let i=0;i<chars.length;){
        if(!/[A-Za-z0-9]/.test(chars[i])){i++;continue}
        const at=i;while(i<chars.length&&/[A-Za-z0-9]/.test(chars[i]))i++
        const money=(at>0&&"$€£#.,:/+@".includes(chars[at-1]))||(i<chars.length&&":/%@".includes(chars[i]))||(i+1<chars.length&&".,".includes(chars[i])&&dig(chars[i+1]))
        const bad=money&&!(at>0&&chars[at-1]===":"&&(at<2||!dig(chars[at-2])))
        tokens.push({at:at,t:part(at,i),bad:bad})
    }
    const sign=(a,b)=>b.at===a.at+a.t.length+1&&dig(a.t)&&dig(b.t)?chars[a.at+a.t.length]:null
    for(let i=2;i<tokens.length;i++){
        const a=tokens[i-2],b=tokens[i-1],c=tokens[i],s1=sign(a,b),s2=sign(b,c)
        const area=a.at>0&&chars[a.at-1]==="("&&[")",") "].includes(part(a.at+a.t.length,b.at))
        const phone=a.t.length===3&&b.t.length===3&&c.t.length===4&&dig(a.t)&&(area||[" ","-"].includes(s1))&&[" ","-"].includes(s2)
        if((s1!==null&&s1===s2)||phone){a.bad=b.bad=c.bad=true}
    }
    const candidates=[]
    for(let i=1;i<tokens.length;i++){
        const a=tokens[i-1],b=tokens[i]
        if(a.t.length===3&&b.t.length===3&&dig(a.t)&&dig(b.t)&&b.at===a.at+4&&!a.bad&&!b.bad)candidates.push({at:a.at,end:a.at+7,value:a.t+b.t})
    }
    for(const tok of tokens){
        const year=/^(19|20)[0-9]{2}$/.test(tok.t)&&!saidBefore(part(0,tok.at),part(tok.at+4))&&!saidAfter(part(tok.at+4))
        if(!tok.bad&&plausible(tok.t)&&!year)candidates.push({at:tok.at,end:tok.at+tok.t.length,value:tok.t})
    }
    const named=at=>{const words=small(part(0,at)).replace(/[ :：]+$/,"").split(/\s+/);const w=words[words.length-1]||"";return HINTS.some(h=>w.includes(h))}
    const sure=(at,end)=>{
        const before=part(0,at),after=part(end)
        const pieces=small(before).replace(/[ :：]+$/,"").split(/[.,:;!?\n。，；！？]/)
        const words=(pieces[pieces.length-1]||"").replace(/ (is|to)$/,"").trim().split(/\s+/)
        return ((named(at)||saidBefore(before,after))&&signIn(words.slice(-3).join(" ")))||signIn(saidAfter(after))
    }
    candidates.sort((a,b)=>{
        const aa=[sure(a.at,a.end)?0:1,a.value.length===6?0:1,named(a.at)?0:1,Math.abs(a.at-hint)]
        const bb=[sure(b.at,b.end)?0:1,b.value.length===6?0:1,named(b.at)?0:1,Math.abs(b.at-hint)]
        for(let i=0;i<aa.length;i++)if(aa[i]!==bb[i])return aa[i]-bb[i];return 0
    })
    return candidates.length?candidates[0].value:""
}
