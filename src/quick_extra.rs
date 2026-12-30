// SPDX-License-Identifier: GPL-3.0-only
//! NetworkManager controls for existing user-selected profiles only. No
//! connection creation, modifications, secret reads, router access, raw WireGuard,
//! scanning, privilege elevation or automatic profile actions.
use crate::json;
use std::{process::{Command,Stdio},io::Read,time::{Instant,Duration},collections::BTreeSet};
const NM:&str="/usr/bin/nmcli";
fn run(args:&[&str],long:bool)->Option<String>{
 let timeout=if long{"14s"}else{"1.5s"};
 let mut c=Command::new("/usr/bin/timeout").args(["--kill-after=1s",timeout,NM]).args(args)
 .env("LC_ALL","C").stdin(Stdio::null()).stdout(Stdio::piped()).stderr(Stdio::null()).spawn().ok()?;
 let mut b=Vec::new();let ok=c.stdout.take()?.take(131073).read_to_end(&mut b).is_ok();
 if !ok||b.len()>131072{let _=c.kill();let _=c.wait();return None}
 if !c.wait().ok()?.success(){return None}
 String::from_utf8(b).ok()
}
fn nm_short(args:&[&str])->Option<String>{run(args,false)}
fn nm_long(args:&[&str])->Option<String>{run(args,true)}
fn uuid(s:&str)->bool{s.len()==36&&s.bytes().enumerate().all(|(i,b)|if [8,13,18,23].contains(&i){b==b'-'}else{b.is_ascii_hexdigit()})}
fn display(s:&str)->String{s.chars().filter(|c|!c.is_control()).take(100).collect::<String>().trim().to_owned()}
fn escaped(s:&str)->Option<Vec<String>>{
 // nmcli --terse --escape yes escapes ':' and '\'. Do not interpret as shell.
 let mut out=vec![String::new()];let mut back=false;
 for c in s.chars(){
   if back{if !matches!(c,':'|'\\'){return None}out.last_mut()?.push(c);back=false}
   else if c=='\\'{back=true}
   else if c==':'{out.push(String::new())}
   else{out.last_mut()?.push(c)}
 }
 (!back).then_some(out)
}
#[derive(Clone,Copy,Debug,PartialEq,Eq)]
enum Kind {Vpn,Wireguard,Hotspot}
impl Kind{
 fn parse(s:&str)->Option<Self>{Some(match s{"vpn"=>Self::Vpn,"wireguard"=>Self::Wireguard,"hotspot"=>Self::Hotspot,_=>return None})}
 fn wire(self)->&'static str{match self{Self::Vpn=>"vpn",Self::Wireguard=>"wireguard",Self::Hotspot=>"hotspot"}}
}
fn wifi(s:&str)->bool{matches!(s,"wifi"|"802-11-wireless")}
fn vpn_kind(s:&str)->Option<Kind>{match s{"vpn"=>Some(Kind::Vpn),"wireguard"=>Some(Kind::Wireguard),_=>None}}
#[derive(Debug)]
struct Row{uuid:String,name:String,kind:Kind,active:bool}
fn active_ids(s:&str)->BTreeSet<String>{s.lines().map(str::trim).filter(|s|uuid(s)).map(str::to_ascii_lowercase).collect()}
fn profile_rows(raw:&str,active:&BTreeSet<String>,mut mode:impl FnMut(&str)->Option<String>)->Vec<Row>{
 let mut out=Vec::new();let mut seen=BTreeSet::new();
 for line in raw.lines().take(128){
   let Some(a)=escaped(line)else{continue};if a.len()!=3||!uuid(&a[0]){continue}let id=a[0].to_ascii_lowercase();
   if !seen.insert(id.clone()){continue}
   let kind=vpn_kind(&a[1]).or_else(||if wifi(&a[1])&&mode(&id).as_deref().map(str::trim)==Some("ap"){Some(Kind::Hotspot)}else{None});
   let Some(kind)=kind else{continue};
   let name=display(&a[2]);out.push(Row{active:active.contains(&id),uuid:id,kind,name:if name.is_empty(){"NetworkManager".into()}else{name}});
   if out.len()>=32{break}
 }
 out
}
#[derive(Clone,Copy,Debug,PartialEq,Eq)]
enum Radio {On,Off,Mixed}
fn radio(raw:&str)->Option<Radio>{
 let a=escaped(raw.trim())?;
 if a.len()!=2{return None}
 match (a[0].as_str(),a[1].as_str()) {
 ("enabled","enabled")=>Some(Radio::On),("disabled","disabled")=>Some(Radio::Off),
 ("enabled","disabled")|("disabled","enabled")=>Some(Radio::Mixed),_=>None
 }
}
fn radio_name(r:Option<Radio>)->&'static str{match r{Some(Radio::On)=>"on",Some(Radio::Off)=>"off",Some(Radio::Mixed)=>"mixed",None=>"unavailable"}}
fn radio_read()->Option<Radio>{radio(&nm_short(&["-t","-f","WIFI,WWAN","radio","all"])?)}
pub fn state()->String{
 let r=radio_read();
 let raw=nm_short(&["-t","-e","yes","-f","UUID,TYPE,NAME","connection","show"]);
 let active=nm_short(&["-t","-e","yes","-f","UUID","connection","show","--active"]);
 let available=raw.is_some()&&active.is_some();
 let began=Instant::now();let mut limited=false;let mut wifi_queries=0;
 let rows=if let (Some(raw),Some(active))=(raw,active){
 profile_rows(&raw,&active_ids(&active),|id|{
  if began.elapsed()>Duration::from_secs(3)||wifi_queries>=24{limited=true;return None}
  wifi_queries+=1;nm_short(&["-g","802-11-wireless.mode","connection","show","uuid",id])
 })
 }else{Vec::new()};
 let rendered=rows.iter().map(|r|format!(r#"{{"uuid":{},"name":{},"kind":{},"active":{}}}"#,json::string(&r.uuid),json::string(&r.name),json::string(r.kind.wire()),r.active)).collect::<Vec<_>>().join(",");
 format!(r#"{{"available":{available},"partial":{limited},"radio":{},"profiles":[{rendered}]}}"#,json::string(radio_name(r)))
}
fn ok(x:bool)->String{format!(r#"{{"ok":{x}}}"#)}
// Dependency injection only for synthetic tests. There is no environment/path
// override in production: executable, arguments and selected properties fixed.
fn profile_action(kind:&str,id:&str,want:&str,mut read:impl FnMut(&[&str])->Option<String>,mut write:impl FnMut(&[&str])->Option<String>)->bool{
 let Some(kind)=Kind::parse(kind)else{return false};if !uuid(id)||!matches!(want,"up"|"down"){return false}
 let id=id.to_ascii_lowercase();
 let Some(t)=read(&["-g","connection.type","connection","show","uuid",&id])else{return false};
 let t=t.trim();
 let actual=vpn_kind(t).or_else(||if wifi(t)&&read(&["-g","802-11-wireless.mode","connection","show","uuid",&id]).as_deref().map(str::trim)==Some("ap"){Some(Kind::Hotspot)}else{None});
 if actual!=Some(kind){return false}
 let Some(active)=read(&["-t","-e","yes","-f","UUID","connection","show","--active"])else{return false};
 let already=active_ids(&active).contains(&id);
 if already==(want=="up"){return true}
 // No --ask, no sudo, no new profile; NetworkManager verifies auth itself.
 if write(&["--wait","10","connection",want,"uuid",&id]).is_none(){return false}
 // Confirm requested active state with an independent read.
 read(&["-t","-e","yes","-f","UUID","connection","show","--active"]).map(|s|active_ids(&s).contains(&id)==(want=="up")).unwrap_or(false)
}
pub fn profile(kind:&str,id:&str,want:&str)->String{ok(profile_action(kind,id,want,nm_short,nm_long))}
fn radio_action(want:&str,mut read:impl FnMut(&[&str])->Option<String>,mut write:impl FnMut(&[&str])->Option<String>)->bool{
 let expected=match want{"on"=>Radio::On,"off"=>Radio::Off,_=>return false};
 let args=["-t","-f","WIFI,WWAN","radio","all"];
 let Some(before)=read(&args).and_then(|s|radio(&s))else{return false};
 if before==expected{return true}
 if write(&["radio","all",want]).is_none(){return false}
 read(&args).and_then(|s|radio(&s))==Some(expected)
}
pub fn radio_set(want:&str)->String{ok(radio_action(want,nm_short,nm_short))}
fn launch(p:&str,args:&[&str])->bool{Command::new(p).args(args).stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::null()).spawn().is_ok()}
pub fn native(which:&str)->String{
 // Verified Plasma KCM / normal Dolphin entrypoints. User makes all actual
 // Night Light / mount / unmount / eject choices in the native UI.
 let done=match which{
 "nightlight"=>launch("/usr/bin/systemsettings",&["kcm_nightlight"])||launch("/usr/bin/kcmshell6",&["kcm_nightlight"]),
 "network"=>launch("/usr/bin/systemsettings",&["kcm_networkmanagement"])||launch("/usr/bin/kcmshell6",&["kcm_networkmanagement"]),
 "devices"=>launch("/usr/bin/dolphin",&[]),
 "notifications"=>launch("/usr/bin/kcmshell6",&["kcm_notifications"]),
 _=>false};
 ok(done)
}
#[cfg(test)]
mod tests{
 use super::*;use std::cell::{Cell,RefCell};
 const U:&str="01234567-abcd-0123-4567-abcdefabcdef";
 const U2:&str="11234567-abcd-0123-4567-abcdefabcdef";
 const U3:&str="21234567-abcd-0123-4567-abcdefabcdef";
 const U4:&str="31234567-abcd-0123-4567-abcdefabcdef";
 #[test]fn uuid_strict(){assert!(uuid(U));for s in ["--help","foo","01234567-xxxx-0123-4567-abcdefabcdef","01234567-abcd-0123-4567-abcdefabcdef;touch"]{assert!(!uuid(s))}}
 #[test]fn escaped_names(){assert_eq!(escaped(r"abc:vpn:a\:b\\c").unwrap(),["abc","vpn",r"a:b\c"]);assert!(escaped("x\\").is_none());assert!(escaped("x\\z").is_none())}
 #[test]fn only_vpn_wg_and_ap_profiles(){
 let raw=format!("{U}:vpn:VPN\n{U2}:wireguard:Name\n{U3}:wifi:AP\n{U4}:wifi:Client\nmalformed:vpn:X");
 let rows=profile_rows(&raw,&active_ids(U),|u|Some(if u==U3{"ap"}else{"infrastructure"}.into()));
 assert_eq!(rows.len(),3);assert!(rows[0].active);assert_eq!(rows[1].kind,Kind::Wireguard);assert_eq!(rows[2].kind,Kind::Hotspot)
 }
 #[test]fn explicit_profile_action_validates_and_confirms(){
 let active=Cell::new(false);let writes=RefCell::new(Vec::new());
 let read=|a:&[&str]|{
 if a.contains(&"connection.type"){Some("wireguard".into())}
 else if a.contains(&"--active"){Some(if active.get(){U}else{""}.into())}else{None}};
 let write=|a:&[&str]|{writes.borrow_mut().push(a.join(" "));active.set(a.contains(&"up"));Some(String::new())};
 assert!(!profile_action("vpn",U,"up",&read,&write));assert!(!profile_action("wireguard","--foo","up",&read,&write));assert!(writes.borrow().is_empty());
 assert!(profile_action("wireguard",U,"up",&read,&write));assert!(profile_action("wireguard",U,"up",&read,&write));
 assert!(profile_action("wireguard",U,"down",&read,&write));assert_eq!(&*writes.borrow(),&[format!("--wait 10 connection up uuid {U}"),format!("--wait 10 connection down uuid {U}")]);
 }
 #[test]fn hotspot_must_still_be_ap(){
 let writes=Cell::new(0);
 let read=|a:&[&str]|if a.contains(&"connection.type"){Some("802-11-wireless".into())}else if a.contains(&"802-11-wireless.mode"){Some("infrastructure".into())}else{Some(String::new())};
 assert!(!profile_action("hotspot",U,"up",read,|_|{writes.set(1);Some(String::new())}));assert_eq!(writes.get(),0)
 }
 #[test]fn radio_all_state_and_explicit_change(){
 assert_eq!(radio("enabled:disabled"),Some(Radio::Mixed));assert_eq!(radio("unknown:enabled"),None);
 let state=Cell::new(Radio::Mixed);let writes=Cell::new(0);
 let read=|_:&[&str]|Some(match state.get(){Radio::On=>"enabled:enabled",Radio::Off=>"disabled:disabled",_=>"enabled:disabled"}.into());
 let write=|a:&[&str]|{assert_eq!(a,["radio","all","off"]);writes.set(writes.get()+1);state.set(Radio::Off);Some(String::new())};
 assert!(!radio_action("bad",&read,&write));assert!(radio_action("off",&read,&write));assert!(radio_action("off",&read,&write));assert_eq!(writes.get(),1)
 }
}
