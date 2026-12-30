// SPDX-License-Identifier: GPL-3.0-only
//! Explicit local catalog directories only: never provider credential or transcript discovery.
use crate::{apps,ai_status,feeds::{parse,V},json,lyric_lines};
use std::{fs::{self,File,OpenOptions},io::Read,os::{fd::AsRawFd,unix::fs::{OpenOptionsExt,MetadataExt}},path::{Path,PathBuf,Component}};
const SUFFIX:&str=".smooth-ai-export.json";
const PROVIDERS:&[&str]=&["codex","claude","t3","orca","copilot","opencode","gemini","antigravity","openai","mistral","deepseek","other","cursor","openrouter"];
fn fdpath(f:&File)->PathBuf{PathBuf::from(format!("/proc/self/fd/{}",f.as_raw_fd()))}
fn directory(token:&str)->Option<File>{
 let path=apps::unhex(token)?;let mut it=Path::new(&path).components();
 if path.len()>4096||it.next()!=Some(Component::RootDir){return None}
 let mut d=File::open("/").ok()?;
 for c in it{let Component::Normal(name)=c else{return None};d=OpenOptions::new().read(true).custom_flags(0x10000|0x20000|0x800).open(fdpath(&d).join(name)).ok()?;}
 if path=="/"{return None}Some(d)
}
fn names(d:&File,limit:usize)->Option<Vec<String>>{
 let mut out=Vec::new();for (i,e) in fs::read_dir(fdpath(d)).ok()?.enumerate(){if i>=limit{return None}let e=e.ok()?;if e.file_type().ok()?.is_file(){if let Ok(n)=e.file_name().into_string(){out.push(n)}}}out.sort();Some(out)
}
fn open(d:&File,name:&str,max:u64)->Option<File>{
 if name.is_empty()||name=="."||name==".."||name.contains('/')||name.len()>255{return None}
 let f=OpenOptions::new().read(true).custom_flags(0x20000|0x800).open(fdpath(d).join(name)).ok()?;let m=f.metadata().ok()?;if !m.is_file()||m.nlink()!=1||m.len()>max{return None}Some(f)
}
fn read(d:&File,name:&str,max:u64)->Option<String>{
 let f=open(d,name,max)?;let mut s=String::new();f.take(max+1).read_to_string(&mut s).ok()?;(s.len() as u64<=max).then_some(s)
}
fn id(s:&str)->String{s.as_bytes().iter().map(|b|format!("{b:02x}")).collect()}
fn ai_name(name:&str)->Option<(&str,&str,&str)>{
 let (stem,kind)=if let Some(v)=name.strip_suffix(SUFFIX){(v,"smooth_summary")}
 else if let Some(v)=name.strip_suffix(".smooth-codex-account.json"){(v,"codex_account")}
 else if let Some(v)=name.strip_suffix(".smooth-codex-limits.json"){(v,"codex_limits")}
 else if let Some(v)=name.strip_suffix(".smooth-claude-statusline.json"){(v,"claude_statusline")}
 else{return None};
 let (p,a)=stem.split_once("--")?;
 (PROVIDERS.contains(&p)&&!a.is_empty()&&a.len()<=24&&a.bytes().all(|b|b.is_ascii_lowercase()||b.is_ascii_digit()||b==b'-'||b==b'_')&&(kind=="smooth_summary"||kind.starts_with("codex_")&&p=="codex"||kind=="claude_statusline"&&p=="claude")).then_some((p,a,kind))
}
fn keys(v:&V,allowed:&[&str])->bool{matches!(v,V::Obj(o) if o.keys().all(|k|allowed.contains(&k.as_str())))}
// These are deliberate metadata projections of documented provider responses,
// not raw provider files. Unknown keys (including secret/session fields) reject.
fn observed(v:&V)->Option<i64>{
 let n=v.get("observed_at")?.num()?;let now=std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).ok()?.as_secs() as i64;
 (n.is_finite()&&n.fract()==0.&&n>0.&&n<=now as f64+60.).then_some(n as i64)
}
fn known_plan(p:&str)->bool{
 matches!(p,"free"|"go"|"plus"|"pro"|"prolite"|"promax"|"team"|"self_serve_business_prolite"|"self_serve_business_usage_based"|"business"|"ent26"|"hc_consumption"|"law"|"finserv"|"enterprise_cbp_automation"|"enterprise_cbp_usage_based"|"enterprise"|"edu"|"edu_plus"|"edu_pro"|"sci"|"sci_plus"|"unknown")
}
fn codex_profile(p:&str,a:&str,v:&V)->Option<String>{
 if !keys(v,&["schema","observed_at","account"])||v.get("schema")?.str()? != "smooth-codex-account-v1"{return None}
 let at=observed(v)?;let ac=v.get("account")?;
 let (mode,plan)=match ac{
 V::Null=>("unavailable",None),
 _=>{if !keys(ac,&["type","planType"]){return None}let mode=ac.get("type")?.str()?;match mode{
 "chatgpt"=>{let plan=ac.get("planType")?.str()?;if !known_plan(plan){return None}(mode,Some(plan))},
 "apiKey"|"amazonBedrock"|"gcp"=>{if ac.get("planType").is_some(){return None}(mode,None)},
 _=>return None}}
 };
 Some(format!(r#"{{"provider":{},"account_label":{},"mode":{},"plan":{},"observed_at":{at}}}"#,json::string(p),json::string(a),json::string(mode),plan.map(json::string).unwrap_or("null".into())))
}
fn native_limits(p:&str,a:&str,kind:&str,v:&V)->Option<String>{
 let at=observed(v)?;let (source,windows,used,minutes,reset)=match kind{
 "codex_limits"=>{if !keys(v,&["schema","observed_at","rateLimits"])||v.get("schema")?.str()? != "smooth-codex-limits-v1"{return None}let r=v.get("rateLimits")?;if !keys(r,&["limitId","primary","secondary"])||r.get("limitId").and_then(V::str)!=Some("codex"){return None}(r,[("primary","Primary",None),("secondary","Secondary",None)],"usedPercent",Some("windowDurationMins"),"resetsAt")},
 "claude_statusline"=>{if !keys(v,&["schema","observed_at","rate_limits"])||v.get("schema")?.str()? != "smooth-claude-statusline-v1"{return None}let r=v.get("rate_limits")?;if !keys(r,&["five_hour","seven_day"]){return None}(r,[("five_hour","5 hours",Some(300.)),("seven_day","7 days",Some(10080.))],"used_percentage",None,"resets_at")},
 _=>return None};
 let mut rows=Vec::new();
 for (key,label,default_duration) in windows{let Some(w)=source.get(key)else{continue};if matches!(w,V::Null){continue}
 let mut allowed=vec![used,reset];if let Some(k)=minutes{allowed.push(k)}if !keys(w,&allowed){return None}
 let n=w.get(used)?.num()?;if !(0.0..=100.0).contains(&n){return None}
 let len=match minutes.and_then(|k|w.get(k)){Some(V::Null)|None=>default_duration,Some(v)=>{let n=v.num()?;if !(1.0..=525600.).contains(&n)||n.fract()!=0.{return None}Some(n)}};
 let end=match w.get(reset){Some(V::Null)|None=>None,Some(v)=>{let n=v.num()?;if !(1.0..=253402300799.).contains(&n)||n.fract()!=0.{return None}Some(n)}};
 // No stale unknown-reset counters: show only fresh snapshots with known duration or reset.
 if end.is_none()&&len.is_none(){continue}
 rows.push(format!(r#"{{"label":{},"used_percent":{},"window_minutes":{},"resets_at":{}}}"#,json::string(label),n,len.map(|x|x.to_string()).unwrap_or("null".into()),end.map(|x|x.to_string()).unwrap_or("null".into())));
 }
 if rows.is_empty(){return None}
 let normalized=parse(&format!(r#"{{"schema":"smooth-ai-limits-v1","observed_at":{at},"windows":[{}]}}"#,rows.join(",")))?;
 ai_status::catalog_account(p,a,&normalized)
}
fn ai_row(d:&File,name:&str)->Option<String>{
 let (p,a,kind)=ai_name(name)?;let value=parse(&read(d,name,65536)?)?;
 if kind!="smooth_summary"{return native_limits(p,a,kind,&value)}
 if !keys(&value,&["schema","provider","account_label","observed_at","windows"])||value.get("schema")?.str()? != "smooth-ai-limits-v1"||value.get("provider")?.str()?!=p||value.get("account_label")?.str()?!=a{return None}
 let rows=value.get("windows")?.arr()?;if rows.is_empty()||rows.len()>16{return None}
 for r in rows{
  if !keys(r,&["label","used_percent","window_minutes","resets_at"]){return None}
  // Only short conventional period labels; never arbitrary provider/account text.
  if !matches!(r.get("label")?.str()?,"Primary"|"Secondary"|"Session"|"Weekly"|"Monthly"|"Daily"|"Overall"|"5 hours"|"7 days"|"24 hours"){return None}
  if !r.get("used_percent")?.num().is_some_and(|x|(0.0..=100.0).contains(&x)){return None}
 }
 ai_status::catalog_account(p,a,&value)
}
fn list(rows:Vec<String>,kind:&str)->String{format!(r#"{{"available":true,"{kind}":[{}]}}"#,rows.join(","))}
const FAIL:&str=r#"{"available":false}"#;
pub fn ai_discover(token:&str)->String{
 let Some(d)=directory(token)else{return FAIL.into()};let Some(ns)=names(&d,256)else{return FAIL.into()};let rows=ns.iter().filter_map(|n|{let(p,a,kind)=ai_name(n)?;Some(format!(r#"{{"id":{},"provider":{},"alias":{},"kind":{}}}"#,json::string(&id(n)),json::string(p),json::string(a),json::string(kind)))}).collect::<Vec<_>>();if rows.len()>64{return FAIL.into()}list(rows,"candidates")
}
pub fn ai_sample(token:&str,approved:&str)->String{
 let Some(d)=directory(token)else{return FAIL.into()};let ids=approved.split(',').collect::<std::collections::BTreeSet<_>>();if ids.len()>16||approved.len()>4096{return FAIL.into()}
 let mut accounts=std::collections::BTreeMap::new();let mut profiles=Vec::new();
 for i in ids{let Some(n)=apps::unhex(i)else{continue};if id(&n)!=i{continue}let Some((p,a,kind))=ai_name(&n)else{continue};
 if kind=="codex_account"{if let Some(row)=read(&d,&n,65536).and_then(|s|parse(&s)).and_then(|v|codex_profile(p,a,&v)){profiles.push(row)}}
 else if let Some(row)=ai_row(&d,&n){let key=(p.to_owned(),a.to_owned());if kind=="smooth_summary"||!accounts.contains_key(&key){accounts.insert(key,row);}}
 }
 let rows=accounts.into_values().collect::<Vec<_>>();if profiles.is_empty(){list(rows,"accounts")}else{format!(r#"{{"available":true,"accounts":[{}],"profiles":[{}]}}"#,rows.join(","),profiles.join(","))}

}
fn norm(s:&str)->String{s.split_whitespace().collect::<Vec<_>>().join(" ").to_lowercase()}
fn duration(s:&str)->Option<f64>{if s=="unknown"{return None}let v=s.parse::<f64>().ok()?;(v.is_finite()&&(0.0..=604800.).contains(&v)).then_some(v)}
fn lrc_match(s:&str,title:&str,artist:&str,len:Option<f64>)->bool{
 let(mut ti,mut ar,mut length)=(None,None,None);
 for l in s.lines().take(100){let l=l.trim().trim_start_matches('\u{feff}');let Some((tag,rest))=l.strip_prefix('[').and_then(|v|v.split_once(']'))else{continue};if !rest.trim().is_empty(){continue}
  let Some((k,v))=tag.split_once(':')else{continue};match k.to_ascii_lowercase().as_str(){
   "ti"=>{if ti.replace(norm(v)).is_some(){return false}},
   "ar"=>{if ar.replace(norm(v)).is_some(){return false}},
   "length"=>{let Some((m,s))=v.trim().split_once(':')else{return false};let (Ok(m),Ok(s))=(m.parse::<u32>(),s.parse::<f64>())else{return false};if !(0.0..60.0).contains(&s)||length.replace(m as f64*60.+s).is_some(){return false}},_=>{}
  }
 }
 ti.as_deref()==Some(title)&&ar.as_deref()==Some(artist)&&length.zip(len).is_none_or(|(a,b)|(a-b).abs()<=5.)
}
fn lrc_header(s:&str)->&str{if s.len()<8192{return s}let b=&s.as_bytes()[..8192];b.iter().rposition(|c|*c==b'\n').and_then(|i|s.get(..i+1)).unwrap_or("")}
fn metadata(d:&File,n:&str,title:&str,artist:&str,len:Option<f64>)->bool{
 if !n.to_ascii_lowercase().ends_with(".lrc"){return false}
 let Some(f)=open(d,n,128*1024)else{return false};let mut bytes=Vec::new();if f.take(8192).read_to_end(&mut bytes).is_err(){return false}
 // A truncated UTF-8/metadata line at the boundary is not considered.
 if bytes.len()==8192{if let Some(i)=bytes.iter().rposition(|b|*b==b'\n'){bytes.truncate(i+1)}else{return false}}
 std::str::from_utf8(&bytes).is_ok_and(|s|lrc_match(s,title,artist,len))
}
fn song(t:&str,a:&str,len:&str)->Option<(String,String,Option<f64>)>{
 let (t,a)=(norm(&apps::unhex(t)?),norm(&apps::unhex(a)?));if t.is_empty()||a.is_empty()||t.len()>512||a.len()>512{return None}let d=duration(len);if len!="unknown"&&d.is_none(){return None}Some((t,a,d))
}
pub fn lyric_discover(dir:&str,t:&str,a:&str,len:&str)->String{
 let Some(d)=directory(dir)else{return FAIL.into()};let Some((t,a,len))=song(t,a,len)else{return FAIL.into()};let Some(ns)=names(&d,512)else{return FAIL.into()};let mut rows=Vec::new();
 for n in ns{if metadata(&d,&n,&t,&a,len){rows.push(format!(r#"{{"id":{},"label":{}}}"#,json::string(&id(&n)),json::string(&n.chars().filter(|c|!c.is_control()&&!matches!(c,'\u{202a}'..='\u{202e}'|'\u{2066}'..='\u{2069}')).take(100).collect::<String>())));if rows.len()>16{return FAIL.into()}}}
 list(rows,"candidates")
}
pub fn lyric_load(dir:&str,i:&str,t:&str,a:&str,len:&str)->String{
 let Some(d)=directory(dir)else{return FAIL.into()};let Some((t,a,len))=song(t,a,len)else{return FAIL.into()};let Some(n)=apps::unhex(i)else{return FAIL.into()};if id(&n)!=i||!n.to_ascii_lowercase().ends_with(".lrc"){return FAIL.into()}
 let Some(s)=read(&d,&n,128*1024)else{return FAIL.into()};if !lrc_match(lrc_header(&s),&t,&a,len){return FAIL.into()}
 let lines=lyric_lines::parse(&s).into_iter().filter(|l|l.at<=604800.).take(1000).map(|l|format!(r#"{{"at":{},"text":{}}}"#,json::number(Some(l.at)),json::string(&l.text.chars().take(1000).collect::<String>()))).collect();list(lines,"lines")
}
#[cfg(test)]mod tests{
 use super::*;
 #[test]fn explicit_fixture_catalog(){
  let d=std::env::temp_dir().join(format!("smooth-catalog-{}",std::process::id()));fs::create_dir(&d).unwrap();
  let dir=id(d.to_str().unwrap());let n="codex--demo.smooth-ai-export.json";
  fs::write(d.join(n),r#"{"schema":"smooth-ai-limits-v1","provider":"codex","account_label":"demo","windows":[{"label":"Primary","used_percent":10}]}"#).unwrap();
  fs::write(d.join("claude--bad.smooth-ai-export.json"),r#"{"schema":"smooth-ai-limits-v1","provider":"claude","account_label":"bad","secret":"SECRET","windows":[{"label":"Primary","used_percent":10}]}"#).unwrap();
  std::os::unix::fs::symlink(d.join(n),d.join("codex--symlink.smooth-ai-export.json")).unwrap();
  let found=ai_discover(&dir);assert!(found.contains("demo")&&found.contains("bad")&&!found.contains("SECRET")&&!found.contains("symlink"));
  let out=ai_sample(&dir,&id(n));assert!(out.contains("90.00")&&!out.contains("SECRET")&&!out.contains("bad"));assert_eq!(ai_sample(&dir,&id("claude--bad.smooth-ai-export.json")),r#"{"available":true,"accounts":[]}"#);
  fs::write(d.join("fixture.lrc"),"[ar: Sample Artist]\n[ti: Test Song]\n[length:01:00]\n[00:02.00] synthetic fixture words").unwrap();
  fs::write(d.join("other.lrc"),"[ar: Other]\n[ti:Test Song]\n[00:02] not selected").unwrap();
  let t=id("test song");let a=id("sample artist");let found=lyric_discover(&dir,&t,&a,"60");assert!(found.contains("fixture.lrc")&&!found.contains("synthetic")&&!found.contains("other.lrc"));assert!(!lyric_discover(&dir,&t,&a,"90").contains("fixture.lrc"));
  assert!(lyric_load(&dir,&id("fixture.lrc"),&t,&a,"60").contains("synthetic fixture words"));assert!(!lyric_load(&dir,&id("other.lrc"),&t,&a,"60").contains("not selected"));
  let now=std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).unwrap().as_secs();let end=now+3600;
  let c="codex--work.smooth-codex-account.json";let r="codex--work.smooth-codex-limits.json";let l="claude--work.smooth-claude-statusline.json";
  fs::write(d.join(c),format!(r#"{{"schema":"smooth-codex-account-v1","observed_at":{now},"account":{{"type":"chatgpt","planType":"plus"}}}}"#)).unwrap();
  fs::write(d.join(r),format!(r#"{{"schema":"smooth-codex-limits-v1","observed_at":{now},"rateLimits":{{"limitId":"codex","primary":{{"usedPercent":20,"windowDurationMins":300,"resetsAt":{end}}}}}}}"#)).unwrap();
  fs::write(d.join(l),format!(r#"{{"schema":"smooth-claude-statusline-v1","observed_at":{now},"rate_limits":{{"five_hour":{{"used_percentage":25,"resets_at":{end}}}}}}}"#)).unwrap();
  let candidates=ai_discover(&dir);assert!(candidates.contains("codex_account")&&candidates.contains("codex_limits")&&candidates.contains("claude_statusline")&&!candidates.contains("plus"));
  let profile=ai_sample(&dir,&id(c));assert!(profile.contains(r#""plan":"plus""#)&&!profile.contains("remaining_percent"));
  let usage=ai_sample(&dir,&format!("{},{}",id(r),id(l)));assert!(usage.contains("80.00")&&usage.contains("75.00")&&!usage.contains("plus"));
  fs::write(d.join(c),format!(r#"{{"schema":"smooth-codex-account-v1","observed_at":{now},"account":{{"type":"chatgpt","planType":"plus","email":"SECRET"}}}}"#)).unwrap();
  assert_eq!(ai_sample(&dir,&id(c)),r#"{"available":true,"accounts":[]}"#);
  fs::write(d.join(l),format!(r#"{{"schema":"smooth-claude-statusline-v1","observed_at":{now},"rate_limits":{{"five_hour":{{"used_percentage":25,"resets_at":{end}}}}},"transcript_path":"SECRET"}}"#)).unwrap();
  assert_eq!(ai_sample(&dir,&id(l)),r#"{"available":true,"accounts":[]}"#);
  fs::remove_dir_all(d).unwrap();
 }
}
