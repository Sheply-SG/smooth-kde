// SPDX-License-Identifier: GPL-3.0-only
//! Opt-in, metadata-only quota and session status snapshots. Upstream Smooth 0.7.1:
//! crates/core/src/usage.rs, usage/asked.rs, agents.rs. No discovery, API, CLI or transcript access.
use crate::{feeds::{parse,V},date::Date,json};
use std::{fs::OpenOptions,os::unix::fs::OpenOptionsExt,io::Read,path::Path,time::{SystemTime,UNIX_EPOCH}};
const MAX:usize=1024*1024;
fn read(path:&Path)->Option<V>{
 if !path.is_absolute()||!std::fs::symlink_metadata(path).ok()?.is_file(){return None}
 // Linux O_NOFOLLOW|O_NONBLOCK; reject symlink replacement and non-regular files.
 let f=OpenOptions::new().read(true).custom_flags(0x20000|0x800).open(path).ok()?;
 let m=f.metadata().ok()?;if !m.is_file()||m.len()>MAX as u64{return None}
 let mut bytes=Vec::new();f.take((MAX+1)as u64).read_to_end(&mut bytes).ok()?;if bytes.len()>MAX{return None}
 parse(std::str::from_utf8(&bytes).ok()?)
}
fn field<'a>(v:&'a V,k:&str)->Option<&'a str>{v.get(k)?.str()}
fn label(v:&str)->Option<&str>{(!v.is_empty()&&v.chars().count()<=64&&v.chars().all(|c|c.is_alphanumeric()||matches!(c,' '|'-'|'_'|'.'|':'|'(' | ')'))).then_some(v)}
fn n(v:Option<&V>)->Option<f64>{let v=v?;v.num().or_else(||v.str().filter(|s|s.len()<=40)?.parse().ok()).filter(|n|n.is_finite()&&*n>=0.0)}
fn percent(v:Option<&V>)->Option<f64>{n(v).filter(|n|*n<=100.0)}
fn timestamp(v:Option<&V>)->Option<i64>{
 let v=v?;
 if let Some(t)=n(Some(v)){let t=if t>=1e11{t/1000.0}else{t};return (t<=253402300799.0).then_some(t as i64)}
 let s=v.str()?;if s.len()>40||s.len()<20{return None}
 let d=Date::parse(s.get(..10)?)?;if d.key()!=s.get(..10)?||!(1970..=9999).contains(&d.y)||s.get(10..11)?!="T"{return None}
 let h=s.get(11..13)?.parse::<i64>().ok()?;let m=s.get(14..16)?.parse::<i64>().ok()?;let sec=s.get(17..19)?.parse::<i64>().ok()?;
 if s.get(13..14)?!=":"||s.get(16..17)?!=":"||!(0..24).contains(&h)||!(0..60).contains(&m)||!(0..60).contains(&sec){return None}
 let mut tail=s.get(19..)?;if let Some(fr)=tail.strip_prefix('.') {let len=fr.bytes().take_while(|c|c.is_ascii_digit()).count();if len==0{return None}tail=fr.get(len..)?}
 let offset=if tail=="Z"{0}else if tail.len()==6&&matches!(tail.as_bytes()[0],b'+'|b'-')&&tail.get(3..4)?==":"{
 let h=tail.get(1..3)?.parse::<i64>().ok()?;let m=tail.get(4..6)?.parse::<i64>().ok()?;if !(0..24).contains(&h)||!(0..60).contains(&m){return None}let v=h*3600+m*60;if tail.starts_with('-'){-v}else{v}}else{return None};
 let t=d.at(h*60+m)+sec-offset;(t>=0).then_some(t)
}
#[derive(Debug)]struct Window{label:String,used:f64,minutes:Option<f64>,reset:Option<i64>,seen:Option<i64>}
fn window(label:&str,used:Option<f64>,minutes:Option<f64>,reset:Option<i64>)->Option<Window>{
 Some(Window{label:label.to_owned(),used:used?,minutes:minutes.filter(|x|*x>=1.0&&*x<=525600.0),reset,seen:None})
}
fn extract(format:&str,v:&V)->Option<(Option<i64>,Vec<Window>)>{
 let mut seen=timestamp(v.get("observed_at"));let mut w=Vec::new();
 match format{
  "smooth_summary_v1"=>{
   if field(v,"schema")!=Some("smooth-ai-limits-v1"){return None}
   for (i,r) in v.get("windows")?.arr()?.iter().take(32).enumerate(){
    // Only the explicit sanitized summary's short labels, never account IDs or paths.
    let l=field(r,"label").and_then(label).map(str::to_owned).unwrap_or_else(||format!("Window {}",i+1));
    w.extend(window(&l,percent(r.get("used_percent")),n(r.get("window_minutes")),timestamp(r.get("resets_at"))));
   }
  },
  "codex_rate_limits"=>{
   let l=v.get("rateLimitsByLimitId").and_then(|b|b.get("codex")).or_else(||v.get("rateLimits"))?;
   if field(l,"limitId").is_some_and(|x|!x.is_empty()&&x!="codex"){return None}
   for (key,name,len) in [("primary","Primary",300.0),("secondary","Secondary",10080.0)]{if let Some(r)=l.get(key){w.extend(window(name,percent(r.get("usedPercent")),n(r.get("windowDurationMins")).or(Some(len)),timestamp(r.get("resetsAt"))));}}
   if let Some(r)=l.get("individualLimit"){if let(Some(u),Some(max))=(n(r.get("used")),n(r.get("limit"))){if max>0.0&&u<=max{w.extend(window("Individual",Some(100.0*u/max),None,timestamp(r.get("resetsAt"))));}}}
  },
  "codex_event_metadata"=>{
   // Explicit projection of the native token_count metadata, not transcript JSONL.
   if field(v,"type")!=Some("event_msg"){return None}
   let p=v.get("payload")?;
   if field(p,"type")!=Some("token_count"){return None}
   let l=p.get("rate_limits")?;
   if field(l,"limit_id").is_some_and(|x|!x.is_empty()&&x!="codex"){return None}
   seen=timestamp(v.get("timestamp")).or(seen);
   for (key,name,len) in [("primary","Primary",300.0),("secondary","Secondary",10080.0)]{if let Some(r)=l.get(key){
    let reset=timestamp(r.get("resets_at").or_else(||r.get("resetsAt")).or_else(||r.get("reset_at"))).or_else(||Some(seen?+n(r.get("resets_in_seconds")).filter(|x|*x<=31536000.0)? as i64));
    w.extend(window(name,percent(r.get("used_percent").or_else(||r.get("usedPercent"))),n(r.get("window_minutes")).or(Some(len)),reset));
   }}
  },
  "claude_usage_report"=>{
   let l=v.get("usage_report")?.get("rate_limits")?;
   for (i,r) in l.get("limits").and_then(V::arr).unwrap_or(&[]).iter().take(32).enumerate(){
    let (base,len)=match field(r,"group"){Some("session")=>("Session",300.0),Some("weekly")=>("Weekly",10080.0),Some("monthly")=>("Monthly",43200.0),_=>continue};
    let name=if let Some(sc)=r.get("scope").filter(|x|!matches!(x,V::Null)){
     if sc.get("model").and_then(|x|field(x,"display_name")).is_none()&&sc.get("surface").and_then(|x|field(x,"display_name")).is_none(){continue}
     format!("{base} scoped {}",i+1)
    }else{base.into()};
    w.extend(window(&name,percent(r.get("percent")),Some(len),timestamp(r.get("resets_at"))));
   }
   if w.is_empty(){if let Some(r)=l.get("extra_usage"){if r.get("is_enabled").and_then(V::boolean)==Some(true){
    let used=n(r.get("monthly_limit")).filter(|x|*x>0.0).and_then(|max|Some(n(r.get("used_credits"))?/max*100.0)).or_else(||n(r.get("utilization"))).filter(|x|*x<=100.0);
    w.extend(window("Monthly allowance",used,Some(43200.0),None));
   }}}
  },
  "claude_app_usage"=>{
   let (at,u)=v.get("samples")?.arr()?.iter().filter_map(|s|Some(((n(s.get("t"))?/1000.0)as i64,s.get("u")?))).max_by_key(|x|x.0)?;
   seen=Some(at);
   // No reset known: never fabricate a reset or estimate pace.
   for(key,name,len)in[("fh","5 hours",300.0),("sd","7 days",10080.0)]{w.extend(window(name,percent(u.get(key)),Some(len),None))}
  },
  "claude_status"=>{
   let l=v.get("rate_limits")?;
   for (key,name,len) in [("five_hour","5 hours",300.0),("seven_day","7 days",10080.0)]{if let Some(r)=l.get(key){w.extend(window(name,percent(r.get("used_percentage")),Some(len),timestamp(r.get("resets_at"))));}}
  },
  "t3_usage_cache"=>{
   if v.get("enabled").and_then(V::boolean)==Some(false){return None}
   let l=v.get("usageLimits")?;seen=timestamp(l.get("checkedAt")).or(seen);
   for (i,r) in l.get("windows")?.arr()?.iter().take(32).enumerate(){
    // Keep only standard period names, not arbitrary provider model/account strings.
    let name=match field(r,"label"){Some("Session")=>"Session".to_owned(),Some("Weekly")=>"Weekly".to_owned(),Some("Monthly")=>"Monthly".to_owned(),Some("Overall")=>"Overall".to_owned(),_=>format!("Window {}",i+1)};
    w.extend(window(&name,percent(r.get("usedPercent")),n(r.get("windowDurationMins")),timestamp(r.get("resetsAt"))));
   }
  },
  _=>return None
 }
 (!w.is_empty()).then_some((seen,w))
}
fn ts(v:Option<i64>)->String{v.map(|n|n.to_string()).unwrap_or("null".into())}
fn val(v:Option<f64>)->String{v.map(|n|format!("{n:.2}")).unwrap_or("null".into())}
fn pace(w:&Window,observed:Option<i64>,now:i64)->Option<(f64,f64,Option<i64>)>{
 let seen=observed?;let end=w.reset?;let duration=w.minutes?*60.0;
 let elapsed=duration-(end-seen)as f64;
 if seen>now||now>=end||now-seen>(duration/4.0).min(3600.0)as i64||elapsed<300.0||elapsed<duration*0.05||elapsed>=duration||w.used<=1.0{return None}
 let hourly=w.used*3600.0/elapsed;
 // Linear extrapolation conditional on continuing observed average usage.
 let expected=w.used*duration/elapsed;
 let exhaust=seen+((100.0-w.used)*elapsed/w.used)as i64;
 Some((hourly,expected,(exhaust<end).then_some(exhaust)))
}
fn render(w:&Window,observed:Option<i64>,now:i64)->String{
 let seen=w.seen.or(observed);
 let expired=w.reset.is_some_and(|x|x<=now)||w.reset.is_none()&&seen.zip(w.minutes).is_some_and(|(at,len)|now>=at+(len*60.0)as i64);
 let p=pace(w,w.seen.or(observed),now);
 // Expired snapshots do not establish that the account actually reset.
 format!(r#"{{"label":{},"remaining_percent":{},"resets_at":{},"window_minutes":{},"expired_snapshot":{},"usage_percent_per_hour":{},"projected_used_percent_at_reset":{},"estimated_exhaustion_at":{},"observed_at":{}}}"#,
  json::string(&w.label),val((!expired).then_some(100.0-w.used)),ts(w.reset),val(w.minutes),expired,
  val(p.map(|x|x.0)),val(p.map(|x|x.1)),ts(p.and_then(|x|x.2)),ts(w.seen.or(observed)))
}
#[derive(Default,Debug,PartialEq,Eq)]struct Counts{done:usize,waiting:usize,working:usize,failed:usize,idle:usize,unknown:usize}
fn count_status(v:&V)->Option<(i64,Counts)>{
 if field(v,"schema")!=Some("smooth-agent-status-v1"){return None}
 let observed=timestamp(v.get("observed_at"))?;
 let rows=v.get("sessions")?.arr()?;if rows.len()>512{return None}
 let mut c=Counts::default();for r in rows{
  // Exporter must intentionally publish normalized state; do not infer from conversation contents.
  match field(r,"status"){Some("done")=>c.done+=1,Some("waiting")=>c.waiting+=1,Some("working")=>c.working+=1,Some("failed")=>c.failed+=1,Some("idle")=>c.idle+=1,_=>c.unknown+=1}
 }Some((observed,c))
}
// Only explicitly projected completion transitions, never inferred from aggregate counts.
fn completion_token(parts:&[&str])->String{
 use std::hash::{Hash,Hasher};
 let mut h=std::collections::hash_map::DefaultHasher::new();parts.hash(&mut h);format!("{:016x}",h.finish())
}
fn completion_source(v:&V,now:i64,provider:&str,label:&str,path:&Path)->Option<String>{
 if field(v,"schema")!=Some("smooth-agent-status-v1"){return None}
 let at=timestamp(v.get("observed_at"))?;
 if at>now||now-at>120{return None}
 let events=v.get("completion_events")?.arr()?;
 if events.len()>64{return None}
 let source=completion_token(&[provider,label,path.to_str()?]);
 let mut ids=std::collections::BTreeSet::new();
 let mut out=Vec::new();
 for row in events{
  let id=field(row,"id")?;
  if id.len()<8||id.len()>64||!id.bytes().all(|b|b.is_ascii_alphanumeric()||b==b'-'||b==b'_')||!ids.insert(id){return None}
  let status=field(row,"status").filter(|s|matches!(*s,"done"|"failed"))?;
  let event_at=timestamp(row.get("at"))?;
  if event_at>at{return None}
  if at-event_at>120{continue}
  out.push(format!(r#"{{"token":{},"status":{},"at":{event_at}}}"#,json::string(&completion_token(&[&source,id])),json::string(status)));
 }
 Some(format!(r#"{{"source":{},"observed_at":{at},"events":[{}]}}"#,json::string(&source),out.join(",")))
}
fn status_json(status:Option<(i64,Counts)>,now:i64)->String{
 match status{Some((at,c))if at<=now+30=>format!(r#"{{"available":true,"observed_at":{at},"stale":{},"done":{},"waiting":{},"working":{},"failed":{},"idle":{},"unknown":{}}}"#,now-at>300,c.done,c.waiting,c.working,c.failed,c.idle,c.unknown),_=>r#"{"available":false,"reason":"no_supported_status_export"}"#.into()}
}
fn path<'a>(r:&'a V,k:&str)->Option<&'a Path>{field(r,k).filter(|s|s.len()<=4096).map(Path::new).filter(|p|p.is_absolute())}
fn provider(p:&str)->bool{matches!(p,"codex"|"claude"|"t3"|"opencode"|"copilot"|"gemini"|"antigravity"|"other")}
fn sample_at(config:&Path,now:i64)->String{
 let Some(v)=read(config)else{return r#"{"available":false,"reason":"not_configured","accounts":[]}"#.into()};
 if v.get("enabled").and_then(V::boolean)!=Some(true){return r#"{"available":false,"reason":"disabled","accounts":[]}"#.into()}
 let Some(accounts)=v.get("accounts").and_then(V::arr)else{return r#"{"available":false,"reason":"invalid_config","accounts":[]}"#.into()};
 let mut out=Vec::new();let mut completions=Vec::new();
 for r in accounts.iter().take(16){
  let Some(p)=field(r,"provider").filter(|p|provider(p))else{continue};
  let Some(name)=field(r,"account_label").and_then(label)else{continue};
  // Format must be explicitly selected; only status/summary exports, never raw session logs.
  let f=field(r,"limits_format").unwrap_or("");
  let matching=matches!((p,f),(_,"smooth_summary_v1")|("codex","codex_rate_limits"|"codex_event_metadata")|("claude","claude_status"|"claude_usage_report"|"claude_app_usage")|("t3","t3_usage_cache"));
  let mut balance=None;
  let limits=if f=="orca_history"{path(r,"limits_export").and_then(read).and_then(|v|orca(p,&v))}else if matching{
   path(r,"limits_export").and_then(read).and_then(|v|{
    // Existing selected sanitized provider-neutral export only; no new file or provider.
    if f=="smooth_summary_v1"&&field(&v,"schema")==Some("smooth-ai-limits-v1"){
     balance=crate::quota_balance::render(&v);
     extract(f,&v).or_else(||balance.as_ref().map(|_|(timestamp(v.get("observed_at")),Vec::new())))
    }else{extract(f,&v)}
   })
  }else{None};
  let status_path=path(r,"status_export");
  let normalized=if field(r,"status_format")==Some("smooth_agent_status_v1"){status_path.and_then(read)}else{None};
  if r.get("completion_pill").and_then(V::boolean)==Some(true){
   if let Some(source)=normalized.as_ref().and_then(|v|status_path.and_then(|path|completion_source(v,now,p,name,path))){completions.push(source)}
  }
  let s=match (p,field(r,"status_format")){
   (_,Some("smooth_agent_status_v1"))=>normalized.as_ref().and_then(count_status),
   ("t3",Some("t3_projection_metadata"))=>path(r,"status_export").and_then(read).and_then(|v|projection(&v,false)),
   ("opencode",Some("opencode_v2_metadata"))=>path(r,"status_export").and_then(read).and_then(|v|projection(&v,true)),
   ("copilot",Some("copilot_event_metadata"))=>path(r,"status_export").and_then(read).and_then(|v|copilot(&v)),
   _=>None};
  let (seen,window_json,avail)=match limits{Some((seen,w))=>(seen,w.iter().map(|w|render(w,seen,now)).collect::<Vec<_>>().join(","),true),None=>(None,String::new(),false)};
  out.push(format!(r#"{{"provider":{},"account_label":{},"limits_available":{},"observed_at":{},"windows":[{}],"balance":{},"sessions":{}}}"#,json::string(p),json::string(name),avail,ts(seen),window_json,balance.as_deref().unwrap_or("null"),status_json(s,now)));
 }
 format!(r#"{{"available":true,"source":"explicit_local_exports","accounts":[{}],"completion_sources":[{}]}}"#,out.join(","),completions.join(","))
}
pub(crate) fn catalog_account(provider:&str,alias:&str,value:&V)->Option<String>{
 let now=SystemTime::now().duration_since(UNIX_EPOCH).ok()?.as_secs() as i64;
 let (seen,w)=extract("smooth_summary_v1",value)?;
 let windows=w.iter().map(|w|render(w,seen,now)).collect::<Vec<_>>().join(",");
 Some(format!(r#"{{"provider":{},"account_label":{},"limits_available":true,"observed_at":{},"windows":[{}],"balance":null,"sessions":{{"available":false}}}}"#,json::string(provider),json::string(alias),ts(seen),windows))
}
pub fn sample(config:&Path)->String{sample_at(config,SystemTime::now().duration_since(UNIX_EPOCH).map(|d|d.as_secs()as i64).unwrap_or(0))}
#[cfg(test)]mod tests{use super::*;
 #[test]fn explicit_completion_metadata(){
 let v=parse(r#"{"schema":"smooth-agent-status-v1","observed_at":100,"sessions":[],"completion_events":[{"id":"opaque_0001","at":99,"status":"done","text":"SECRET"},{"id":"opaque_0002","at":100,"status":"failed"}]}"#).unwrap();
 let out=completion_source(&v,110,"other","test",Path::new("/synthetic/export.json")).unwrap();
 assert!(out.contains("done")&&out.contains("failed"));assert!(!out.contains("opaque_")&&!out.contains("SECRET")&&!out.contains("/synthetic"));
 assert!(completion_source(&v,221,"other","test",Path::new("/synthetic/export.json")).is_none());
 let duplicate=parse(r#"{"schema":"smooth-agent-status-v1","observed_at":100,"completion_events":[{"id":"opaque_0001","at":99,"status":"done"},{"id":"opaque_0001","at":100,"status":"failed"}]}"#).unwrap();
 assert!(completion_source(&duplicate,110,"other","test",Path::new("/synthetic/export.json")).is_none());
 }
 #[test]fn forecasts_without_assuming_reset(){
  let w=Window{label:"Primary".into(),used:50.0,minutes:Some(300.0),reset:Some(20000),seen:None};
  let p=pace(&w,Some(6500),6500).unwrap();assert_eq!(p,(40.0,200.0,Some(11000)));
  assert!(pace(&w,Some(2100),2100).is_none());
  assert!(pace(&w,Some(6500),16000).is_none());
  assert!(render(&w,Some(6500),20001).contains(r#""remaining_percent":null"#));
 }
 #[test]fn format_specific_and_redacted(){
  let v=parse(r#"{"observed_at":6500,"rateLimits":{"limitId":"codex","primary":{"usedPercent":50,"resetsAt":20000}},"token":"SECRET"}"#).unwrap();
  let (seen,w)=extract("codex_rate_limits",&v).unwrap();assert_eq!(seen,Some(6500));assert_eq!(w.len(),1);assert!(!render(&w[0],seen,6500).contains("SECRET"));
  assert!(extract("claude_status",&v).is_none());
  let v=parse(r#"{"usageLimits":{"checkedAt":"1970-01-01T04:30:00+02:00","windows":[{"label":"private model","usedPercent":54,"windowDurationMins":300}]}}"#).unwrap();
  let (seen,w)=extract("t3_usage_cache",&v).unwrap();assert_eq!(seen,Some(9000));assert_eq!(w[0].label,"Window 1");
 }
 #[test]fn statuses_are_explicit_and_no_text(){
  let v=parse(r#"{"schema":"smooth-agent-status-v1","observed_at":100,"sessions":[{"status":"done","name":"SECRET"},{"status":"waiting","prompt":"SECRET"},{"status":"running"}]}"#).unwrap();
  let (at,c)=count_status(&v).unwrap();assert_eq!((at,c.done,c.waiting,c.unknown),(100,1,1,1));
  assert!(!status_json(Some((at,c)),120).contains("SECRET"));
  assert!(count_status(&parse(r#"{"sessions":[{"status":"done"}]}"#).unwrap()).is_none());
 }
 #[test]fn timestamps(){assert_eq!(timestamp(Some(&V::Str("1970-01-01T01:00:00+01:00".into()))),Some(0));assert!(timestamp(Some(&V::Str("2025-02-29T00:00:00Z".into()))).is_none());}
 #[test]fn explicit_only(){
  use std::{fs,time::SystemTime};
  let dir=std::env::temp_dir().join(format!("smooth-ai-synthetic-{}-{}",std::process::id(),SystemTime::now().duration_since(UNIX_EPOCH).unwrap().as_nanos()));fs::create_dir(&dir).unwrap();
  let cfg=dir.join("config.json");let export=dir.join("export.json");let session=dir.join("session.json");let symlink=dir.join("link.json");
  fs::write(&export,r#"{"schema":"smooth-ai-limits-v1","windows":[{"label":"Daily","used_percent":10}]}"#).unwrap();fs::write(&session,r#"{"schema":"smooth-agent-status-v1","observed_at":100,"sessions":[{"status":"waiting"}]}"#).unwrap();
  std::os::unix::fs::symlink(&export,&symlink).unwrap();assert!(read(&symlink).is_none());
  let c=|enabled|format!(r#"{{"enabled":{enabled},"accounts":[{{"provider":"other","account_label":"Work","limits_format":"smooth_summary_v1","limits_export":{},"status_format":"smooth_agent_status_v1","status_export":{}}}]}}"#,json::string(export.to_str().unwrap()),json::string(session.to_str().unwrap()));
  fs::write(&cfg,c(false)).unwrap();assert!(sample_at(&cfg,120).contains("disabled"));fs::write(&cfg,c(true)).unwrap();let out=sample_at(&cfg,120);assert!(out.contains(r#""remaining_percent":90.00"#));assert!(out.contains(r#""waiting":1"#));assert!(!out.contains(dir.to_str().unwrap()));fs::remove_dir_all(dir).unwrap();
 }
}

// Orca's native usage history. Internal keys are used only to select the newest
// account per provider exactly like upstream, never exposed in JSON or labels.
fn orca(provider:&str,v:&V)->Option<(Option<i64>,Vec<Window>)>{
 let V::Obj(series)=v.get("series")? else{return None};
 if series.len()>512{return None}
 let mut all=Vec::new();
 for(key,r)in series{
  let parts=key.split('|').collect::<Vec<_>>();if parts.len()!=4||parts[1]!=provider{continue}
  let Some(points)=r.get("points").and_then(V::arr)else{continue};
  let Some((at,used,reset))=points.iter().filter_map(|p|{let a=p.arr()?;Some((timestamp(a.first())?,percent(a.get(1))?,timestamp(a.get(2))))}).max_by_key(|x|x.0)else{continue};
  let name=parts[3].to_ascii_lowercase();
  let (base,usual)= [("weekly","Weekly",10080.0),("sevenday","Weekly",10080.0),("seven_day","Weekly",10080.0),("7d","Weekly",10080.0),("secondary","Weekly",10080.0),("fivehour","Session",300.0),("five_hour","Session",300.0),("5h","Session",300.0),("session","Session",300.0),("primary","Session",300.0),("daily","Daily",1440.0),("monthly","Monthly",43200.0),("overall","Overall",0.0)].iter().find_map(|(suffix,label,len)|name.strip_suffix(suffix).map(|p|((p.is_empty(),*label),*len))).unwrap_or(((false,"Window"),0.0));
  let tag=if base.0{base.1.to_owned()}else{format!("{} scoped",base.1)};
  let Some(mut w)=window(&tag,Some(used),n(r.get("windowMinutes")).or(Some(usual)),reset)else{continue};w.seen=Some(at);
  all.push((parts[0],parts[2],at,w));
 }
 let newest=all.iter().max_by_key(|(h,a,t,_)|(*t,*h,*a))?;
 let(h,a,at)=(newest.0,newest.1,newest.2);
 let mut w=all.into_iter().filter(|(x,y,_,_)|*x==h&&*y==a).map(|(_,_,_,w)|w).take(32).collect::<Vec<_>>();
 w.sort_by_key(|x|((x.minutes.unwrap_or(1e9)as i64),x.label.clone()));
 // Without exposing scope names, disambiguate generic/scoped display labels by ordinal.
 let mut used=std::collections::BTreeMap::new();for x in &mut w{let n=used.entry(x.label.clone()).or_insert(0);*n+=1;if *n>1{x.label=format!("{} {}",x.label,*n)}}
 (!w.is_empty()).then_some((Some(at),w))
}
#[derive(Clone,Copy,Debug,PartialEq,Eq)]enum Phase{Done,Waiting,Working,Failed,Idle,Unknown}
fn increment(c:&mut Counts,p:Phase){match p{Phase::Done=>c.done+=1,Phase::Waiting=>c.waiting+=1,Phase::Working=>c.working+=1,Phase::Failed=>c.failed+=1,Phase::Idle=>c.idle+=1,Phase::Unknown=>c.unknown+=1}}
fn flag(v:&V,k:&str)->Option<bool>{v.get(k)?.boolean()}
fn allowed(v:&V,keys:&[&str])->bool{matches!(v,V::Obj(m)if m.keys().all(|k|keys.contains(&k.as_str())))}
fn safe_id<'a>(v:&'a V,k:&str)->Option<&'a str>{field(v,k).filter(|s|!s.is_empty()&&s.len()<=256&&!s.chars().any(|c|c.is_control()))}
fn t3_phase(r:&V)->Phase{
 if let Some(req)=field(r,"request"){if req!="auth_refresh"&&!req.is_empty(){return Phase::Waiting}}
 let tasks=r.get("background").and_then(V::arr).unwrap_or(&[]);
 if tasks.iter().any(|t|flag(t,"needsUserAction")==Some(true)){return Phase::Waiting}
 let more=flag(r,"queued")==Some(true)||tasks.iter().any(|t|flag(t,"awaited")==Some(true)||matches!(field(t,"kind"),Some("subagent"|"background_task")));
 match field(r,"status"){Some("preparing"|"starting"|"running"|"waiting")=>Phase::Working,Some("completed")if more=>Phase::Working,Some("completed")=>Phase::Done,Some("failed")=>Phase::Failed,Some("interrupted"|"cancelled"|"")=>Phase::Idle,_=>Phase::Unknown}
}
fn opencode_phase(r:&V,at:i64)->Option<Phase>{
 // Native session_v2 timestamp fields are milliseconds; export them explicitly.
 let updated=(n(r.get("time_updated"))?/1000.0)as i64;if updated>at+30||at-updated>=172800||r.get("time_archived").is_some_and(|v|!matches!(v,V::Null)){return None}
 let busy=n(r.get("time_busy")).unwrap_or(0.0)>n(r.get("time_idle")).unwrap_or(0.0)&&at-updated<43200;
 Some(if busy&&flag(r,"question_running")==Some(true){Phase::Waiting}else if busy{Phase::Working}else{match field(r,"idle_outcome"){Some("succeeded")=>Phase::Done,Some("failed")=>Phase::Failed,Some("interrupted"|"")|None=>Phase::Idle,_=>Phase::Unknown}})
}
fn projection(v:&V,open:bool)->Option<(i64,Counts)>{
 let expected=if open{"smooth-opencode-v2-metadata-v1"}else{"smooth-t3-projection-metadata-v1"};
 if field(v,"schema")!=Some(expected)||!allowed(v,&["schema","observed_at","rows"]){return None}
 let at=timestamp(v.get("observed_at"))?;let rows=v.get("rows")?.arr()?;if rows.len()>512{return None}
 let mut phases=std::collections::BTreeMap::new();
 for r in rows{
  let keys:&[&str]=if open{&["id","parent_id","time_updated","time_archived","time_busy","time_idle","idle_outcome","question_running"]}else{&["id","parent_id","status","request","queued","background"]};
  if !allowed(r,keys){return None}
  if !open&&r.get("background").is_some_and(|x|x.arr().map_or(true,|a|a.iter().any(|t|!allowed(t,&["needsUserAction","awaited","kind"])))){return None}
  let id=safe_id(r,"id")?;let parent=safe_id(r,"parent_id");
  let phase=if open{let Some(p)=opencode_phase(r,at)else{continue};p}else{t3_phase(r)};
  if phases.insert(id,(parent,phase)).is_some(){return None}
 }
 let mut roots=std::collections::BTreeMap::new();
 for (id,(parent,phase)) in &phases{if parent.is_none(){roots.insert(*id,*phase);}}
 // A waiting child makes the working top-level session wait. Reject cyclic/unresolved ancestry.
 for (id,(parent,phase)) in &phases{
  if parent.is_none()||*phase!=Phase::Waiting{continue}
  let mut cur=*id;let mut found=false;
  for _ in 0..phases.len(){
   let (p,_)=phases.get(cur)?;
   match p{Some(next)=>cur=next,None=>{found=true;break}}
  }
  if !found{return None}
  if let Some(top)=roots.get_mut(cur){if *top==Phase::Working{*top=Phase::Waiting}}
 }
 let mut c=Counts::default();for p in roots.values(){increment(&mut c,*p)}
 Some((at,c))
}
fn copilot(v:&V)->Option<(i64,Counts)>{
 // Explicit sanitized projection of upstream native events.jsonl. Never open raw logs:
 // exporter strips content, arguments, result, tool output, titles, and workspace metadata.
 if field(v,"schema")!=Some("smooth-copilot-event-metadata-v1")||!allowed(v,&["schema","observed_at","sessions"]){return None}
 let at=timestamp(v.get("observed_at"))?;let sessions=v.get("sessions")?.arr()?;if sessions.len()>128{return None}
 let mut c=Counts::default();
 for s in sessions{
  if !allowed(s,&["complete","alive","events"]){return None}
  let mut phase=if flag(s,"complete")==Some(true){Phase::Idle}else{Phase::Unknown};let mut tools=false;let mut asks=std::collections::BTreeSet::new();
  let Some(events)=s.get("events").and_then(V::arr)else{c.unknown+=1;continue};
  if events.len()>4096{return None}
  for e in events{
   if !allowed(e,&["type","id","agentId","data"])||e.get("data").is_some_and(|d|!allowed(d,&["requestId","toolCallId","toolName","hasToolRequests","alreadyInUse"])){return None}
   let kind=field(e,"type").unwrap_or("");
   let data=e.get("data").unwrap_or(&V::Null);
   let req=safe_id(data,"requestId");let call=safe_id(data,"toolCallId");
   let helper=e.get("agentId").is_some_and(|x|!matches!(x,V::Null));
   match kind{
    "permission.requested"=>{if let Some(id)=req{asks.insert(("permission",id));}},
    "permission.completed"=>{if let Some(id)=req{asks.remove(&("permission",id));}},
    _ if helper=>{},
    "user.message"|"assistant.turn_start"=>{phase=Phase::Working;tools=false;},
    "assistant.message"=>{if let Some(has)=flag(data,"hasToolRequests"){tools|=has}else{phase=Phase::Unknown}},
    "tool.execution_start" if matches!(field(data,"toolName"),Some("ask_user"|"exit_plan_mode"))=>{if let Some(id)=call{asks.insert(("tool",id));}},
    "tool.execution_complete"=>{if let Some(id)=call{asks.remove(&("tool",id));}},
    "assistant.turn_end" if phase==Phase::Working&&!tools=>phase=Phase::Done,
    "session.task_complete"=>phase=Phase::Done,
    "session.error"=>phase=Phase::Failed,
    "abort"=>{asks.clear();phase=Phase::Idle;},
    "session.shutdown"|"session.resume" if flag(data,"alreadyInUse")!=Some(true)=>{asks.clear();if phase==Phase::Working{phase=Phase::Idle}},
    _=>{}
   }
  }
  // Without actual producer-supplied liveness, never assert waiting or working.
  let alive=flag(s,"alive");
  let final_phase=match(alive,phase){(_,Phase::Done|Phase::Failed) if alive!=Some(true)=>phase,(Some(false),_)=>Phase::Idle,(Some(true),_) if !asks.is_empty()=>Phase::Waiting,(Some(true),_)=>phase,(_,Phase::Idle)=>Phase::Idle,_=>Phase::Unknown};
  increment(&mut c,final_phase);
 }
 Some((at,c))
}
#[cfg(test)]mod native_tests{use super::*;
 #[test]fn orca_exact_provider_latest_and_independent_seen(){
 let v=parse(r#"{"series":{"host|claude|old|weekly":{"points":[[5,90,900]]},"host|claude|new|fableWeekly":{"points":[[10,1,900]]},"host|claude|new|weekly":{"points":[[20,41,900]]},"host|claude|new|session":{"points":[[20,7,800]]},"host|codex|default|weekly":{"points":[[100,99,900]]}}}"#).unwrap();
 let(at,w)=orca("claude",&v).unwrap();assert_eq!(at,Some(20));assert_eq!(w.len(),3);assert!(w.iter().any(|x|x.seen==Some(10)&&x.used==1.0));assert!(!w.iter().any(|x|x.used==90.0||x.used==99.0));assert!(orca("other",&v).is_none());
 }
 #[test]fn native_quota_formats(){
 let v=parse(r#"{"type":"event_msg","timestamp":100,"payload":{"type":"token_count","rate_limits":{"primary":{"used_percent":"12","resets_in_seconds":90}}}}"#).unwrap();let (_,w)=extract("codex_event_metadata",&v).unwrap();assert_eq!(w[0].reset,Some(190));
 let v=parse(r#"{"usage_report":{"rate_limits":{"limits":[{"group":"session","percent":31,"resets_at":"1970-01-02T00:00:00Z","scope":null},{"group":"weekly","percent":7,"scope":{"model":{"display_name":"PRIVATE"}}}]}}}"#).unwrap();let (_,w)=extract("claude_usage_report",&v).unwrap();assert_eq!(w.len(),2);assert!(!w[1].label.contains("PRIVATE"));
 let v=parse(r#"{"samples":[{"t":100000,"u":{"fh":7}},{"t":200000,"u":{"fh":8,"sd":10}}]}"#).unwrap();let(at,w)=extract("claude_app_usage",&v).unwrap();assert_eq!(at,Some(200));assert_eq!(w[0].used,8.0);assert!(w[0].reset.is_none());
 }
 #[test]fn t3_projection_child_waits(){
 let v=parse(r#"{"schema":"smooth-t3-projection-metadata-v1","observed_at":100,"rows":[{"id":"a","status":"running"},{"id":"b","parent_id":"a","request":"user_input","status":"running"},{"id":"c","status":"completed","queued":true},{"id":"d","status":"completed"},{"id":"e","status":"failed"}]}"#).unwrap();
 let(_,c)=projection(&v,false).unwrap();assert_eq!((c.waiting,c.done,c.working,c.failed),(1,1,1,1));
 }
 #[test]fn open_v2_projection(){
 let v=parse(r#"{"schema":"smooth-opencode-v2-metadata-v1","observed_at":100000,"rows":[{"id":"a","time_updated":99999000,"time_busy":99999000,"question_running":true},{"id":"b","time_updated":99999000,"time_busy":99998000,"time_idle":99999000,"idle_outcome":"succeeded"},{"id":"c","time_updated":1000,"time_busy":1000}]}"#).unwrap();let(_,c)=projection(&v,true).unwrap();assert_eq!((c.waiting,c.done,c.idle),(1,1,1));
 }
 #[test]fn rejects_raw_projection_contents(){
 let v=parse(r#"{"schema":"smooth-copilot-event-metadata-v1","observed_at":100,"sessions":[{"alive":true,"events":[{"type":"assistant.message","data":{"content":"SYNTHETIC SECRET"}}]}]}"#).unwrap();assert!(copilot(&v).is_none());
 let v=parse(r#"{"schema":"smooth-t3-projection-metadata-v1","observed_at":100,"rows":[{"id":"a","title":"SYNTHETIC SECRET"}]}"#).unwrap();assert!(projection(&v,false).is_none());
 }
 #[test]fn copilot_exact_state_reduction(){
 let v=parse(r#"{"schema":"smooth-copilot-event-metadata-v1","observed_at":100,"sessions":[{"alive":true,"complete":true,"events":[{"type":"assistant.turn_start"},{"type":"assistant.message","data":{"hasToolRequests":false}},{"type":"assistant.turn_end"}]},{"alive":true,"complete":true,"events":[{"type":"assistant.turn_start"},{"type":"permission.requested","data":{"requestId":"x"}}]},{"complete":false,"events":[{"type":"assistant.turn_start"}]},{"alive":true,"complete":true,"events":[{"type":"assistant.turn_start"},{"type":"assistant.message","data":{"hasToolRequests":true}},{"type":"assistant.turn_end"}]}]}"#).unwrap();let(_,c)=copilot(&v).unwrap();assert_eq!((c.done,c.waiting,c.unknown,c.working),(1,1,1,1));
 }
}
