// SPDX-License-Identifier: GPL-3.0-only
//! Verified KDE keyboard layout D-Bus API. Read current/layout list; select
//! only a freshly revalidated configured index after an explicit user click.
//! Night Light uses the existing KWin shortcut only; no inhibitor cookies.
use crate::{feeds::{parse,V},json};
use std::{process::{Command,Stdio},io::Read};
const KBD:&str="org.kde.keyboard";
const KBD_PATH:&str="/Layouts";
const KBD_I:&str="org.kde.KeyboardLayouts";
const KWIN:&str="org.kde.KWin";
const NL_PATH:&str="/org/kde/KWin/NightLight";
const NL_I:&str="org.kde.KWin.NightLight";
fn local_session()->bool{std::env::var("DBUS_SESSION_BUS_ADDRESS").ok().is_some_and(|s|!s.contains(';')&&(s.starts_with("unix:path=/")||s.starts_with("unix:abstract="))&&!s.chars().any(|c|c.is_control()))}
fn bus(a:&[&str])->Option<V>{
 if !local_session(){return None}
 let mut c=Command::new("/usr/bin/timeout").args(["--kill-after=0.2s","1.5s","/usr/bin/busctl","--user","--json=short","--timeout=1s","--auto-start=no"]).args(a).stdin(Stdio::null()).stdout(Stdio::piped()).stderr(Stdio::null()).spawn().ok()?;
 let mut b=Vec::new();let ok=c.stdout.take()?.take(65537).read_to_end(&mut b).is_ok();if !ok||b.len()>65536{let _=c.kill();let _=c.wait();return None}
 if !c.wait().ok()?.success(){return None}
 if b.is_empty(){Some(V::Null)}else{parse(std::str::from_utf8(&b).ok()?)}
}
fn call(method:&str,a:&[&str])->Option<V>{let mut cmd=vec!["call",KBD,KBD_PATH,KBD_I,method];cmd.extend_from_slice(a);bus(&cmd)}
fn val(v:&V)->Option<&V>{let d=v.get("data")?;d.arr().and_then(|a|a.first()).or(Some(d))}
fn num(v:&V)->Option<u32>{let n=v.num()?;(n>=0.0&&n<=u32::MAX as f64&&n.fract()==0.0).then_some(n as u32)}
fn label(s:&str)->String{s.chars().filter(|c|!c.is_control()).take(100).collect::<String>().trim().to_owned()}
fn token(i:usize,a:&str,b:&str,c:&str)->String{
 // Non-cryptographic identity of the selected list row to reject stale indices.
 let mut h=0xcbf29ce484222325u64;
 for s in [&i.to_string(),a,b,c]{for x in s.as_bytes().iter().chain(std::iter::once(&0)){h^=*x as u64;h=h.wrapping_mul(0x100000001b3)}}
 format!("{h:016x}")
}
#[derive(Clone,Debug)]
struct Layout { index:u32,short:String,display:String,long:String,token:String }
fn list(v:&V)->Option<Vec<Layout>>{
 if v.get("type")?.str()? != "a(sss)"{return None}
 // Verified Plasma 6.7 busctl representation: data:[[[short,display,long],...]]
 let data=v.get("data")?.arr()?;
 let rows=if data.len()==1&&data[0].arr().is_some_and(|a|a.first().map_or(true,|x|x.arr().is_some())){data[0].arr()?}else{data};
 if rows.len()>64{return None}
 let mut out=Vec::new();
 for (i,r) in rows.iter().enumerate(){let a=r.arr()?;if a.len()!=3{return None}
 let (s,d,l)=(a[0].str()?,a[1].str()?,a[2].str()?);
 if s.len()>1000||d.len()>1000||l.len()>1000{return None}
 out.push(Layout{index:i as u32,short:label(s),display:label(d),long:label(l),token:token(i,s,d,l)});
 }
 Some(out)
}
fn current(v:&V)->Option<u32>{if v.get("type")?.str()? !="u"{return None}num(val(v)?)}
pub fn state()->String{
 let unavailable=r#"{"available":false,"current":null,"layouts":[]}"#;
 let Some(l)=call("getLayoutsList",&[]).and_then(|v|list(&v))else{return unavailable.into()};
 let Some(i)=call("getLayout",&[]).and_then(|v|current(&v))else{return unavailable.into()};
 if !l.iter().any(|x|x.index==i){return unavailable.into()}
 let rows=l.iter().map(|x|format!(r#"{{"index":{},"short":{},"display":{},"long":{},"token":{}}}"#,x.index,json::string(&x.short),json::string(&x.display),json::string(&x.long),json::string(&x.token))).collect::<Vec<_>>().join(",");
 format!(r#"{{"available":true,"current":{i},"layouts":[{rows}]}}"#)
}
fn select(index:&str,fp:&str,mut io:impl FnMut(&str,&[&str])->Option<V>)->bool{
 let Some(i)=index.parse::<u32>().ok().filter(|i|*i<64)else{return false};
 if fp.len()!=16||!fp.bytes().all(|b|b.is_ascii_hexdigit()){return false}
 let Some(l)=io("getLayoutsList",&[]).and_then(|v|list(&v))else{return false};
 if !l.iter().any(|r|r.index==i&&r.token==fp){return false}
 let Some(before)=io("getLayout",&[]).and_then(|v|current(&v))else{return false};
 if before==i{return true}
 let Some(reply)=io("setLayout",&["u",&i.to_string()])else{return false};
 if val(&reply).and_then(V::boolean)==Some(false){return false}
 io("getLayout",&[]).and_then(|v|current(&v))==Some(i)
}
pub fn set(index:&str,fp:&str)->String{format!(r#"{{"ok":{}}}"#,select(index,fp,call))}
fn night_json(v:&V)->Option<String>{
 let data=val(v)?;
 let b=|k:&str|data.get(k)?.get("data")?.boolean();
 let n=|k:&str|num(data.get(k)?.get("data")?).filter(|x|*x>=1000&&*x<=10000);
 let available=b("available")?;let enabled=b("enabled")?;let inhibited=b("inhibited")?;let running=b("running")?;
 let btxt=|v:Option<bool>|v.map(|x|x.to_string()).unwrap_or("null".into());
 let ntxt=|v:Option<u32>|v.map(|x|x.to_string()).unwrap_or("null".into());
 Some(format!(r#"{{"available":{available},"enabled":{enabled},"inhibited":{inhibited},"running":{running},"currentTemperature":{},"targetTemperature":{},"daylight":{}}}"#,ntxt(n("currentTemperature")),ntxt(n("targetTemperature")),btxt(b("daylight"))))
}
pub fn nightlight()->String{
 bus(&["call",KWIN,NL_PATH,"org.freedesktop.DBus.Properties","GetAll","s",NL_I]).and_then(|v|night_json(&v)).unwrap_or(r#"{"available":false}"#.into())
}

const ACTION:&str="Toggle Night Color";
const ACCEL:&str="org.kde.kglobalaccel";
const COMP:&str="/component/kwin";
const COMP_I:&str="org.kde.kglobalaccel.Component";
fn accel_args<'a>(method:&'a str,tail:&[&'a str])->Vec<&'a str>{
 let mut args=vec!["call",ACCEL,COMP,COMP_I,method];args.extend_from_slice(tail);args
}
fn can_invoke(v:&V)->bool{
 if v.get("type").and_then(V::str)!=Some("s"){return false}
 let Some(xml)=val(v).and_then(V::str)else{return false};
 let Some(i)=xml.split_once("<interface name=\"org.kde.kglobalaccel.Component\">").and_then(|(_,s)|s.split_once("</interface>").map(|(a,_)|a))else{return false};
 let Some(m)=i.split_once("<method name=\"invokeShortcut\">").and_then(|(_,s)|s.split_once("</method>").map(|(a,_)|a))else{return false};
 let args:Vec<_>=m.split("<arg ").skip(1).filter_map(|s|s.split_once('>').map(|(a,_)|a)).collect();
 args.len()==2&&args.iter().all(|s|s.split_whitespace().any(|a|a=="type=\"s\""||a=="type=\"s\"/")&&s.split_whitespace().any(|a|a=="direction=\"in\""||a=="direction=\"in\"/"))
}
fn action_available(io:&mut impl FnMut(&[&str])->Option<V>)->bool{
 // Ask native daemon for the exact component path, then verify active and named action.
 let Some(v)=io(&["call",ACCEL,"/kglobalaccel","org.kde.KGlobalAccel","getComponent","s","kwin"])else{return false};
 if v.get("type").and_then(V::str)!=Some("o")||val(&v).and_then(V::str)!=Some(COMP){return false}
 let Some(v)=io(&accel_args("isActive",&[]))else{return false};
 if v.get("type").and_then(V::str)!=Some("b")||val(&v).and_then(V::boolean)!=Some(true){return false}
 let Some(introspect)=io(&["call",ACCEL,COMP,"org.freedesktop.DBus.Introspectable","Introspect"])else{return false};
 if !can_invoke(&introspect){return false}
 let Some(v)=io(&accel_args("shortcutNames",&["s","default"]))else{return false};
 if v.get("type").and_then(V::str)!=Some("as"){return false}
 let Some(data)=v.get("data").and_then(V::arr)else{return false};
 let a=if data.len()==1&&data[0].arr().is_some(){data[0].arr().unwrap_or(&[])}else{data};
 a.len()<=1024&&a.iter().filter(|x|x.str()==Some(ACTION)).count()==1
}
fn native_available(io:&mut impl FnMut(&[&str])->Option<V>)->bool{
 let Some(v)=io(&["call",KWIN,NL_PATH,"org.freedesktop.DBus.Properties","GetAll","s",NL_I])else{return false};
 if val(&v).and_then(|d|d.get("available")).and_then(|d|d.get("data")).and_then(V::boolean)!=Some(true){return false}
 action_available(io)
}
fn toggle_action(io:&mut impl FnMut(&[&str])->Option<V>)->bool{
 if !native_available(io){return false}
 // Never infer that aggregate inhibited means our own inhibit. Invoke the
 // exact native action the user chose ("Suspend/Resume"), not a requested state.
 io(&accel_args("invokeShortcut",&["ss",ACTION,"default"])).is_some()
}
pub fn nightlight_toggle_capability()->String{format!(r#"{{"available":{}}}"#,native_available(&mut bus))}
pub fn nightlight_toggle()->String{format!(r#"{{"ok":{}}}"#,toggle_action(&mut bus))}

#[cfg(test)]mod tests{
 use super::*;use std::cell::{Cell,RefCell};
 const FIX:&str=r#"{"type":"a(sss)","data":[[["us","","Английская (США)"],["ru","","Русская"]]]}"#;
 #[test]fn verified_payload(){let l=list(&parse(FIX).unwrap()).unwrap();assert_eq!(l.len(),2);assert_eq!(l[1].short,"ru");assert_eq!(current(&parse(r#"{"type":"u","data":[1]}"#).unwrap()),Some(1))}
 #[test]fn selection_checks_token_and_current(){let p=list(&parse(FIX).unwrap()).unwrap()[1].token.clone();let cur=Cell::new(0);let calls=RefCell::new(Vec::new());
 let io=|m:&str,a:&[&str]|{
 match m{"getLayoutsList"=>parse(FIX),"getLayout"=>parse(&format!(r#"{{"type":"u","data":[{}]}}"#,cur.get())),"setLayout"=>{calls.borrow_mut().push(a.join(" "));cur.set(a.get(1)?.parse().ok()?);parse(r#"{"type":"b","data":[true]}"#)},_=>None}};
 assert!(!select("1","0000000000000000",&io));assert!(!select("999",&p,&io));assert!(calls.borrow().is_empty());
 assert!(select("1",&p,&io));assert!(select("1",&p,&io));assert_eq!(&*calls.borrow(),&["u 1"]);
 }

 #[test]fn native_action_exact_and_fail_closed(){
   let calls=RefCell::new(Vec::new());
   let listed=Cell::new(true);let active=Cell::new(true);
   let mut io=|args:&[&str]|{
     let m=args.get(4)?;calls.borrow_mut().push(args.join("|"));
     match *m{
       "GetAll"=>parse(r#"{"type":"a{sv}","data":[{"available":{"data":true}}]}"#),
       "getComponent"=>parse(r#"{"type":"o","data":["/component/kwin"]}"#),
       "Introspect"=>parse(r#"{"type":"s","data":["<interface name=\"org.kde.kglobalaccel.Component\"><method name=\"invokeShortcut\"><arg type=\"s\" direction=\"in\"/><arg type=\"s\" direction=\"in\"/></method></interface>"]}"#),
       "isActive"=>parse(if active.get(){r#"{"type":"b","data":[true]}"#}else{r#"{"type":"b","data":[false]}"#}),
       "shortcutNames"=>parse(if listed.get(){r#"{"type":"as","data":[["Toggle Night Color","Other"]]}"#}else{r#"{"type":"as","data":[["Other"]]}"#}),
       "invokeShortcut"=>Some(V::Null),_=>None
     }
   };
   assert!(native_available(&mut io));assert!(!calls.borrow().iter().any(|s|s.contains("invokeShortcut")));
   listed.set(false);assert!(!toggle_action(&mut io));listed.set(true);
   active.set(false);assert!(!toggle_action(&mut io));active.set(true);
   assert!(toggle_action(&mut io));assert_eq!(calls.borrow().iter().filter(|s|s.ends_with("|invokeShortcut|ss|Toggle Night Color|default")).count(),1);
 }
 #[test]fn night_state_only(){let v=parse(r#"{"type":"a{sv}","data":[{"available":{"data":true},"enabled":{"data":true},"running":{"data":false},"inhibited":{"data":false},"currentTemperature":{"data":6500},"targetTemperature":{"data":4500},"daylight":{"data":true},"unknown":{"data":"private"}}]}"#).unwrap();let s=night_json(&v).unwrap();assert!(s.contains("\"targetTemperature\":4500"));assert!(!s.contains("private"))}
}
