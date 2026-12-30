// SPDX-License-Identifier: GPL-3.0-only
//! Audio routing and per-stream controls for PulseAudio or PipeWire's Pulse server.
//! Read-only until an explicit, validated action command. Never connects to a remote Pulse server.
use crate::{feeds::{parse,V},json};
use std::{fs,os::unix::fs::FileTypeExt,path::PathBuf,process::{Command,Stdio},io::Read};
const MAX:usize=1024*1024;
#[derive(Clone,Debug)]
struct Device{ id:u32,token:String,label:String,name:String,vol:Option<f64>,muted:Option<bool>}
#[derive(Clone,Debug)]
struct Stream{ id:u32,token:String,label:String,sink:Option<u32>,vol:Option<f64>,muted:Option<bool>}
fn id(v:&V)->Option<u32>{let v=v.num()?;if v.fract()==0.0&&(0.0..=u32::MAX as f64).contains(&v){Some(v as u32)}else{None}}
fn safe_label(s:&str)->String{s.chars().filter(|c|!c.is_control()).take(120).collect()}
fn prop<'a>(v:&'a V,k:&str)->Option<&'a str>{v.get("properties")?.get(k)?.str()}
fn token(kind:&str,index:u32,v:&V)->String{
 // Object serial for PipeWire; stable identity properties for PulseAudio.
 // A stale token is rejected before each action, not an authorization credential.
 let mut h=0xcbf29ce484222325u64;
 let i=index.to_string();
 for part in [kind,&i,prop(v,"object.serial").unwrap_or(""),prop(v,"application.id").unwrap_or(""),prop(v,"application.process.id").unwrap_or(""),prop(v,"node.name").unwrap_or(""),v.get("name").and_then(V::str).unwrap_or(""),prop(v,"application.name").unwrap_or("")]{
  for b in part.bytes().chain(std::iter::once(0)){h^=b as u64;h=h.wrapping_mul(0x100000001b3)}
 }
 format!("{h:016x}")
}
fn volume(v:&V)->Option<f64>{
 let V::Obj(ch)=v.get("volume")? else{return None};
 let vals=ch.values().filter_map(|x|x.get("value_percent")?.str()?.trim().strip_suffix('%')?.trim().parse::<f64>().ok()).filter(|x|x.is_finite()&&*x>=0.0).collect::<Vec<_>>();
 (!vals.is_empty()).then(||vals.iter().sum::<f64>()/vals.len() as f64)
}
fn sinks(v:&V)->Option<Vec<Device>>{Some(v.arr()?.iter().take(128).filter_map(|x|{
 let index=id(x.get("index")?)?;let name=x.get("name")?.str()?.to_owned();
 Some(Device{id:index,token:token("sink",index,x),label:safe_label(x.get("description").and_then(V::str).unwrap_or(&name)),name,vol:volume(x),muted:x.get("mute").and_then(V::boolean)})
}).collect())}
fn streams(v:&V)->Option<Vec<Stream>>{Some(v.arr()?.iter().take(256).filter_map(|x|{
 let index=id(x.get("index")?)?;
 let label=prop(x,"application.name").or_else(||prop(x,"media.name")).unwrap_or("Audio stream");
 Some(Stream{id:index,token:token("stream",index,x),label:safe_label(label),sink:x.get("sink").and_then(id),vol:volume(x),muted:x.get("mute").and_then(V::boolean)})
}).collect())}
fn pct(v:Option<f64>)->String{v.filter(|n|n.is_finite()&&*n>=0.0).map(|x|format!("{x:.1}")).unwrap_or("null".into())}
fn boolean(v:Option<bool>)->String{v.map(|b|b.to_string()).unwrap_or("null".into())}
fn render(sinks:&[Device],streams:&[Stream],default:&str)->String{
 let ds=sinks.iter().map(|d|format!(r#"{{"id":{},"token":{},"label":{},"default":{},"volume":{},"muted":{}}}"#,d.id,json::string(&d.token),json::string(&d.label),d.name==default,pct(d.vol),boolean(d.muted))).collect::<Vec<_>>().join(",");
 let ss=streams.iter().map(|s|format!(r#"{{"id":{},"token":{},"label":{},"sink":{},"volume":{},"muted":{}}}"#,s.id,json::string(&s.token),json::string(&s.label),s.sink.map(|x|x.to_string()).unwrap_or("null".into()),pct(s.vol),boolean(s.muted))).collect::<Vec<_>>().join(",");
 format!(r#"{{"available":true,"outputs":[{ds}],"streams":[{ss}]}}"#)
}
fn local_socket()->Option<PathBuf>{
 let root=PathBuf::from(std::env::var_os("XDG_RUNTIME_DIR")?);if !root.is_absolute(){return None}
 let path=root.join("pulse/native");if !fs::metadata(&path).ok()?.file_type().is_socket(){return None}Some(path)
}
pub(crate) fn pactl_path()->Option<PathBuf>{
 let system=PathBuf::from("/usr/bin/pactl");if fs::metadata(&system).is_ok_and(|m|m.is_file()){return Some(system)}
 // Official distro utility may be extracted once into own user-local directory (no sudo).
 let home=PathBuf::from(std::env::var_os("HOME")?);if !home.is_absolute(){return None}
 let local=home.join(".local/share/smooth-plasma/bin/pactl");
 fs::symlink_metadata(&local).is_ok_and(|m|m.is_file()).then_some(local)
}
fn pactl(args:&[&str])->Option<String>{
 let path=local_socket()?;let server=format!("unix:{}",path.to_str()?);
 // Fixed local transport, no remote server, no user-controlled binary, no shell.
 let bin=pactl_path()?;let mut child=Command::new("/usr/bin/timeout").args(["--kill-after=1s","2s"]).arg(bin).args(["--server",&server]).args(args)
 .env("LC_ALL","C").env_remove("PULSE_SERVER").env_remove("PULSE_CLIENTCONFIG").env_remove("PULSE_COOKIE").stdin(Stdio::null()).stdout(Stdio::piped()).stderr(Stdio::null()).spawn().ok()?;
 let mut data=Vec::new();let ok=child.stdout.take()?.take((MAX+1) as u64).read_to_end(&mut data).is_ok();
 let status=child.wait().ok()?;if !ok||data.len()>MAX||!status.success(){return None}String::from_utf8(data).ok()
}
fn snapshot()->Option<(Vec<Device>,Vec<Stream>,String)>{
 let sinks=sinks(&parse(&pactl(&["--format=json","list","sinks"])?)?)?;
 let streams=streams(&parse(&pactl(&["--format=json","list","sink-inputs"])?)?)?;
 let default=pactl(&["get-default-sink"]).unwrap_or_default().trim().to_owned();
 Some((sinks,streams,default))
}
pub fn sample()->String{snapshot().map(|(d,s,n)|render(&d,&s,&n)).unwrap_or_else(||r#"{"available":false,"outputs":[],"streams":[],"reason":"local_pulse_unavailable"}"#.into())}
fn number(s:&str)->Option<u32>{if s.is_empty()||s.len()>10||!s.bytes().all(|b|b.is_ascii_digit()){return None}s.parse().ok()}
fn valid_token(s:&str)->bool{s.len()==16&&s.bytes().all(|c|c.is_ascii_digit()||matches!(c,b'a'..=b'f'))}
fn validate(args:&[&str],devices:&[Device],streams:&[Stream])->Result<Vec<String>,String>{
 let find_stream=|i:&str,t:&str|number(i).filter(|n|valid_token(t)&&streams.iter().any(|s|s.id==*n&&s.token==t));
 let find_device=|i:&str,t:&str|number(i).filter(|n|valid_token(t)&&devices.iter().any(|s|s.id==*n&&s.token==t));
 let bad=||"Stale or invalid audio selection".to_string();
 match args{
  ["volume",i,t,v]=>{let i=find_stream(i,t).ok_or_else(bad)?;let v=number(v).filter(|n|*n<=100).ok_or_else(bad)?;Ok(vec!["set-sink-input-volume".into(),i.to_string(),format!("{v}%")])},
  ["mute",i,t,m]=>{let i=find_stream(i,t).ok_or_else(bad)?;if !matches!(*m,"0"|"1"){return Err(bad())}Ok(vec!["set-sink-input-mute".into(),i.to_string(),m.to_string()])},
  ["move",i,t,d,dt]=>{let i=find_stream(i,t).ok_or_else(bad)?;let d=find_device(d,dt).ok_or_else(bad)?;Ok(vec!["move-sink-input".into(),i.to_string(),d.to_string()])},
  ["default",d,dt]=>{let d=find_device(d,dt).ok_or_else(bad)?;Ok(vec!["set-default-sink".into(),d.to_string()])},
  _=>Err("Unknown audio action".into())
 }
}
pub fn action(args:&[&str])->Result<(),String>{
 // Reject malformed syntax before reading the server.
 if !matches!(args,["volume",_,_,_]|["mute",_,_,_]|["move",_,_,_,_]|["default",_,_]){return Err("Unknown audio action".into())}
 let(d,s,_)=snapshot().ok_or("Local PulseAudio is unavailable")?;
 let cmd=validate(args,&d,&s)?;let argv=cmd.iter().map(String::as_str).collect::<Vec<_>>();
 pactl(&argv).map(|_|()).ok_or_else(||"Audio action was not accepted".into())
}
// Explicit on-demand wheel step for the current *local* default output only.
// PulseAudio UI percentages map to raw [0,65536]. Use native absolute ordered
// channel values; an increment is bounded by the highest reported channel.
// Never unmute or amplify above normal.
const NORM:u32=65536;
const WHEEL_STEP:u32=3277;
#[derive(Debug,Clone,PartialEq,Eq)]
struct WheelSink {id:u32,name:String,token:String,channels:Vec<String>,levels:Vec<u32>,muted:bool}
fn wheel_sink(default:&str,rows:&V)->Option<WheelSink>{
 if default.is_empty()||default.len()>256||default.starts_with('-')||!default.bytes().all(|c|c.is_ascii_alphanumeric()||b"._-".contains(&c)){return None}
 let rows=rows.arr()?;if rows.len()>128{return None}
 let mut candidates=rows.iter().filter(|v|v.get("name").and_then(V::str)==Some(default));let v=candidates.next()?;if candidates.next().is_some(){return None}
 let index=id(v.get("index")?)?;if rows.iter().filter(|row|row.get("index").and_then(id)==Some(index)).count()!=1{return None}
 let V::Obj(ch)=v.get("volume")? else{return None};if ch.is_empty()||ch.len()>32{return None}
 // pactl JSON channel_map is a comma-separated order; refuse unknown layouts
 // rather than flatten or reorder distinct left/right channels.
 let channels=v.get("channel_map")?.str()?.split(',').map(str::trim).map(str::to_owned).collect::<Vec<_>>();
 if channels.len()!=ch.len()||channels.iter().any(|k|k.is_empty()||k.len()>64||!k.bytes().all(|c|c.is_ascii_alphanumeric()||b"-_".contains(&c)))||channels.iter().collect::<std::collections::BTreeSet<_>>().len()!=channels.len(){return None}
 let levels=channels.iter().map(|k|id(ch.get(k)?.get("value")?).filter(|n|*n<=0x7fffffff)).collect::<Option<Vec<_>>>()?;
 Some(WheelSink{id:index,name:default.into(),token:token("sink",index,v),channels,levels,muted:v.get("mute")?.boolean()?})
}
fn wheel_snapshot()->Option<WheelSink>{
 let before=pactl(&["get-default-sink"])?;let name=before.trim();
 let rows=parse(&pactl(&["--format=json","list","sinks"])?)?;
 let selected=wheel_sink(name,&rows)?;
 // A default-device change during the read invalidates this gesture.
 (pactl(&["get-default-sink"])?.trim()==name).then_some(selected)
}
fn wheel_levels(s:&WheelSink,dir:&str)->Option<Option<Vec<u32>>>{
 let max=*s.levels.iter().max()?;let n=match dir{"up"=>WHEEL_STEP.min(NORM.saturating_sub(max)),"down"=>WHEEL_STEP.min(max),_=>return None};
 Some((n>0).then(||s.levels.iter().map(|v|if dir=="up"{v+n}else{v.saturating_sub(n)}).collect()))
}
fn same_wheel_identity(a:&WheelSink,b:&WheelSink)->bool{a.id==b.id&&a.name==b.name&&a.token==b.token&&a.channels==b.channels&&a.levels.len()==b.levels.len()}
fn wheel_verified(before:&WheelSink,after:&WheelSink,dir:&str)->bool{
 if !same_wheel_identity(before,after)||before.muted!=after.muted{return false}
 let changed=before.levels!=after.levels;
 changed&&match dir{"up"=>before.levels.iter().zip(&after.levels).all(|(a,b)|b>=a&&*b<=NORM),"down"=>before.levels.iter().zip(&after.levels).all(|(a,b)|b<=a),_=>false}
}
pub fn wheel_volume(dir:&str)->String{
 let work=||->Result<Option<(f64,bool)>,&'static str>{
  if !matches!(dir,"up"|"down"){return Err("invalid_request")}
  let first=wheel_snapshot().ok_or("local_output_unavailable")?;
  let Some(levels)=wheel_levels(&first,dir).ok_or("invalid_request")? else{return Ok(None)};
  // Recheck identity, exact channel levels and mute state before any change.
  let before=wheel_snapshot().ok_or("local_output_unavailable")?;
  if first!=before{return Err("output_changed")}
  // Use exact numeric sink index, never @DEFAULT_SINK@ after validation;
  // Pulse has no atomic compare-and-set, do not retry an uncertain mutation.
  let mut args=vec!["set-sink-volume".to_owned(),before.id.to_string()];args.extend(levels.into_iter().map(|n|n.to_string()));
  let argv=args.iter().map(String::as_str).collect::<Vec<_>>();pactl(&argv).ok_or("action_rejected")?;
  let after=wheel_snapshot().ok_or("action_unconfirmed")?;
  if !wheel_verified(&before,&after,dir){return Err("action_unconfirmed")}
  let actual=after.levels.iter().map(|n|*n as f64).sum::<f64>()/after.levels.len() as f64*100.0/NORM as f64;
  Ok(Some((actual,after.muted)))
 };
 match work(){Ok(Some((volume,muted)))=>format!(r#"{{"ok":true,"status":"changed","volume":{volume:.2},"muted":{muted}}}"#),Ok(None)=>r#"{"ok":true,"status":"boundary"}"#.into(),Err(s)=>format!(r#"{{"ok":false,"reason":{}}}"#,json::string(s))}
}
#[cfg(test)]mod tests{use super::*;
 fn fixture()->(Vec<Device>,Vec<Stream>){
  let d=parse(r#"[{"index":3,"name":"alsa.foo","description":"Headphones","mute":false,"volume":{"front-left":{"value_percent":"80%"},"front-right":{"value_percent":"60%"}},"properties":{"object.serial":"90"}}]"#).unwrap();
  let s=parse(r#"[{"index":4,"sink":3,"mute":true,"volume":{"front-left":{"value_percent":"42%"}},"properties":{"application.name":"Test Player","object.serial":"99","application.process.id":"1234"}}]"#).unwrap();
  (sinks(&d).unwrap(),streams(&s).unwrap())
 }
 #[test]fn wheel_local_identity_and_bounds(){
  let d=parse(r#"[{"index":3,"name":"alsa.foo","mute":false,"channel_map":"front-left,front-right","volume":{"front-left":{"value":64000},"front-right":{"value":32000}},"properties":{"object.serial":"90"}}]"#).unwrap();
  let before=wheel_sink("alsa.foo",&d).unwrap();assert_eq!(wheel_levels(&before,"up"),Some(Some(vec![65536,33536])));assert_eq!(wheel_levels(&before,"down"),Some(Some(vec![60723,28723])));assert_eq!(wheel_levels(&before,"bad"),None);
  assert!(wheel_sink("@DEFAULT_SINK@",&d).is_none());assert!(wheel_sink("-argument",&d).is_none());assert!(wheel_sink("missing",&d).is_none());
  let mut after=before.clone();after.levels=vec![65536,33536];assert!(wheel_verified(&before,&after,"up"));assert_eq!(wheel_levels(&after,"up"),Some(None));let mut wrong=after.clone();wrong.levels[1]=100;assert!(!wheel_verified(&before,&wrong,"up"));after.token="changed".into();assert!(!wheel_verified(&before,&after,"up"));
  let mut over=before.clone();over.levels=vec![72000,32000];assert_eq!(wheel_levels(&over,"up"),Some(None));assert_eq!(wheel_levels(&over,"down"),Some(Some(vec![68723,28723])));let mut zero=before.clone();zero.levels=vec![0,0];assert_eq!(wheel_levels(&zero,"down"),Some(None));
 }
 #[test]fn wheel_missing_and_reused_fail_closed(){
  for s in [r#"[{"index":3,"name":"a","mute":false,"volume":{"left":{"value_percent":"80%"}}}]"#,r#"[{"index":3,"name":"a","mute":false,"volume":{"left":{"value":1}}},{"index":3,"name":"b"}]"#,r#"[{"index":3,"name":"a","mute":false,"volume":{"left":{"value":1}}},{"index":4,"name":"a"}]"#]{assert!(wheel_sink("a",&parse(s).unwrap()).is_none());}
  assert!(wheel_volume("invalid").contains("invalid_request"));
 }
 #[test]fn parses_and_redacts(){let(d,s)=fixture();let t=render(&d,&s,"alsa.foo");let v=parse(&t).unwrap();assert_eq!(d[0].vol,Some(70.0));assert_eq!(s[0].vol,Some(42.0));assert_eq!(v.get("outputs").unwrap().arr().unwrap()[0].get("default").unwrap().boolean(),Some(true));assert!(!t.contains("1234"));assert!(!t.contains("alsa.foo"));}
 #[test]fn routing_commands(){let(d,s)=fixture();let t=&s[0].token;let dt=&d[0].token;
  assert_eq!(validate(&["volume","4",t,"50"],&d,&s).unwrap(),["set-sink-input-volume","4","50%"]);
  assert_eq!(validate(&["mute","4",t,"1"],&d,&s).unwrap(),["set-sink-input-mute","4","1"]);
  assert_eq!(validate(&["move","4",t,"3",dt],&d,&s).unwrap(),["move-sink-input","4","3"]);
  assert_eq!(validate(&["default","3",dt],&d,&s).unwrap(),["set-default-sink","3"]);
 }
 #[test]fn rejects_injection_stale_and_bounds(){let(d,s)=fixture();let t=&s[0].token;
  for a in [vec!["volume","4;rm",t,"50"],vec!["volume","4",t,"101"],vec!["mute","4",t,"toggle"],vec!["move","4",t,"3","deadbeefdeadbeef"],vec!["volume","5",t,"50"],vec!["volume","4","0000000000000000","50"]]{assert!(validate(&a,&d,&s).is_err());}
 }
}
