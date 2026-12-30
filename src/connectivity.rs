// SPDX-License-Identifier: GPL-3.0-only
//! Explicit connectivity details. Cached NM access points only, existing
//! infrastructure Wi-Fi profiles only, paired BlueZ devices only. Native KDE
//! settings manage credentials, new connections, forgetting/pairing and
//! Bluetooth connection choices. No secret fields, no automatic mutations.
use crate::{feeds::{parse,V},json};
use std::{collections::{BTreeMap,BTreeSet},io::Read,process::{Command,Stdio},time::{Duration,Instant}};
const NM:&str="/usr/bin/nmcli";
const BUS:&str="/usr/bin/busctl";
fn run(program:&str,args:&[&str],long:bool)->Option<String>{
 let timeout=if long{"14s"}else{"1.5s"};
 let mut c=Command::new("/usr/bin/timeout").args(["--kill-after=1s",timeout,program]).args(args)
 .env("LC_ALL","C").stdin(Stdio::null()).stdout(Stdio::piped()).stderr(Stdio::null()).spawn().ok()?;
 let mut buf=Vec::new();let ok=c.stdout.take()?.take(131073).read_to_end(&mut buf).is_ok();
 if !ok||buf.len()>131072{let _=c.kill();let _=c.wait();return None}
 c.wait().ok()?.success().then(||String::from_utf8(buf).ok()).flatten()
}
fn nm(args:&[&str])->Option<String>{run(NM,args,false)}
fn nm_write(args:&[&str])->Option<String>{run(NM,args,true)}
fn uuid(s:&str)->bool{s.len()==36&&s.bytes().enumerate().all(|(i,b)|if [8,13,18,23].contains(&i){b==b'-'}else{b.is_ascii_hexdigit()})}
fn display(s:&str)->String{s.chars().filter(|c|!c.is_control()&&!matches!(*c,'\u{202a}'..='\u{202e}'|'\u{2066}'..='\u{2069}')).take(100).collect::<String>().trim().to_owned()}
fn escaped(s:&str)->Option<Vec<String>>{
 let mut out=vec![String::new()];let mut back=false;
 for c in s.chars(){
   if back{if !matches!(c,':'|'\\'){return None}out.last_mut()?.push(c);back=false}
   else if c=='\\'{back=true}
   else if c==':'{out.push(String::new())}
   else{out.last_mut()?.push(c)}
 }
 (!back).then_some(out)
}
fn wifi_type(s:&str)->bool{matches!(s,"wifi"|"802-11-wireless")}
fn wifi_radio(s:&str)->Option<bool>{match s.trim(){"enabled"=>Some(true),"disabled"=>Some(false),_=>None}}
fn boolean(v:Option<bool>)->String{v.map(|x|x.to_string()).unwrap_or("null".into())}
fn active_ids(raw:&str)->BTreeSet<String>{raw.lines().map(str::trim).filter(|s|uuid(s)).map(str::to_ascii_lowercase).collect()}
#[derive(Debug)]
struct Saved{uuid:String,name:String,active:bool}
fn saved_rows(raw:&str,active:&BTreeSet<String>,mut mode:impl FnMut(&str)->Option<String>)->Vec<Saved>{
 let mut out=Vec::new();let mut seen=BTreeSet::new();
 for line in raw.lines().take(128){
   let Some(a)=escaped(line)else{continue};if a.len()!=3||!uuid(&a[0])||!wifi_type(&a[1]){continue}
   let id=a[0].to_ascii_lowercase();if !seen.insert(id.clone()){continue}
   if mode(&id).as_deref().map(str::trim)!=Some("infrastructure"){continue}
   let name=display(&a[2]);out.push(Saved{active:active.contains(&id),uuid:id,name:if name.is_empty(){"Wi-Fi".into()}else{name}});
   if out.len()>=24{break}
 }
 out.sort_by(|a,b|b.active.cmp(&a.active).then(a.name.cmp(&b.name)).then(a.uuid.cmp(&b.uuid)));out
}
#[derive(Debug)]
struct Nearby{name:String,security:String,signal:u8,active:bool}
fn cached_rows(raw:&str)->Vec<Nearby>{
 let mut rows:BTreeMap<(String,String),Nearby>=BTreeMap::new();
 for line in raw.lines().take(256){
  let Some(p)=escaped(line)else{continue};if p.len()!=4||!matches!(p[0].trim(),""|"*"){continue}
  let name=display(&p[1]);if name.is_empty()||name=="--"{continue}
  let Ok(signal)=p[2].trim().parse::<u8>()else{continue};if signal>100{continue}
  let security=display(&p[3]);let active=p[0].trim()=="*";
  let key=(name.clone(),security.clone());
  let a=rows.entry(key).or_insert(Nearby{name,security,signal,active});a.signal=a.signal.max(signal);a.active|=active;
 }
 let mut rows=rows.into_values().collect::<Vec<_>>();rows.sort_by(|a,b|b.active.cmp(&a.active).then(b.signal.cmp(&a.signal)).then(a.name.cmp(&b.name)));rows.truncate(24);rows
}
fn wifi_state()->String{
 let enabled=nm(&["radio","wifi"]).as_deref().and_then(wifi_radio);
 let raw=nm(&["-t","-e","yes","-f","UUID,TYPE,NAME","connection","show"]);
 let active=nm(&["-t","-e","yes","-f","UUID","connection","show","--active"]);
 let available=raw.is_some()&&active.is_some();
 let began=Instant::now();let mut queries=0;let mut partial=false;
 let rows=if let (Some(raw),Some(active))=(raw,active){
  saved_rows(&raw,&active_ids(&active),|id|{if began.elapsed()>Duration::from_secs(3)||queries>=24{partial=true;return None}queries+=1;let v=nm(&["-g","802-11-wireless.mode","connection","show","uuid",id]);if v.is_none(){partial=true}v})
 }else{Vec::new()};
 let nearby=if enabled==Some(true){nm(&["-t","-e","yes","-f","IN-USE,SSID,SIGNAL,SECURITY","device","wifi","list","--rescan","no"])}else{None};
 let nearby_available=nearby.is_some();
 let aps=nearby.map(|s|cached_rows(&s)).unwrap_or_default();
 let profiles=rows.iter().map(|r|format!(r#"{{"uuid":{},"name":{},"active":{}}}"#,json::string(&r.uuid),json::string(&r.name),r.active)).collect::<Vec<_>>().join(",");
 let aps=aps.iter().map(|r|format!(r#"{{"name":{},"security":{},"signal":{},"active":{}}}"#,json::string(&r.name),json::string(&r.security),r.signal,r.active)).collect::<Vec<_>>().join(",");
 format!(r#"{{"available":{available},"enabled":{},"partial":{partial},"nearby_available":{nearby_available},"profiles":[{profiles}],"nearby":[{aps}]}}"#,boolean(enabled))
}
fn wifi_profile_action(id:&str,want:&str,mut read:impl FnMut(&[&str])->Option<String>,mut write:impl FnMut(&[&str])->Option<String>)->bool{
 if !uuid(id)||!matches!(want,"up"|"down"){return false}
 let id=id.to_ascii_lowercase();
 if read(&["radio","wifi"]).as_deref().and_then(wifi_radio)!=Some(true){return false}
 if !read(&["-g","connection.type","connection","show","uuid",&id]).as_deref().is_some_and(|s|wifi_type(s.trim())){return false}
 if read(&["-g","802-11-wireless.mode","connection","show","uuid",&id]).as_deref().map(str::trim)!=Some("infrastructure"){return false}
 let args=["-t","-e","yes","-f","UUID","connection","show","--active"];
 let Some(active)=read(&args)else{return false};let expected=want=="up";
 if active_ids(&active).contains(&id)==expected{return true}
 // No --ask, secrets, connection modification, persistence or autoconnect changes.
 if write(&["--wait","10","connection",want,"uuid",&id]).is_none(){return false}
 read(&args).map(|s|active_ids(&s).contains(&id)==expected).unwrap_or(false)
}
pub fn wifi_profile(id:&str,want:&str)->String{format!(r#"{{"ok":{}}}"#,wifi_profile_action(id,want,nm,nm_write))}
fn bluez_path(s:&str)->bool{
 let mut parts=s.split('/');if parts.next()!=Some("")||parts.next()!=Some("org")||parts.next()!=Some("bluez"){return false}
 let Some(h)=parts.next()else{return false};let Some(d)=parts.next()else{return false};
 h.strip_prefix("hci").is_some_and(|n|!n.is_empty()&&n.len()<5&&n.bytes().all(|b|b.is_ascii_digit()))&&d.strip_prefix("dev_").is_some_and(|v|v.len()==17&&v.bytes().enumerate().all(|(i,b)|if i%3==2{b==b'_'}else{b.is_ascii_hexdigit()}))&&parts.next().is_none()
}
fn property(path:&str,interface:&str,prop:&str)->Option<V>{
 if !bluez_path(path){return None}
 let text=run(BUS,&["--system","--auto-start=no","--timeout=1s","--json=short","get-property","org.bluez",path,interface,prop],false)?;
 parse(&text)?.get("data").cloned()
}
fn mac(s:&str)->bool{s.len()==17&&s.bytes().enumerate().all(|(i,b)|if i%3==2{matches!(b,b':'|b'_')}else{b.is_ascii_hexdigit()})}
fn paired_rows(tree:&str,mut get:impl FnMut(&str,&str,&str)->Option<V>)->Vec<String>{
 let mut out=Vec::new();let mut seen=BTreeSet::new();
 for path in tree.lines().map(str::trim).filter(|s|bluez_path(s)).take(24){
   if !seen.insert(path){continue}
   if get(path,"org.bluez.Device1","Paired").and_then(|v|v.boolean())!=Some(true){continue}
   let connected=get(path,"org.bluez.Device1","Connected").and_then(|v|v.boolean());
   let name=get(path,"org.bluez.Device1","Alias").and_then(|v|v.str().map(display)).filter(|s|!s.is_empty()&&!mac(s)).unwrap_or("Bluetooth".into());
   let battery=if connected==Some(true){get(path,"org.bluez.Battery1","Percentage").and_then(|v|v.num()).filter(|n|(0.0..=100.0).contains(n)&&n.fract()==0.0)}else{None};
   out.push(format!(r#"{{"name":{},"connected":{},"battery":{}}}"#,json::string(&name),boolean(connected),json::number(battery)));
   if out.len()>=12{break}
 }
 out
}
fn bluetooth_state()->String{
 let Some(tree)=run(BUS,&["--system","--auto-start=no","--timeout=1s","tree","--list","org.bluez"],false)else{return r#"{"available":false,"partial":false,"devices":[]}"#.into()};
 let began=Instant::now();let mut partial=false;
 let rows=paired_rows(&tree,|p,i,k|{if began.elapsed()>Duration::from_secs(4){partial=true;return None}property(p,i,k)});
 format!(r#"{{"available":true,"partial":{partial},"devices":[{}]}}"#,rows.join(","))
}
pub fn state(which:&str)->String{match which{"wifi"=>wifi_state(),"bluetooth"=>bluetooth_state(),_=>r#"{"available":false}"#.into()}}
#[cfg(test)]mod tests{
 use super::*;use std::cell::{Cell,RefCell};
 const U:&str="01234567-abcd-0123-4567-abcdefabcdef";
 const U2:&str="11234567-abcd-0123-4567-abcdefabcdef";
 const U3:&str="21234567-abcd-0123-4567-abcdefabcdef";
 #[test]fn cached_no_raw_addresses(){let rows=cached_rows("*:Coffee\\:Shop:70:WPA2\n:Coffee\\:Shop:90:WPA2\n:Guest:40:--\n:Bad:255:WPA3\n:--:70:WPA2\n");assert_eq!(rows.len(),2);assert_eq!(rows[0].name,"Coffee:Shop");assert_eq!(rows[0].signal,90);assert!(rows[0].active)}
 #[test]fn saved_wifi_only(){let raw=format!("{U}:wifi:Home\n{U2}:wifi:Hotspot\n{U3}:vpn:VPN");let rows=saved_rows(&raw,&active_ids(U),|u|Some(if u==U{"infrastructure"}else{"ap"}.into()));assert_eq!(rows.len(),1);assert!(rows[0].active)}
 #[test]fn invalid_id_never_reads_or_writes(){assert!(!wifi_profile_action("--help","up",|_|panic!(),|_|panic!()));assert!(!wifi_profile_action(U,"delete",|_|panic!(),|_|panic!()))}
 #[test]fn wrong_type_mode_and_radio_never_writes(){
  for (radio,typ,mode) in [("disabled","wifi","infrastructure"),("enabled","vpn","infrastructure"),("enabled","wifi","ap"),("enabled","wifi","unknown")]{
   assert!(!wifi_profile_action(U,"up",|args|match args[0]{"radio"=>Some(radio.into()),"-g" if args[1]=="connection.type"=>Some(typ.into()),"-g"=>Some(mode.into()),_=>None},|_|panic!("unsafe write")))
  }
 }
 #[test]fn explicit_profile_action_rechecks(){
  let active=Cell::new(false);let writes=RefCell::new(Vec::new());
  let read=|args:&[&str]|match args[0]{"radio"=>Some("enabled".into()),"-g" if args[1]=="connection.type"=>Some("wifi".into()),"-g"=>Some("infrastructure".into()),"-t"=>Some(if active.get(){U}else{""}.into()),_=>None};
  let write=|args:&[&str]|{writes.borrow_mut().push(args.join(" "));active.set(args[3]=="up");Some("ok".into())};
  assert!(wifi_profile_action(U,"up",read,write));assert!(wifi_profile_action(U,"up",read,write));assert!(wifi_profile_action(U,"down",read,write));
  assert_eq!(writes.into_inner(),[format!("--wait 10 connection up uuid {U}"),format!("--wait 10 connection down uuid {U}")]);
 }
 #[test]fn failure_readback_not_success(){assert!(!wifi_profile_action(U,"up",|args|match args[0]{"radio"=>Some("enabled".into()),"-g" if args[1]=="connection.type"=>Some("wifi".into()),"-g"=>Some("infrastructure".into()),"-t"=>Some("".into()),_=>None},|_|Some("ok".into())))}
 #[test]fn paired_only_battery_and_scrub_mac(){
  let a="/org/bluez/hci0/dev_12_34_56_78_9A_BC";let b="/org/bluez/hci0/dev_12_34_56_78_9A_BD";let c="/org/bluez/hci0/dev_12_34_56_78_9A_BE";let tree=format!("{a}\n{b}\n{c}\n{c}/service0");
  let rows=paired_rows(&tree,|p,_,k|{let v=match k{"Paired"=>if p==c{"false"}else{"true"},"Connected"=>if p==a{"true"}else{"false"},"Alias"=>if p==a{r#""Headphones""#}else{r#""12:34:56:78:9A:BD""#},"Percentage"=>{assert_eq!(p,a);"87"},_=>panic!()};parse(v)});
  assert_eq!(rows.len(),2);assert!(rows[0].contains("87"));assert!(rows[1].contains("Bluetooth"));assert!(!rows.join("").contains("12:34"));assert!(!rows.join("").contains("dev_"));
 }
}
