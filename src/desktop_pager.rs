// SPDX-License-Identifier: GPL-3.0-only
//! Explicit native KWin virtual desktop actions. No input grabbing or scripts.
//! KWin Plasma 6 VirtualDesktopManager D-Bus contract, org.kde.KWin.VirtualDesktopManager.xml.
use crate::{feeds::{parse,V},json};
use std::{process::{Command,Stdio},io::Read,time::Duration,thread};
const SERVICE:&str="org.kde.KWin";
const PATH:&str="/VirtualDesktopManager";
const IFACE:&str="org.kde.KWin.VirtualDesktopManager";
const MAX:usize=20;
#[derive(Clone,Debug,PartialEq,Eq)]
struct Snapshot{current:String,ids:Vec<String>}
fn uuid(s:&str)->bool{
 let s=if let Some(inner)=s.strip_prefix('{').and_then(|v|v.strip_suffix('}')){inner}else{s};
 s.len()==36&&s.bytes().enumerate().all(|(i,b)|if [8,13,18,23].contains(&i){b==b'-'}else{b.is_ascii_hexdigit()})
}
fn run(program:&str,args:&[&str])->Option<String>{
 let mut p=Command::new("/usr/bin/timeout").args(["--kill-after=1s","4s",program]).args(args).stdin(Stdio::null()).stdout(Stdio::piped()).stderr(Stdio::null()).spawn().ok()?;
 let mut out=Vec::new();let ok=p.stdout.take()?.take(65537).read_to_end(&mut out).is_ok();let status=p.wait().ok()?;
 if !ok||out.len()>65536||!status.success(){return None}String::from_utf8(out).ok()
}
fn bus(args:&[&str])->Option<String>{let mut a=vec!["--user","--timeout=2s","--json=short"];a.extend_from_slice(args);run("/usr/bin/busctl",&a)}
fn property(key:&str)->Option<V>{parse(&bus(&["get-property",SERVICE,PATH,IFACE,key])?)}
fn snapshot_from(current:&V,count:&V,desktops:&V)->Option<Snapshot>{
 let current=current.get("data")?.str()?.to_owned();
 let count=count.get("data")?.num()?;if count.fract()!=0.0||!(1.0..=MAX as f64).contains(&count)||!uuid(&current){return None}
 let rows=desktops.get("data")?.arr()?;if rows.len()!=count as usize{return None}
 let mut ids=Vec::new();for row in rows{let r=row.arr()?;if r.len()!=3{return None}let id=r[1].str()?;if !uuid(id)||ids.iter().any(|s|s==id){return None}ids.push(id.to_owned())}
 ids.contains(&current).then_some(Snapshot{current,ids})
}
fn snapshot()->Option<Snapshot>{
 let cur=property("current")?;let n=property("count")?;let list=property("desktops")?;
 let s=snapshot_from(&cur,&n,&list)?;
 // Reject a change while reading the non-atomic property snapshots.
 let again=property("current")?;let count=property("count")?;let list=property("desktops")?;
 (snapshot_from(&again,&count,&list)?==s).then_some(s)
}
fn validate(op:&str,expected_id:&str,expected_count:usize,s:&Snapshot)->bool{
 uuid(expected_id)&&s.current==expected_id&&expected_count==s.ids.len()&&
 match op{"add"=>expected_count<MAX,"remove"=>expected_count>1,_=>false}
}
fn verified(op:&str,before:&Snapshot,after:&Snapshot)->bool{
 match op{
 "add"=>after.ids.len()==before.ids.len()+1&&before.ids.iter().all(|i|after.ids.contains(i)),
 "remove"=>after.ids.len()+1==before.ids.len()&&!after.ids.contains(&before.current)&&before.ids.iter().filter(|i|*i!=&before.current).all(|i|after.ids.contains(i)),
 _=>false
 }
}
fn validate_switch(target:&str,expected_current:&str,count:usize,s:&Snapshot)->bool{
 uuid(target)&&uuid(expected_current)&&target!=expected_current&&s.current==expected_current&&
 (2..=MAX).contains(&count)&&count==s.ids.len()&&s.ids.iter().any(|id|id==target)
}
fn verified_switch(target:&str,before:&Snapshot,after:&Snapshot)->bool{
 after.current==target&&after.ids==before.ids
}
fn switch_desktop(target:&str,expected_current:&str,count:usize)->Result<&'static str,&'static str>{
 let before=snapshot().ok_or("native_desktops_unavailable")?;
 if !validate_switch(target,expected_current,count,&before){return Err("desktop_changed_or_limit")}
 // KWin's writable current property is the native UUID API; no shell or private pager module.
 bus(&["set-property",SERVICE,PATH,IFACE,"current","s",target]).ok_or("native_action_rejected")?;
 for _ in 0..5{
  if let Some(after)=snapshot(){
   if verified_switch(target,&before,&after){return Ok("switched")}
   // Never retry a mutation when a user or another app changes the desktop set/current.
   if after.ids!=before.ids||(after.current!=before.current&&after.current!=target){return Err("action_unconfirmed")}
  }
  thread::sleep(Duration::from_millis(100))
 }
 Err("action_unconfirmed")
}
fn mutation(op:&str,id:&str,count:usize)->Result<&'static str,&'static str>{
 let before=snapshot().ok_or("native_desktops_unavailable")?;
 if !validate(op,id,count,&before){return Err("desktop_changed_or_limit")}
 let cmd=if op=="add"{vec!["call",SERVICE,PATH,IFACE,"createDesktop","us"]}else{vec!["call",SERVICE,PATH,IFACE,"removeDesktop","s"]};
 let position=count.to_string();let mut args=cmd;
 if op=="add"{args.extend([position.as_str(),""])}else{args.push(id)}
 bus(&args).ok_or("native_action_rejected")?;
 for _ in 0..5{
  if snapshot().is_some_and(|after|verified(op,&before,&after)){return Ok(if op=="add"{"added"}else{"removed"})}
  thread::sleep(Duration::from_millis(100))
 }
 Err("action_unconfirmed")
}
pub fn action(args:&[&str])->String{
 let result=(||->Result<&'static str,&'static str>{
  match args{
   ["overview"]=>{let cmd=["--user","--timeout=2s","call","org.kde.kglobalaccel","/component/kwin","org.kde.kglobalaccel.Component","invokeShortcut","s","Overview"];run("/usr/bin/busctl",&cmd).map(|_|"requested").ok_or("overview_unavailable")},
   ["manage"]=>{Command::new("/usr/bin/kcmshell6").arg("kcm_kwin_virtualdesktops").stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::null()).spawn().map(|_|"requested").map_err(|_|"settings_unavailable")},
   ["switch",target,current,n]=>{
    if !uuid(target)||!uuid(current)||target==current||n.len()>2||!n.bytes().all(|b|b.is_ascii_digit()){return Err("invalid_request")}
    let count=n.parse::<usize>().ok().filter(|n|(2..=MAX).contains(n)).ok_or("invalid_request")?;
    switch_desktop(target,current,count)
   },
   [op,id,n] if matches!(*op,"add"|"remove")=>{
    if !uuid(id)||n.len()>2||!n.bytes().all(|b|b.is_ascii_digit()){return Err("invalid_request")}
    let count=n.parse::<usize>().ok().filter(|n|(1..=MAX).contains(n)).ok_or("invalid_request")?;
    mutation(op,id,count)
   },_=>Err("invalid_request")
  }
 })();
 match result{Ok(status)=>format!(r#"{{"ok":true,"status":{}}}"#,json::string(status)),Err(reason)=>format!(r#"{{"ok":false,"reason":{}}}"#,json::string(reason))}
}
#[cfg(test)]mod tests{
 use super::*;
 const A:&str="{aaaaaaaa-0000-0000-0000-000000000001}";
 const B:&str="{bbbbbbbb-0000-0000-0000-000000000002}";
 const C:&str="{cccccccc-0000-0000-0000-000000000003}";
 fn s(cur:&str,ids:&[&str])->Snapshot{Snapshot{current:cur.into(),ids:ids.iter().map(|s|s.to_string()).collect()}}
 #[test]fn ids_and_guard(){let snap=s(A,&[A,B]);assert!(uuid(A));assert!(!uuid("abc'"));assert!(!uuid(&A[1..]));assert!(validate("remove",A,2,&snap));assert!(!validate("remove",B,2,&snap));assert!(!validate("remove",A,1,&snap));assert!(!validate("remove",A,1,&s(A,&[A])));assert!(validate("add",A,2,&snap));assert!(!validate("add",A,20,&s(A,&[A;20])));}
 #[test]fn proof(){let before=s(A,&[A,B]);assert!(verified("remove",&before,&s(B,&[B])));assert!(!verified("remove",&before,&s(A,&[A])));assert!(verified("add",&before,&s(A,&[A,B,C])));assert!(!verified("add",&before,&s(A,&[A,C])));}
 #[test]fn dbus_json(){let c=parse(&format!(r#"{{"type":"s","data":"{A}"}}"#)).unwrap();let n=parse(r#"{"type":"u","data":2}"#).unwrap();let d=parse(&format!(r#"{{"type":"a(iss)","data":[[0,"{A}","Desk"],[1,"{B}","Desk 2"]]}}"#)).unwrap();assert_eq!(snapshot_from(&c,&n,&d),Some(s(A,&[A,B])));}
 #[test]fn switch_exact_guard(){let before=s(A,&[A,B]);assert!(validate_switch(B,A,2,&before));assert!(!validate_switch(C,A,2,&before));assert!(!validate_switch(B,B,2,&before));assert!(!validate_switch(B,A,3,&before));assert!(!validate_switch(A,A,2,&before));assert!(!validate_switch("bad",A,2,&before));assert!(!validate_switch(B,A,1,&s(A,&[A])));}
 #[test]fn switch_readback(){let before=s(A,&[A,B]);assert!(verified_switch(B,&before,&s(B,&[A,B])));assert!(!verified_switch(B,&before,&s(A,&[A,B])));assert!(!verified_switch(B,&before,&s(B,&[B,A])));assert!(!verified_switch(B,&before,&s(B,&[A,B,C])));}

}
