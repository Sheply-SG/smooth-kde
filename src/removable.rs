// SPDX-License-Identifier: GPL-3.0-only
//! Explicit UDisks operations on revalidated removable drives only.
//! No forced unmount, no privilege escalation, no system/encrypted/RAID/swap,
//! no automatic mount/eject, no paths accepted from UI, no raw IDs/paths emitted.
use crate::{feeds::{parse,V},json};
use std::{process::{Command,Stdio},io::Read,collections::BTreeMap,path::{Path,Component}};
const U:&str="org.freedesktop.UDisks2";
const ROOT:&str="/org/freedesktop/UDisks2";
const DRIVE:&str="org.freedesktop.UDisks2.Drive";
const BLOCK:&str="org.freedesktop.UDisks2.Block";
const FS:&str="org.freedesktop.UDisks2.Filesystem";
const LIMIT:usize=768*1024;
fn bus(a:&[&str],long:bool)->Option<V>{
 let (timeout,wait)=if long{("13s","--timeout=11s")}else{("2s","--timeout=1s")};
 let mut c=Command::new("/usr/bin/timeout").args(["--kill-after=1s",timeout,"/usr/bin/busctl","--system","--json=short",wait,"--auto-start=no"]).args(a)
 .env_remove("DBUS_SYSTEM_BUS_ADDRESS").env("LC_ALL","C").stdin(Stdio::null()).stdout(Stdio::piped()).stderr(Stdio::null()).spawn().ok()?;
 let mut b=Vec::new();let ok=c.stdout.take()?.take((LIMIT+1)as u64).read_to_end(&mut b).is_ok();
 if !ok||b.len()>LIMIT{let _=c.kill();let _=c.wait();return None}
 if !c.wait().ok()?.success(){return None}
 if b.is_empty(){Some(V::Null)}else{parse(std::str::from_utf8(&b).ok()?)}
}
fn managed()->Option<V>{bus(&["call",U,ROOT,"org.freedesktop.DBus.ObjectManager","GetManagedObjects"],false)}
fn val(v:&V)->Option<&V>{v.get("data")}
fn p<'a>(v:&'a V,k:&str)->Option<&'a V>{val(v.get(k)?)}
fn s<'a>(v:&'a V,k:&str)->Option<&'a str>{p(v,k)?.str()}
fn b(v:&V,k:&str)->Option<bool>{p(v,k)?.boolean()}
fn n(v:&V,k:&str)->Option<u64>{let x=p(v,k)?.num()?;(x>=0.0&&x<=9_007_199_254_740_991.0&&x.fract()==0.0).then_some(x as u64)}
fn label(s:&str)->String{s.chars().filter(|c|!c.is_control()).take(100).collect::<String>().trim().to_owned()}
fn object_path(v:&str,prefix:&str)->bool{
 if v.len()>512{return false}
 v.strip_prefix(prefix).is_some_and(|x|!x.is_empty()&&x.bytes().all(|c|c.is_ascii_alphanumeric()||c==b'_'))
}
fn token(kind:&str,fields:&[&str])->String{
 let mut h=0xcbf29ce484222325u64;for x in std::iter::once(&kind).chain(fields.iter()){for b in x.bytes().chain(std::iter::once(0)){h^=b as u64;h=h.wrapping_mul(0x100000001b3)}}format!("{h:016x}")
}
fn valid_token(t:&str)->bool{t.len()==16&&t.bytes().all(|x|x.is_ascii_digit()||matches!(x,b'a'..=b'f'))}
fn mountpath(v:&V)->Option<String>{
 let a=v.arr()?;if a.is_empty()||a.len()>4096{return None}
 let mut bytes=Vec::with_capacity(a.len());
 for x in a{let n=x.num()?;if n.fract()!=0.0||!(0.0..=255.0).contains(&n){return None}bytes.push(n as u8)}
 if bytes.last()!=Some(&0){return None}bytes.pop();if bytes.contains(&0){return None}
 String::from_utf8(bytes).ok()
}
fn safe_mountpath(s:&str)->bool{
 let path=Path::new(s);
 if s.len()>4096||s.chars().any(|c|c.is_control())||!path.is_absolute()||s.contains("//")||s.split('/').any(|p|matches!(p,"."|".."))||!path.components().all(|c|matches!(c,Component::RootDir|Component::Normal(_))){return false}
 // Never open/unmount the system root, /home, /boot, arbitrary configured
 // mounts, etc. UDisks's normal desktop mount locations only.
 let a=s.split('/').filter(|x|!x.is_empty()).collect::<Vec<_>>();
 (a.len()>=2&&a[0]=="media")||(a.len()>=3&&a[0]=="run"&&a[1]=="media")
}
fn mounts(v:&V)->Option<Vec<String>>{p(v,"MountPoints")?.arr()?.iter().map(mountpath).collect()}
fn object_map(v:&V)->Option<&BTreeMap<String,V>>{
 if v.get("type")?.str()? !="a{oa{sa{sv}}}"{return None}
 match val(v)?.arr()?.first()?{V::Obj(m)if m.len()<=1024=>Some(m),_=>None}
}
#[derive(Clone,Debug)]
struct Part{token:String,path:String,label:String,bytes:u64,fs:String,mounts:Vec<String>,safe:bool}
#[derive(Clone,Debug)]
struct Device{token:String,path:String,name:String,bytes:u64,parts:Vec<Part>,safe:bool,ejectable:bool,poweroff:bool,media_available:Option<bool>}
fn eligible(d:&V)->bool{
 b(d,"Removable")==Some(true)||b(d,"MediaRemovable")==Some(true)||s(d,"ConnectionBus")==Some("usb")
}
fn block_safe(v:&V)->bool{
 // Fail closed on unknown HintSystem/HintIgnore and relationships. Never
 // operate on swap, crypto, LVM, RAID, ZFS or devices hidden by UDisks.
 b(v,"HintSystem")==Some(false)&&b(v,"HintIgnore")==Some(false)&&
 ["CryptoBackingDevice","MDRaid","MDRaidMember"].iter().all(|k|s(v,k)==Some("/"))&&
 matches!(s(v,"IdUsage"),Some(""|"filesystem"))&&
 !matches!(s(v,"IdType"),Some("swap"|"crypto_LUKS"|"LVM2_member"|"linux_raid_member"|"zfs_member"))
}
fn snapshot(v:&V)->Option<Vec<Device>>{
 let m=object_map(v)?;let mut devices=Vec::new();
 for (path,interfaces) in m{
  if !object_path(path,"/org/freedesktop/UDisks2/drives/"){continue}
  let Some(d)=interfaces.get(DRIVE)else{continue};if !eligible(d){continue}
  let size=n(d,"Size").unwrap_or(0);
  let identity=s(d,"Id").unwrap_or("");let serial=s(d,"Serial").unwrap_or("");let wwn=s(d,"WWN").unwrap_or("");
  let stamp=n(d,"TimeDetected").unwrap_or(0);let media_stamp=n(d,"TimeMediaDetected").unwrap_or(0);
  // Attachment/media timestamp contributes a fresh identity for identical
  // devices even when a cheap USB stick lacks a serial.
  let stable=stamp>0||!identity.is_empty()||!serial.is_empty()||!wwn.is_empty();
  let stamp_s=stamp.to_string();let media_s=media_stamp.to_string();let size_s=size.to_string();
  let dt=token("drive",&[path,identity,serial,wwn,&stamp_s,&media_s,&size_s]);
  let mut safe=stable;let mut parts=Vec::new();let mut blocks=0;
  let name=label(&format!("{} {}",s(d,"Vendor").unwrap_or(""),s(d,"Model").unwrap_or("")));
  for (bp,bi) in m{
   let Some(bl)=bi.get(BLOCK)else{continue};if s(bl,"Drive")!=Some(path.as_str()){continue}blocks+=1;
   if !object_path(bp,"/org/freedesktop/UDisks2/block_devices/")||!block_safe(bl){safe=false;continue}
   let Some(f)=bi.get(FS)else{continue};
   let usage=s(bl,"IdUsage")==Some("filesystem");
   let id=n(bl,"DeviceNumber");let psize=n(bl,"Size").unwrap_or(0);
   let Some(mounts)=mounts(f)else{safe=false;continue};
   // Mounted more than once or in nonstandard directories can't be safely
   // unmounted by this simplified client; native notifier fallback.
   let p_safe=usage&&id.is_some()&&mounts.len()<=1&&mounts.iter().all(|x|safe_mountpath(x));
   if !p_safe{safe=false}
   let id_s=id.unwrap_or(0).to_string();let ps=psize.to_string();
   let fs=s(bl,"IdType").unwrap_or("");
   let pt=token("filesystem",&[&dt,bp,&id_s,s(bl,"IdUUID").unwrap_or(""),s(bl,"Id").unwrap_or(""),fs,&ps]);
   let p_label=s(bl,"IdLabel").filter(|x|!x.is_empty()).map(label).unwrap_or_else(||qs_partition(parts.len()+1));
   parts.push(Part{token:pt,path:bp.clone(),label:p_label,bytes:psize,fs:label(fs),mounts,safe:p_safe});
  }
  if blocks==0{safe=false}
  // PowerOff can remove sibling USB LUNs. Require a reported nonempty sibling
  // identity and confirm no other drive shares it; otherwise native fallback.
  let sibling=s(d,"SiblingId").unwrap_or("");
  let single=!sibling.is_empty()&&!m.iter().any(|(q,x)|q!=path&&x.get(DRIVE).and_then(|v|s(v,"SiblingId"))==Some(sibling));
  let ejectable=b(d,"Ejectable")==Some(true);
  let poweroff=b(d,"CanPowerOff")==Some(true)&&single;
  devices.push(Device{token:dt,path:path.clone(),name:if name.is_empty(){"Removable drive".into()}else{name},bytes:size,parts,safe,ejectable,poweroff,media_available:b(d,"MediaAvailable")});
  if devices.len()>=32{break}
 }
 Some(devices)
}
fn qs_partition(n:usize)->String{format!("Partition {n}")}
fn can_eject(d:&Device)->bool{d.safe&&d.media_available!=Some(false)&&(d.ejectable||d.poweroff)&&d.parts.iter().all(|p|p.safe&&p.mounts.is_empty())}
fn render(devices:&[Device])->String{
 let ds=devices.iter().map(|d|{
  let ps=d.parts.iter().map(|p|format!(r#"{{"token":{},"label":{},"bytes":{},"filesystem":{},"mounted":{},"can_open":{},"can_unmount":{}}}"#,json::string(&p.token),json::string(&p.label),p.bytes,json::string(&p.fs),!p.mounts.is_empty(),d.safe&&p.safe,d.safe&&p.safe&&p.mounts.len()==1)).collect::<Vec<_>>().join(",");
  format!(r#"{{"token":{},"name":{},"bytes":{},"can_eject":{},"eject_method":{},"partitions":[{ps}]}}"#,json::string(&d.token),json::string(&d.name),d.bytes,can_eject(d),json::string(if d.ejectable{"eject"}else if d.poweroff{"poweroff"}else{"native"}))
 }).collect::<Vec<_>>().join(",");
 format!(r#"{{"available":true,"devices":[{ds}]}}"#)
}
pub fn state()->String{managed().and_then(|x|snapshot(&x)).map(|d|render(&d)).unwrap_or(r#"{"available":false,"devices":[]}"#.into())}
fn locate<'a>(ds:&'a[Device],t:&str)->Option<(&'a Device,&'a Part)>{
 let mut rows=ds.iter().flat_map(|d|d.parts.iter().map(move|p|(d,p))).filter(|(_,p)|p.token==t);
 let x=rows.next()?;if rows.next().is_some(){None}else{Some(x)}
}
fn find_drive<'a>(ds:&'a[Device],t:&str)->Option<&'a Device>{let mut a=ds.iter().filter(|d|d.token==t);let x=a.next()?;a.next().is_none().then_some(x)}
fn mounted_return(v:&V)->Option<&str>{val(v)?.str().or_else(||val(v)?.arr()?.first()?.str())}
fn result(code:&str,ok:bool)->String{format!(r#"{{"ok":{ok},"result":{}}}"#,json::string(code))}
fn mutate(path:&str,iface:&str,method:&str)->Option<V>{
 // Only called from a freshly validated device snapshot, never arbitrary path.
 // No 'force' option and no interactive privilege prompts.
 bus(&["call",U,path,iface,method,"a{sv}","1","auth.no_user_interaction","b","true"],true)
}
fn open_dir(p:&str)->bool{
 if !safe_mountpath(p)||!std::fs::symlink_metadata(p).is_ok_and(|m|m.is_dir()&&!m.file_type().is_symlink()){return false}
 // Canonical containment ensures an unexpected intermediate symlink cannot
 // turn a desktop mount path into a system location.
 if !std::fs::canonicalize(p).ok().and_then(|x|x.to_str().map(|x|safe_mountpath(x))).unwrap_or(false){return false}
 Command::new("/usr/bin/dolphin").args(["--",p]).stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::null()).spawn().is_ok()
}
fn action_impl(kind:&str,t:&str,mut read:impl FnMut()->Option<Vec<Device>>,mut write:impl FnMut(&str,&str,&str)->Option<V>,mut open:impl FnMut(&str)->bool)->String{
 if !valid_token(t)||!matches!(kind,"open"|"unmount"|"eject"){return result("invalid",false)}
 let Some(ds)=read()else{return result("unavailable",false)};
 if kind=="eject"{
  let Some(d)=find_drive(&ds,t).filter(|x|can_eject(x))else{return result("native_fallback_or_mounted",false)};
  let method=if d.ejectable{"Eject"}else{"PowerOff"};
  if write(&d.path,DRIVE,method).is_none(){return result("denied",false)}
  // PowerOff may remove the object; Eject may leave empty drive. Recheck.
  // Never claim a disappeared drive if inventory itself could not be read.
  let Some(after)=read()else{return result("accepted_not_confirmed",false)};
  let gone=if method=="PowerOff"{!after.iter().any(|x|x.path==d.path)}else{!after.iter().any(|x|x.path==d.path&&x.media_available!=Some(false)&&x.token==t)};
  if !gone{return result("accepted_not_confirmed",false)}
  return result("ejected",true)
 }
 let Some((d,p))=locate(&ds,t).filter(|(d,p)|d.safe&&p.safe)else{return result("stale_or_unsafe",false)};
 let dt=d.token.clone();
 if kind=="unmount"{
  if p.mounts.is_empty(){return result("unmounted",true)}
  if p.mounts.len()!=1||write(&p.path,FS,"Unmount").is_none(){return result("denied",false)}
  let confirmed=read().and_then(|rows|locate(&rows,t).map(|(d,p)|d.token==dt&&p.mounts.is_empty())).unwrap_or(false);
  return result(if confirmed{"unmounted"}else{"accepted_not_confirmed"},confirmed)
 }
 if p.mounts.len()==1{
  let path=&p.mounts[0];
  let ok=open(path);return result(if ok{"opened"}else{"open_failed"},ok)
 }
 let Some(v)=write(&p.path,FS,"Mount")else{return result("denied",false)};
 let Some(mp)=mounted_return(&v).filter(|x|safe_mountpath(x)).map(str::to_owned)else{return result("mounted_not_opened",false)};
 let confirmed=read().and_then(|rows|locate(&rows,t).map(|(d,p)|d.safe&&p.safe&&d.token==dt&&p.mounts.as_slice()==[mp.as_str()])).unwrap_or(false);
 if !confirmed{return result("mounted_not_opened",false)}
 let ok=open(&mp);result(if ok{"opened"}else{"mounted_not_opened"},ok)
}
pub fn action(kind:&str,t:&str)->String{action_impl(kind,t,||managed().and_then(|v|snapshot(&v)),mutate,open_dir)}
#[cfg(test)]mod tests{
 use super::*;use std::cell::{Cell,RefCell};
 fn fixture(mounted:bool,system:bool,sibling:bool)->V{
  let mp=if mounted{"[[47,109,101,100,105,97,47,117,47,117,115,98,0]]"}else{"[]"};
  let second=if sibling{r#","/org/freedesktop/UDisks2/drives/Other":{"org.freedesktop.UDisks2.Drive":{"SiblingId":{"data":"buspath"}}}"#}else{""};
  parse(&format!(r#"{{"type":"a{{oa{{sa{{sv}}}}}}","data":[{{
  "/org/freedesktop/UDisks2/drives/USB":{{"{DRIVE}":{{"Removable":{{"data":true}},"MediaRemovable":{{"data":true}},"ConnectionBus":{{"data":"usb"}},"TimeDetected":{{"data":1234}},"TimeMediaDetected":{{"data":1234}},"Size":{{"data":999}},"Id":{{"data":"PRIVATEID"}},"Serial":{{"data":"PRIVATESERIAL"}},"Vendor":{{"data":"Fixture"}},"Model":{{"data":"Stick"}},"Ejectable":{{"data":false}},"CanPowerOff":{{"data":true}},"SiblingId":{{"data":"buspath"}}}}}},
  "/org/freedesktop/UDisks2/block_devices/sdb1":{{"{BLOCK}":{{"Drive":{{"data":"/org/freedesktop/UDisks2/drives/USB"}},"HintSystem":{{"data":{system}}},"HintIgnore":{{"data":false}},"CryptoBackingDevice":{{"data":"/"}},"MDRaid":{{"data":"/"}},"MDRaidMember":{{"data":"/"}},"IdUsage":{{"data":"filesystem"}},"IdType":{{"data":"vfat"}},"IdLabel":{{"data":"Fixture disk"}},"IdUUID":{{"data":"PRIVATEUUID"}},"Size":{{"data":500}},"DeviceNumber":{{"data":123}}}},"{FS}":{{"MountPoints":{{"data":{mp}}}}}}}{second}
  }}]}}"#)).unwrap()
 }
 #[test]fn safe_mounts(){assert!(safe_mountpath("/media/u/usb"));assert!(safe_mountpath("/run/media/u/disk"));assert!(!safe_mountpath("/"));assert!(!safe_mountpath("/boot"));assert!(!safe_mountpath("/media/u/../../root"));assert!(!safe_mountpath("/media//u"))}
 #[test]fn privacy_and_drive_safety(){let d=snapshot(&fixture(true,false,false)).unwrap();let s=render(&d);assert!(s.contains("Fixture disk"));assert!(!s.contains("PRIVATE"));assert!(!s.contains("/media/"));assert!(!s.contains("block_devices"));assert!(d[0].safe&&!can_eject(&d[0]));assert!(!snapshot(&fixture(false,true,false)).unwrap()[0].safe);assert!(!can_eject(&snapshot(&fixture(false,false,true)).unwrap()[0]));assert!(can_eject(&snapshot(&fixture(false,false,false)).unwrap()[0]))}
 #[test]fn explicit_actions(){
  let mounted=Cell::new(false);let writes=RefCell::new(Vec::new());let opened=RefCell::new(Vec::new());
  let read=||snapshot(&fixture(mounted.get(),false,false));let initial=read().unwrap();let t=&initial[0].parts[0].token;
  let write=|p:&str,i:&str,m:&str|{writes.borrow_mut().push((p.to_owned(),i.to_owned(),m.to_owned()));match m{"Mount"=>{mounted.set(true);parse(r#"{"type":"s","data":["/media/u/usb"]}"#)},"Unmount"=>{mounted.set(false);Some(V::Null)},_=>None}};
  let open=|p:&str|{opened.borrow_mut().push(p.to_owned());true};
  assert!(action_impl("open","bad",&read,&write,&open).contains("false"));
  assert!(writes.borrow().is_empty());assert!(action_impl("open",t,&read,&write,&open).contains("\"ok\":true"));
  assert_eq!(opened.borrow().len(),1);assert!(action_impl("open",t,&read,&write,&open).contains("\"ok\":true"));assert_eq!(writes.borrow().len(),1);assert_eq!(opened.borrow().len(),2);
  assert!(action_impl("unmount",t,&read,&write,&open).contains("\"ok\":true"));assert!(action_impl("unmount",t,&read,&write,&open).contains("\"ok\":true"));
  assert_eq!(writes.borrow().len(),2);
 }
 #[test]fn eject_confirmation(){
  let gone=Cell::new(false);let d=snapshot(&fixture(false,false,false)).unwrap();let t=&d[0].token;
  let read=||if gone.get(){Some(vec![])}else{snapshot(&fixture(false,false,false))};
  let write=|_:&str,i:&str,m:&str|{assert_eq!(i,DRIVE);assert_eq!(m,"PowerOff");gone.set(true);Some(V::Null)};
  assert!(action_impl("eject",t,&read,&write,|_|false).contains("\"ok\":true"));
 }
}
