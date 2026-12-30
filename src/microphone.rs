// SPDX-License-Identifier: GPL-3.0-only
//! Default physical microphone metadata and explicit mute/unmute only.
//! Never opens a capture stream; excludes monitor/virtual sources; local Unix
//! PulseAudio socket only; checks identity and default before any action.
use crate::{feeds::{parse,V},json};
use std::{fs,os::unix::fs::FileTypeExt,path::PathBuf,process::{Command,Stdio},io::Read};
const MAX:usize=512*1024;
fn local()->Option<PathBuf>{let p=PathBuf::from(std::env::var_os("XDG_RUNTIME_DIR")?);if !p.is_absolute(){return None}let p=p.join("pulse/native");fs::symlink_metadata(&p).ok()?.file_type().is_socket().then_some(p)}
fn pactl(args:&[&str])->Option<String>{
 let p=local()?;let endpoint=format!("unix:{}",p.to_str()?);
 let bin=crate::audio::pactl_path()?;
 let mut c=Command::new("/usr/bin/timeout").args(["--kill-after=1s","2s"]).arg(bin).args(["--server",&endpoint]).args(args)
 .env("LC_ALL","C").env_remove("PULSE_SERVER").env_remove("PULSE_CLIENTCONFIG").env_remove("PULSE_COOKIE")
 .stdin(Stdio::null()).stdout(Stdio::piped()).stderr(Stdio::null()).spawn().ok()?;
 let mut b=Vec::new();let ok=c.stdout.take()?.take((MAX+1)as u64).read_to_end(&mut b).is_ok();
 if !ok||b.len()>MAX{let _=c.kill();let _=c.wait();return None}
 if !c.wait().ok()?.success(){return None}String::from_utf8(b).ok()
}
fn num(v:&V)->Option<u32>{let n=v.num()?;(n>=0.0&&n<=u32::MAX as f64&&n.fract()==0.0).then_some(n as u32)}
fn prop<'a>(v:&'a V,k:&str)->Option<&'a str>{v.get("properties")?.get(k)?.str()}
fn label(v:&str)->String{v.chars().filter(|c|!c.is_control()).take(100).collect::<String>().trim().to_owned()}
#[derive(Debug,Clone)]
struct Mic{id:u32,token:String,label:String,muted:bool}
fn physical(v:&V)->bool{
 let name=v.get("name").and_then(V::str).unwrap_or("");
 !name.is_empty()&&!name.ends_with(".monitor")&&
 matches!(prop(v,"device.api"),Some("alsa"|"bluez"|"bluez5"|"api.alsa.pcm.source"|"api.bluez5.sco.source"))&&
 prop(v,"device.class")==Some("sound")&&
 (matches!(v.get("monitor_of_sink"),None|Some(V::Null))||v.get("monitor_of_sink").and_then(num)==Some(u32::MAX))
}
fn select(v:&V,default:&str)->Option<Mic>{
 let mut rows=v.arr()?.iter().filter(|x|physical(x)&&x.get("name").and_then(V::str)==Some(default));let x=rows.next()?;if rows.next().is_some(){return None}
 let i=num(x.get("index")?)?;let si=i.to_string();
 let mut h=0xcbf29ce484222325u64;
 for s in [&si,default,prop(x,"object.serial").unwrap_or(""),prop(x,"device.string").unwrap_or(""),prop(x,"device.id").unwrap_or("")]{
  for b in s.bytes().chain(std::iter::once(0)){h^=b as u64;h=h.wrapping_mul(0x100000001b3)}
 }
 let l=label(x.get("description").and_then(V::str).unwrap_or("Default microphone"));
 Some(Mic{id:i,token:format!("{h:016x}"),label:l,muted:x.get("mute")?.boolean()?})
}
fn read()->Option<Mic>{
 let default=pactl(&["get-default-source"])?;
 let default=default.trim();if default.is_empty()||default.len()>512{return None}
 let rows=parse(&pactl(&["--format=json","list","sources"])?)?;
 select(&rows,default)
}
fn render(s:&Mic)->String{format!(r#"{{"available":true,"id":{},"token":{},"label":{},"muted":{}}}"#,s.id,json::string(&s.token),json::string(&s.label),s.muted)}
pub fn state()->String{read().map(|x|render(&x)).unwrap_or(r#"{"available":false,"muted":null}"#.into())}
fn action_impl(i:&str,t:&str,m:&str,mut read:impl FnMut()->Option<Mic>,mut write:impl FnMut(&[&str])->Option<String>)->bool{
 let Some(i)=i.parse::<u32>().ok()else{return false};if t.len()!=16||!t.bytes().all(|b|b.is_ascii_digit()||matches!(b,b'a'..=b'f'))||!matches!(m,"0"|"1"){return false}
 let want=m=="1";let Some(x)=read().filter(|s|s.id==i&&s.token==t)else{return false};
 if x.muted==want{return true}
 let id=i.to_string();
 if write(&["set-source-mute",&id,m]).is_none(){return false}
 read().is_some_and(|s|s.id==i&&s.token==t&&s.muted==want)
}
pub fn mute(i:&str,t:&str,m:&str)->String{format!(r#"{{"ok":{}}}"#,action_impl(i,t,m,read,pactl))}
#[cfg(test)]mod tests{
 use super::*;use std::cell::{Cell,RefCell};
 fn fixture(mute:bool)->V{parse(&format!(r#"[{{"index":2,"name":"internal.private.mic","description":"Fixture mic","monitor_of_sink":null,"mute":{mute},"properties":{{"device.class":"sound","device.api":"alsa","object.serial":"123","device.string":"PRIVATE"}}}},{{"index":3,"name":"speaker.monitor","mute":false,"properties":{{"device.class":"sound","device.api":"alsa"}}}},{{"index":4,"name":"virtual","mute":false,"properties":{{"device.class":"filter","device.api":"alsa"}}}}]"#)).unwrap()}
 #[test]fn default_physical_only(){let v=fixture(false);let x=select(&v,"internal.private.mic").unwrap();assert_eq!(x.id,2);assert!(!x.muted);let j=render(&x);assert!(!j.contains("PRIVATE"));assert!(!j.contains("internal.private.mic"));assert!(select(&v,"speaker.monitor").is_none());assert!(select(&v,"virtual").is_none());}
 #[test]fn explicit_and_revalidated(){
  let mute=Cell::new(false);let writes=RefCell::new(Vec::new());
  let read=||select(&fixture(mute.get()),"internal.private.mic");
  let x=read().unwrap();
  let write=|a:&[&str]|{writes.borrow_mut().push(a.join(" "));mute.set(a[2]=="1");Some(String::new())};
  assert!(!action_impl("2","0000000000000000","1",&read,&write));assert!(!action_impl("2",&x.token,"toggle",&read,&write));assert!(writes.borrow().is_empty());
  assert!(action_impl("2",&x.token,"1",&read,&write));assert!(action_impl("2",&x.token,"1",&read,&write));assert!(action_impl("2",&x.token,"0",&read,&write));
  assert_eq!(&*writes.borrow(),&["set-source-mute 2 1","set-source-mute 2 0"]);
 }
}
