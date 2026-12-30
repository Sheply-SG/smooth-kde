// SPDX-License-Identifier: GPL-3.0-only
//! Read-only device summaries. No mounting, ejecting, pairing, Bluetooth toggles,
//! remote probes or persistent configuration changes.
use crate::{feeds::{V,parse},json};
use std::{process::{Command,Stdio},io::Read};
fn run(prog:&str,args:&[&str])->Option<String>{
 let mut c=Command::new("/usr/bin/timeout").args(["--kill-after=1s","2s",prog]).args(args)
 .env("LC_ALL","C").stdin(Stdio::null()).stdout(Stdio::piped()).stderr(Stdio::null()).spawn().ok()?;
 let mut b=Vec::new();let ok=c.stdout.take()?.take(1024*1024+1).read_to_end(&mut b).is_ok();let status=c.wait().ok()?;
 if !ok||b.len()>1024*1024||!status.success(){return None}String::from_utf8(b).ok()
}
fn label(s:&str)->String{s.chars().filter(|c|!c.is_control()).take(100).collect()}
fn flag(v:Option<&V>)->bool{v.and_then(V::boolean)==Some(true)||v.and_then(V::num)==Some(1.0)||v.and_then(V::str)==Some("1")}
fn disk_rows(v:&V)->Option<Vec<String>>{
 let mut out=Vec::new();for d in v.get("blockdevices")?.arr()?.iter().take(128){
  if !(flag(d.get("rm"))||flag(d.get("hotplug"))||d.get("tran").and_then(V::str)==Some("usb")){continue}
  let name=d.get("name").and_then(V::str).unwrap_or("Device");
  let size=d.get("size").and_then(V::num).filter(|x|*x>=0.0).map(|x|format!("{x:.0}")).unwrap_or("null".into());
  let mut parts=Vec::new();
  let children=d.get("children").and_then(V::arr).unwrap_or(&[]);
  for p in std::iter::once(d).chain(children.iter()).take(64){
   let mounted=p.get("mountpoints").and_then(V::arr).is_some_and(|a|a.iter().any(|x|x.str().is_some_and(|s|!s.is_empty())));
   let l=p.get("label").and_then(V::str).or_else(||p.get("name").and_then(V::str)).unwrap_or("Partition");
   let fs=p.get("fstype").and_then(V::str).unwrap_or("");let ps=p.get("size").and_then(V::num).filter(|x|*x>=0.0).map(|x|format!("{x:.0}")).unwrap_or("null".into());
   if p.get("fstype").and_then(V::str).is_some()||mounted||!std::ptr::eq(p,d){parts.push(format!(r#"{{"label":{},"filesystem":{},"bytes":{},"mounted":{mounted}}}"#,json::string(&label(l)),json::string(&label(fs)),ps));}
  }
  out.push(format!(r#"{{"name":{},"bytes":{size},"partitions":[{}]}}"#,json::string(&label(name)),parts.join(",")));
 }
 Some(out)
}
pub fn removable()->String{
 match run("/usr/bin/lsblk",&["--json","--bytes","--output","NAME,TYPE,SIZE,RM,HOTPLUG,TRAN,MOUNTPOINTS,LABEL,FSTYPE"]).and_then(|s|parse(&s)).and_then(|v|disk_rows(&v)){
 Some(rows)=>format!(r#"{{"available":true,"devices":[{}]}}"#,rows.join(",")),None=>r#"{"available":false,"devices":[]}"#.into()}
}
fn bluez_path(s:&str)->bool{
 // Only paths returned by BlueZ; restrict to exact /org/bluez/hciN/dev_XX_…
 let mut parts=s.split('/');if parts.next()!=Some("")||parts.next()!=Some("org")||parts.next()!=Some("bluez"){return false}
 let Some(h)=parts.next()else{return false};let Some(d)=parts.next()else{return false};
 h.strip_prefix("hci").is_some_and(|n|!n.is_empty()&&n.bytes().all(|b|b.is_ascii_digit()))&&d.strip_prefix("dev_").is_some_and(|v|v.len()==17&&v.bytes().enumerate().all(|(i,b)|if i%3==2{b==b'_'}else{b.is_ascii_hexdigit()}))&&parts.next().is_none()
}
fn device_key(path:&str)->String{
 let digest=path.bytes().fold(0xcbf29ce484222325u64,|h,b|(h^u64::from(b)).wrapping_mul(0x100000001b3));
 format!("bt-{digest:016x}")
}
fn property(path:&str,interface:&str,property:&str)->Option<V>{
 if !bluez_path(path){return None}
 let out=run("/usr/bin/busctl",&["--system","--auto-start=no","--timeout=1s","--json=short","get-property","org.bluez",path,interface,property])?;
 parse(&out)?.get("data").cloned()
}
pub fn bluetooth()->String{
 let Some(tree)=run("/usr/bin/busctl",&["--system","--auto-start=no","--timeout=1s","tree","--list","org.bluez"])else{return r#"{"available":false,"devices":[]}"#.into()};
 let mut out=Vec::new();for path in tree.lines().map(str::trim).filter(|p|bluez_path(p)).take(8){
  let Some(pct)=property(path,"org.bluez.Battery1","Percentage").and_then(|v|v.num()).filter(|n|(0.0..=100.0).contains(n))else{continue};
  let connected=property(path,"org.bluez.Device1","Connected").and_then(|v|v.boolean()).unwrap_or(false);if !connected{continue}
  let l=property(path,"org.bluez.Device1","Alias").and_then(|v|v.str().map(label)).unwrap_or("Bluetooth".into());
  // Avoid publishing raw addresses if alias defaults to MAC address.
  let l=if l.len()==17&&l.bytes().enumerate().all(|(i,b)|if i%3==2{b==b':'}else{b.is_ascii_hexdigit()}){"Bluetooth".into()}else{l};
  out.push(format!(r#"{{"key":{},"name":{},"battery":{pct:.0}}}"#,json::string(&device_key(path)),json::string(&l)));
 }
 format!(r#"{{"available":true,"devices":[{}]}}"#,out.join(","))
}
#[cfg(test)]mod tests{use super::*;
 #[test]fn removable_filter(){let d=parse(r#"{"blockdevices":[{"name":"sda","rm":false,"hotplug":false},{"name":"sdb","rm":false,"tran":"usb","size":500,"children":[{"name":"sdb1","fstype":"ext4","size":450,"mountpoints":["/private"]}]}]}"#).unwrap();let r=disk_rows(&d).unwrap();assert_eq!(r.len(),1);assert!(r[0].contains("mounted\":true"));assert!(!r[0].contains("/private"));}
 #[test]fn stable_keys(){let a="/org/bluez/hci0/dev_12_34_56_78_9A_BC";let b="/org/bluez/hci0/dev_12_34_56_78_9A_BD";assert_eq!(device_key(a),device_key(a));assert_ne!(device_key(a),device_key(b));assert_eq!(device_key(a).len(),19);assert!(!device_key(a).contains("12_34"));}
 #[test]fn validates_bluez_path(){assert!(bluez_path("/org/bluez/hci0/dev_12_34_56_78_9A_BC"));assert!(!bluez_path("/org/bluez/hci0/dev_12;rm"));assert!(!bluez_path("/org/bluez/hci0/dev_12_34_56_78_9A_BC/service0"));}
}
