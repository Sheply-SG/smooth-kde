// SPDX-License-Identifier: GPL-3.0-only
//! Privacy metadata only. Never opens a capture stream/device. Unknown is not "off".
use crate::feeds::{parse,V};
use std::{collections::{BTreeMap,BTreeSet}, fs,os::unix::fs::FileTypeExt,path::PathBuf,process::{Command,Stdio},io::Read};
const MAX:usize=1024*1024;
#[derive(Clone,Copy,Debug,PartialEq,Eq)] enum State{Active,Inactive,Unknown}
impl State{fn text(self)->&'static str{match self{Self::Active=>"active",Self::Inactive=>"inactive",Self::Unknown=>"unknown"}}}
fn id(v:&V)->Option<u32>{let n=v.num()?;(n.fract()==0.0&&(0.0..=u32::MAX as f64).contains(&n)).then_some(n as u32)}
fn st<'a>(v:&'a V,k:&str)->Option<&'a str>{v.get(k)?.str()}
fn runtime()->Option<PathBuf>{let p=PathBuf::from(std::env::var_os("XDG_RUNTIME_DIR")?);p.is_absolute().then_some(p)}
fn socket(p:&PathBuf)->bool{fs::symlink_metadata(p).is_ok_and(|m|m.file_type().is_socket())}
fn output(program:&str,args:&[&str],runtime:&str)->Option<V>{
 let mut child=Command::new("/usr/bin/timeout").args(["--kill-after=1s","2s",program]).args(args)
 .env_clear().env("LC_ALL","C").env("PATH","/usr/bin:/bin").env("XDG_RUNTIME_DIR",runtime)
 .stdin(Stdio::null()).stdout(Stdio::piped()).stderr(Stdio::null()).spawn().ok()?;
 let mut data=Vec::new();let ok=child.stdout.take()?.take((MAX+1)as u64).read_to_end(&mut data).is_ok();
 if !ok||data.len()>MAX{let _=child.kill();let _=child.wait();return None}
 if !child.wait().ok()?.success(){return None}parse(std::str::from_utf8(&data).ok()?)
}
fn pw()->Option<V>{let r=runtime()?;if !socket(&r.join("pipewire-0")){return None}
 // Default local socket only: no inherited PIPEWIRE_REMOTE or custom config.
 output("/usr/bin/pw-dump",&["--no-colors","--remote=pipewire-0"],r.to_str()?)
}
fn pulse(which:&str)->Option<V>{let r=runtime()?;let socket_path=r.join("pulse/native");if !socket(&socket_path){return None}
 let server=format!("unix:{}",socket_path.to_str()?);
 let bin=crate::audio::pactl_path()?;output(bin.to_str()?,&["--server",&server,"--format=json","list",which],r.to_str()?)
}
#[derive(Clone,Copy,PartialEq,Eq)]enum Kind{Mic,Camera}
fn node_kind(v:&V)->Option<Kind>{
 let p=v.get("props")?;
 let api=st(p,"device.api").or_else(||st(p,"factory.name")).unwrap_or("");
 match st(p,"media.class")?{
 "Audio/Source" if matches!(api,"alsa"|"bluez5"|"bluez"|"api.alsa.pcm.source"|"api.bluez5.sco.source") &&
 st(p,"node.name").map_or(true,|x|!x.ends_with(".monitor"))=>Some(Kind::Mic),
 "Video/Source" if matches!(api,"v4l2"|"libcamera"|"api.v4l2.source"|"api.libcamera.source")=>Some(Kind::Camera),
 _=>None
 }
}
/// Graph evidence requires active link between running hardware-source node and running capture stream.
/// No link (or an unsupported node) is not evidence that the hardware is globally idle.
fn graph(v:&V)->Option<(bool,bool)>{
 let rows=v.arr()?;
 let mut sources=BTreeMap::new();let mut inputs=BTreeSet::new();
 for r in rows{
  if st(r,"type")!=Some("PipeWire:Interface:Node"){continue}
  let Some(info)=r.get("info")else{continue};if st(info,"state")!=Some("running"){continue}
  let Some(n)=r.get("id").and_then(id)else{continue};
  if let Some(k)=node_kind(info){sources.insert(n,k);}
  if matches!(info.get("props").and_then(|p|st(p,"media.class")),Some("Stream/Input/Audio"|"Stream/Input/Video")){inputs.insert(n);}
 }
 let(mut mic,mut cam)=(false,false);
 for r in rows{
  if st(r,"type")!=Some("PipeWire:Interface:Link"){continue}
  let Some(i)=r.get("info")else{continue};if st(i,"state")!=Some("active"){continue}
  let(Some(src),Some(dst))=(i.get("output-node-id").and_then(id),i.get("input-node-id").and_then(id))else{continue};
  if !inputs.contains(&dst){continue}
  match sources.get(&src){Some(Kind::Mic)=>mic=true,Some(Kind::Camera)=>cam=true,None=>{}}
 }
 Some((mic,cam))
}
fn pulse_mic(sources:&V,streams:&V)->Option<bool>{
 let mut ids=BTreeSet::new();
 for s in sources.arr()?{
  let Some(p)=s.get("properties")else{continue};
  if st(s,"state")!=Some("RUNNING")||st(p,"device.class")!=Some("sound")||
  !matches!(st(p,"device.api"),Some("alsa"|"bluez"|"bluez5"))||
  st(s,"name").is_some_and(|x|x.ends_with(".monitor")){continue}
  if !matches!(s.get("monitor_of_sink"),None|Some(V::Null)) &&
    s.get("monitor_of_sink").and_then(id)!=Some(u32::MAX){continue}
  if let Some(i)=s.get("index").and_then(id){ids.insert(i);}
 }
 Some(streams.arr()?.iter().any(|s|s.get("corked").and_then(V::boolean)==Some(false)&&s.get("source").and_then(id).is_some_and(|x|ids.contains(&x))))
}
fn state(observed:Option<bool>)->State{match observed{Some(true)=>State::Active,Some(false)=>State::Inactive,None=>State::Unknown}}
fn json(m:Option<bool>,c:Option<bool>,p:Option<bool>)->String{
 // Never claim global inactivity: ALSA/direct V4L2 or another isolated graph can escape observation.
 let mic=if m==Some(true)||p==Some(true){State::Active}else{State::Unknown};
 let cam=if c==Some(true){State::Active}else{State::Unknown};
 format!(r#"{{"microphone":"{}","camera":"{}","pipewire_microphone":"{}","pipewire_camera":"{}","pulse_microphone":"{}","scope":"local_graph_only"}}"#,mic.text(),cam.text(),state(m).text(),state(c).text(),state(p).text())
}
pub fn sample()->String{let g=pw().as_ref().and_then(graph);let p=pulse("sources").zip(pulse("source-outputs")).and_then(|(s,o)|pulse_mic(&s,&o));json(g.map(|x|x.0),g.map(|x|x.1),p)}
/// UI compares successive trusted output volume/mute observations, not another app's notifications.
/// No initial event, no event on losing visibility; the caller owns transient display timing.
pub fn volume_changed(old:Option<(f64,bool)>,new:Option<(f64,bool)>)->bool{
 let valid=|n:f64|n.is_finite()&&(0.0..=1000.0).contains(&n);
 match(old,new){(Some((a,m)),Some((b,n))) if valid(a)&&valid(b)=>m!=n||(a-b).abs()>=0.5,_=>false}
}
#[cfg(test)]mod tests{use super::*;
 #[test]fn graph_active_only(){
 let g=parse(r#"[{"type":"PipeWire:Interface:Node","id":1,"info":{"state":"running","props":{"media.class":"Video/Source","device.api":"v4l2"}}},{"type":"PipeWire:Interface:Node","id":2,"info":{"state":"running","props":{"media.class":"Stream/Input/Video"}}},{"type":"PipeWire:Interface:Link","info":{"state":"active","output-node-id":1,"input-node-id":2}}]"#).unwrap();
 assert_eq!(graph(&g),Some((false,true)));
 }
 #[test]fn rejects_unlinked_monitor_virtual_idle(){
 let g=parse(r#"[{"type":"PipeWire:Interface:Node","id":1,"info":{"state":"running","props":{"media.class":"Video/Source","device.api":"portal"}}},{"type":"PipeWire:Interface:Node","id":2,"info":{"state":"running","props":{"media.class":"Stream/Input/Video"}}},{"type":"PipeWire:Interface:Link","info":{"state":"active","output-node-id":1,"input-node-id":2}},{"type":"PipeWire:Interface:Node","id":3,"info":{"state":"running","props":{"media.class":"Audio/Source","device.api":"alsa","node.name":"speaker.monitor"}}},{"type":"PipeWire:Interface:Node","id":4,"info":{"state":"running","props":{"media.class":"Audio/Source","device.api":"alsa"}}}]"#).unwrap();
 assert_eq!(graph(&g),Some((false,false)));assert_eq!(graph(&parse("{}").unwrap()),None);
 }
 #[test]fn pulse_filters(){
 let s=parse(r#"[{"index":1,"state":"RUNNING","name":"mic","properties":{"device.class":"sound","device.api":"alsa"}},{"index":2,"state":"RUNNING","name":"foo.monitor","properties":{"device.class":"sound","device.api":"alsa"}}]"#).unwrap();
 assert_eq!(pulse_mic(&s,&parse(r#"[{"source":1,"corked":false}]"#).unwrap()),Some(true));
 assert_eq!(pulse_mic(&s,&parse(r#"[{"source":2,"corked":false},{"source":1,"corked":true}]"#).unwrap()),Some(false));
 }
 #[test]fn unknown_global(){let x=json(Some(false),Some(false),None);assert!(x.contains(r#""microphone":"unknown""#));assert!(x.contains(r#""camera":"unknown""#));assert!(x.contains(r#""pipewire_camera":"inactive""#));assert!(json(None,None,Some(true)).contains(r#""microphone":"active""#));}
 #[test]fn volume_events(){assert!(!volume_changed(None,Some((10.0,false))));assert!(!volume_changed(Some((10.0,false)),None));assert!(!volume_changed(Some((10.0,false)),Some((10.1,false))));assert!(volume_changed(Some((10.0,false)),Some((10.0,true))));assert!(volume_changed(Some((10.0,false)),Some((12.0,false))));}
}
