// SPDX-License-Identifier: GPL-3.0-only
//! Explicit exported summaries or explicitly selected local rate-limit event file.
//! Adapted from Smooth 0.7.1 crates/core/src/usage.rs, usage/asked.rs,
//! and crates/shell/src/ask.rs (GPL-3.0). Never launch a CLI, discover sessions,
//! read credentials, ask a model or query a provider.
use crate::{feeds::{V,read_json,no,parse},json};
use std::{path::Path,fs::File,io::{Read,Seek,SeekFrom},time::UNIX_EPOCH};
fn pct(v:Option<&V>)->Option<f64>{v?.num().filter(|x|(0.0..=100.0).contains(x))}
fn getn(v:&V,k:&str)->Option<f64>{v.get(k)?.num().filter(|x|*x>=0.0)}
fn named(v:&V,k:&str)->Option<String>{let s=v.get(k)?.str()?;(!s.is_empty()&&s.len()<=100&&!s.chars().any(|c|c.is_control())).then(||s.to_owned())}
fn window(label:&str,used:f64,length:Option<f64>,reset:Option<&V>)->String{
 let r=match reset{Some(V::Num(n))if n.is_finite()&&*n>=0.0=>format!("{n:.0}"),Some(V::Str(s)) if s.len()<=40 && s.bytes().all(|b|b.is_ascii_digit()||b"-:+TZ.".contains(&b))=>json::string(s),_=>"null".into()};
 format!(r#"{{"label":{},"used_percent":{},"remaining_percent":{},"window_minutes":{},"resets_at":{}}}"#,json::string(label),json::percent(Some(used)),json::percent(Some(100.0-used)),json::number(length),r)
}
fn windows(provider:&str,v:&V)->Vec<String>{
 let mut out=Vec::new();
 // Explicit provider-neutral exports: no unknown fields are emitted or inspected.
 if let Some(rows)=v.get("windows").and_then(V::arr){for r in rows.iter().take(32){let Some(label)=named(r,"label")else{continue};let Some(used)=pct(r.get("used_percent"))else{continue};out.push(window(&label,used,getn(r,"window_minutes"),r.get("resets_at")));}return out}
 if provider=="codex"{
  let l=v.get("rateLimitsByLimitId").and_then(|x|x.get("codex")).or_else(||v.get("rateLimits"));
  if let Some(l)=l{
   if l.get("limitId").and_then(V::str).is_some_and(|s|!s.is_empty()&&s!="codex"){return out}
   for (k,label,minutes)in [("primary","Primary",300.0),("secondary","Secondary",10080.0)]{if let Some(r)=l.get(k){if let Some(used)=pct(r.get("usedPercent")){out.push(window(label,used,getn(r,"windowDurationMins").filter(|x|*x>0.0).or(Some(minutes)),r.get("resetsAt")));}}}
   if let Some(r)=l.get("individualLimit"){if let(Some(used),Some(limit))=(getn(r,"used"),getn(r,"limit")){if limit>0.0&&used<=limit{out.push(window("Individual",used/limit*100.0,None,r.get("resetsAt")));}}}
  }
 }else if provider=="claude"{
  // Exported status-line rate_limits, or sanitized /usage report object (not sessions/JSONL).
  let l=v.get("rate_limits").or_else(||v.get("usage_report").and_then(|u|u.get("rate_limits")));
  if let Some(l)=l{
   for(k,label,minutes)in[("five_hour","5 hours",300.0),("seven_day","7 days",10080.0)]{if let Some(r)=l.get(k){if let Some(used)=pct(r.get("used_percentage")){out.push(window(label,used,Some(minutes),r.get("resets_at")));}}}
   if let Some(rows)=l.get("limits").and_then(V::arr){for r in rows.iter().take(32){let Some(used)=pct(r.get("percent"))else{continue};let g=r.get("group").and_then(V::str).unwrap_or("");let (base,len)=match g{"session"=>("Session",Some(300.0)),"weekly"=>("Weekly",Some(10080.0)),"monthly"=>("Monthly",Some(43200.0)),_=>continue};
    let label=if let Some(scope)=r.get("scope").filter(|s|!matches!(s,V::Null)){let Some(n)=scope.get("model").and_then(|x|named(x,"display_name")).or_else(||scope.get("surface").and_then(|x|named(x,"display_name")))else{continue};format!("{base}: {n}")}else{base.into()};
    out.push(window(&label,used,len,r.get("resets_at")));}}
  }
 }
 out
}
const EVENT_TAIL_LIMIT:u64=1024*1024;
/// Accept only numeric data from a known rate-limit schema. Some Codex builds serialize numbers as strings.
fn event_num(v:Option<&V>)->Option<f64>{let v=v?;v.num().or_else(||v.str().filter(|s|s.len()<=40)?.parse().ok()).filter(|n|n.is_finite()&&*n>=0.0)}
fn stamp(v:Option<&V>)->String{match v{Some(V::Num(n))if n.is_finite()&&*n>=0.0=>format!("{n:.0}"),Some(V::Str(s)) if s.len()<=40&&s.bytes().all(|b|b.is_ascii_digit()||b"-:+TZ.".contains(&b))=>json::string(s),_=>"null".into()}}
fn utc_seconds(v:Option<&V>)->Option<f64>{
 let v=v?;if let Some(n)=event_num(Some(v)){return Some(n)}
 let s=v.str()?;if s.len()<20||!s.ends_with('Z'){return None}
 let bytes=s.as_bytes();if bytes.get(4)!=Some(&b'-')||bytes.get(7)!=Some(&b'-')||bytes.get(10)!=Some(&b'T')||bytes.get(13)!=Some(&b':')||bytes.get(16)!=Some(&b':'){return None}
 let n=|a:usize,b:usize|s.get(a..b)?.parse::<i64>().ok();
 let(y,m,d,h,mi,se)=(n(0,4)?,n(5,7)?,n(8,10)?,n(11,13)?,n(14,16)?,n(17,19)?);
 if !(1970..=9999).contains(&y)||!(1..=12).contains(&m)||!(0..24).contains(&h)||!(0..60).contains(&mi)||!(0..60).contains(&se){return None}
 if s.len()!=20&&(!s.get(19..)?.starts_with('.')||!s.get(20..s.len()-1)?.bytes().all(|b|b.is_ascii_digit())){return None}
 let leap=|z:i64|z%4==0&&(z%100!=0||z%400==0);let md=[31,if leap(y){29}else{28},31,30,31,30,31,31,30,31,30,31];
 if !(1..=md[(m-1)as usize]).contains(&d){return None}
 let days=(1970..y).map(|z|if leap(z){366}else{365}).sum::<i64>()+md[..(m-1)as usize].iter().sum::<i64>()+d-1;
 Some((days*86400+h*3600+mi*60+se)as f64)
}
/// Read a maximum of 1 MiB from the tail of exactly the user-selected regular file.
/// No directory search, no full transcript processing, no content output. First partial line removed.
fn codex_tail(path:&Path)->Option<Vec<u8>>{
 let md=std::fs::symlink_metadata(path).ok()?;if !md.is_file(){return None}
 let mut f=File::open(path).ok()?;let md=f.metadata().ok()?;if !md.is_file(){return None}
 let start=md.len().saturating_sub(EVENT_TAIL_LIMIT);f.seek(SeekFrom::Start(start)).ok()?;
 let mut b=Vec::new();f.take(EVENT_TAIL_LIMIT).read_to_end(&mut b).ok()?;
 if start>0{let i=b.iter().position(|x|*x==b'\n')?;b.drain(..=i);}
 Some(b)
}
/// The exact upstream family: event_msg/token_count; do not interpret chat response_item,
/// tool outputs, model-specific limits, or unsupported arbitrary transcript events.
fn latest_codex_event(data:&[u8])->Option<(Vec<String>,String)>{
 for bytes in data.rsplit(|b|*b==b'\n'){
  if bytes.len()>128*1024||!bytes.windows(11).any(|s|s==b"rate_limits")||!bytes.windows(11).any(|s|s==b"token_count"){continue}
  let Some(v)=std::str::from_utf8(bytes).ok().and_then(parse)else{continue};
  if v.get("type").and_then(V::str)!=Some("event_msg"){continue}
  let Some(payload)=v.get("payload")else{continue};if payload.get("type").and_then(V::str)!=Some("token_count"){continue}
  let Some(l)=payload.get("rate_limits")else{continue};
  if l.get("limit_id").and_then(V::str).is_some_and(|s|!s.is_empty()&&s!="codex"){continue}
  let mut windows=Vec::new();
  for(k,label,default)in[("primary","Primary",300.0),("secondary","Secondary",10080.0)]{
   let Some(w)=l.get(k)else{continue};
   let Some(used)=event_num(w.get("used_percent").or_else(||w.get("usedPercent"))).filter(|x|*x<=100.0)else{continue};
   let minutes=event_num(w.get("window_minutes").or_else(||w.get("windowDurationMins"))).filter(|x|*x>0.0).or(Some(default));
   let reset=event_num(w.get("resets_at").or_else(||w.get("resetsAt")).or_else(||w.get("reset_at"))).or_else(||Some(utc_seconds(v.get("timestamp"))?+event_num(w.get("resets_in_seconds"))?)).map(V::Num);
   windows.push(window(label,used,minutes,reset.as_ref()));
  }
  if !windows.is_empty(){return Some((windows,stamp(v.get("timestamp"))))}
 }
 None
}
fn modified(path:&Path)->String{std::fs::symlink_metadata(path).ok().and_then(|m|m.modified().ok()).and_then(|t|t.duration_since(UNIX_EPOCH).ok()).map(|d|d.as_secs().to_string()).unwrap_or("null".into())}
fn provider_valid(p:&str)->bool{matches!(p,"codex"|"claude"|"copilot"|"gemini"|"openai"|"mistral"|"deepseek"|"opencode"|"other")}
/// Config dedicated file: {"enabled":true,"providers":[{"provider":"codex","summary":"/absolute/path/to/explicit-export.json"}]}.
/// For other providers supply canonical {"windows":[{"label":"Daily","used_percent":12,"window_minutes":1440,"resets_at":null}]}.
/// Opt-in Codex event file: {"provider":"codex","source":"codex_event_file","allow_local_rate_limit_events":true,"summary":"/absolute/selected.jsonl"}.
/// Opt-in Claude sanitized status export: {"provider":"claude","source":"claude_status","summary":"/absolute/status.json"}.
/// No default paths, discovery, automatic live CLI/API calls, credential reads or raw content output.
pub fn sample(config:&Path)->String{
 let Some(v)=read_json(config)else{return no("not_configured")};
 if v.get("enabled").and_then(V::boolean)!=Some(true){return no("disabled")}
 let Some(rows)=v.get("providers").and_then(V::arr)else{return no("invalid_config")};
 let mut providers=Vec::new();
 for r in rows.iter().take(16){
  let Some(p)=r.get("provider").and_then(V::str).filter(|p|provider_valid(p))else{continue};
  let Some(path)=r.get("summary").and_then(V::str).filter(|s|s.len()<=4096).map(Path::new).filter(|p|p.is_absolute())else{continue};
  let source=r.get("source").and_then(V::str).unwrap_or("user_export");
  let mut balance=None;
  let (w,seen,kind)=match source{
   "codex_event_file" if p=="codex"&&r.get("allow_local_rate_limit_events").and_then(V::boolean)==Some(true)=>{
    let got=codex_tail(path).and_then(|b|latest_codex_event(&b));let (w,seen)=got.unwrap_or((Vec::new(),"null".into()));(w,seen,"codex_event_file")
   },
   "claude_status" if p=="claude"=>(read_json(path).map(|v|windows(p,&v)).unwrap_or_default(),modified(path),"claude_status"),
   "user_export"=>(read_json(path).map(|v|{if v.get("schema").and_then(V::str)==Some("smooth-ai-limits-v1")||v.get("windows").and_then(V::arr).is_some(){balance=crate::quota_balance::render(&v)}windows(p,&v)}).unwrap_or_default(),modified(path),"user_export"),
   _=>(Vec::new(),"null".into(),"disabled")
  };
  providers.push(format!(r#"{{"provider":{},"available":{},"source":{},"observed_at":{},"windows":[{}],"balance":{}}}"#,json::string(p),!w.is_empty()||balance.is_some(),json::string(kind),seen,w.join(","),balance.as_deref().unwrap_or("null")));
 }
 format!(r#"{{"available":true,"source":"user_exports","providers":[{}]}}"#,providers.join(","))
}
#[cfg(test)]mod tests{use super::*;use crate::feeds::parse;
 #[test]fn codex_synthetic(){let v=parse(r#"{"rateLimits":{"limitId":"codex","primary":{"usedPercent":35.5,"windowDurationMins":300,"resetsAt":111},"secondary":{"usedPercent":20},"secret":"DO_NOT_RETURN"}}"#).unwrap();let w=windows("codex",&v);assert_eq!(w.len(),2);assert!(w[0].contains("64.5"));assert!(!w.join("").contains("DO_NOT_RETURN"));}
 #[test]fn claude_scope(){let v=parse(r#"{"usage_report":{"rate_limits":{"limits":[{"group":"weekly","percent":7,"scope":{"model":{"display_name":"Opus"}}},{"group":"weekly","percent":99,"scope":{"model":null}}]}}}"#).unwrap();let w=windows("claude",&v);assert_eq!(w.len(),1);assert!(w[0].contains("Opus"));}
 #[test]fn event_only_latest_and_safe(){let text=br#"{"timestamp":"2026-12-24T11:15:00Z","type":"event_msg","payload":{"type":"token_count","rate_limits":{"primary":{"used_percent":"46","window_minutes":300,"resets_in_seconds":30}}},"secret":"DO_NOT_RETURN"}
{"type":"response_item","payload":{"type":"token_count","rate_limits":{"primary":{"used_percent":1}}}}
{"type":"event_msg","payload":{"type":"token_count","rate_limits":{"limit_id":"codex_other","primary":{"used_percent":99}}}}
{"type":"event_msg","payload":{"type":"token_count","rate_limits":{"primary":{"used_percent":NaN}}}}
broken"#;
 let(w,stamp)=latest_codex_event(text).unwrap();assert_eq!(w.len(),1);assert!(w[0].contains("46.0"));assert!(w[0].contains("resets_at"));assert!(stamp.contains("2026-12-24"));assert!(!w[0].contains("DO_NOT_RETURN"));}
 #[test]fn timestamp_validation(){assert_eq!(utc_seconds(Some(&V::Str("1970-01-01T00:01:00.500Z".into()))),Some(60.0));assert!(utc_seconds(Some(&V::Str("2025-02-29T00:00:00Z".into()))).is_none());}
 #[test]fn reject_other_event(){assert!(latest_codex_event(br#"{"type":"response_item","payload":{"type":"token_count","rate_limits":{"primary":{"used_percent":1}}}}"#).is_none());}
 #[test]fn explicit_file_opt_in(){
  use std::{fs, time::{SystemTime,UNIX_EPOCH}};
  let dir=std::env::temp_dir().join(format!("smooth-quota-synthetic-{}-{}",std::process::id(),SystemTime::now().duration_since(UNIX_EPOCH).unwrap().as_nanos()));
  fs::create_dir(&dir).unwrap();let log=dir.join("events.jsonl");let cfg=dir.join("config.json");
  // A file longer than the read budget; only final complete rate-limit event is accepted.
  let mut bytes=vec![b'x';(EVENT_TAIL_LIMIT+4096)as usize];bytes.extend_from_slice(b"\n");
  bytes.extend_from_slice(br#"{"type":"event_msg","timestamp":100,"payload":{"type":"token_count","rate_limits":{"primary":{"used_percent":10,"resets_in_seconds":30}}}}"#);bytes.extend_from_slice(b"\n");
  fs::write(&log,bytes).unwrap();
  let q=|allow|format!(r#"{{"enabled":true,"providers":[{{"provider":"codex","source":"codex_event_file","allow_local_rate_limit_events":{allow},"summary":{}}}]}}"#,json::string(log.to_str().unwrap()));
  fs::write(&cfg,q(false)).unwrap();let out=sample(&cfg);assert!(out.contains(r#""available":false"#));assert!(!out.contains("used_percent"));
  fs::write(&cfg,q(true)).unwrap();let out=sample(&cfg);assert!(out.contains(r#""used_percent":10.0"#));assert!(out.contains(r#""resets_at":130"#));assert!(!out.contains(log.to_str().unwrap()));
  fs::remove_dir_all(&dir).unwrap();
 }
 #[test]fn canonical_invalid(){let v=parse(r#"{"windows":[{"label":"Daily","used_percent":25},{"label":"Bad","used_percent":999}]}"#).unwrap();assert_eq!(windows("gemini",&v).len(),1);assert!(sample(Path::new("/nonexistent/smooth-quotas-fixture")).contains("not_configured"));}
}
