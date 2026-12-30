// SPDX-License-Identifier: GPL-3.0-only
// Only portable appearance and launcher preferences. No secrets, history,
// local calendar paths, notification text, credentials, or opt-in data switches.
use crate::{feeds::{parse,V},json};
use std::{path::Path,fs::{self,OpenOptions},io::{Read,Write},collections::BTreeSet,os::unix::fs::OpenOptionsExt};
fn unhex(s:&str,limit:usize)->Option<String>{
 if s.len()>limit*2||s.len()%2!=0||!s.bytes().all(|c|c.is_ascii_hexdigit()){return None}
 String::from_utf8((0..s.len()).step_by(2).map(|i|u8::from_str_radix(&s[i..i+2],16)).collect::<Result<Vec<_>,_>>().ok()?).ok()
}
fn desktop_id(s:&str)->bool{
 !s.is_empty()&&s.len()<=160&&s.ends_with(".desktop")&&s.bytes().all(|b|b.is_ascii_alphanumeric()||b"._-+".contains(&b))&&!s.starts_with('.')
}
const ISLAND_IDS:&[&str]=&["ai","cpu","ram","clock","pill","dock","disk","gpu","network","battery","btbattery","weather","wallpaper","github","screentime","diskio","desktops","tray","showDesktop","layout"];
const ISLAND_ZONES:[&str;3]=["start","middle","end"];
fn island_keys(a:&V)->Option<Vec<&str>>{
 let mut keys=Vec::new();
 for x in a.arr()?{let k=x.str()?;if !ISLAND_IDS.contains(&k)||keys.contains(&k){return None}keys.push(k);}
 Some(keys)
}
fn canonical_groups(raw:&str,layout:&[&str])->Option<String>{
 if raw.len()>1024{return None}
 let a=parse(raw)?;
 let V::Obj(ref map)=a else{return None};
 if map.len()!=ISLAND_ZONES.len(){return None}
 let mut seen=BTreeSet::new();let mut rows=Vec::new();
 for zone in ISLAND_ZONES{
  let keys=island_keys(a.get(zone)?)?;
  for k in &keys{if !layout.contains(k)||!seen.insert(*k){return None}}
  rows.push(format!("{}:[{}]",json::string(zone),keys.iter().map(|x|json::string(x)).collect::<Vec<_>>().join(",")));
 }
 if seen.len()!=layout.len(){return None}
 Some(format!("{{{}}}",rows.join(",")))
}
fn normalize(input:&str)->Option<String>{
 let v=parse(input)?;if v.get("schema")?.num()?!=1.0{return None}
 let mode=v.get("themeMode")?.str()?;if !["auto","light","dark"].contains(&mode){return None}
 let accent=v.get("accent")?.str()?;if accent.len()!=7||!accent.starts_with('#')||!accent[1..].bytes().all(|b|b.is_ascii_hexdigit()){return None}
 let opacity=v.get("glassOpacity")?.num()?;if !(20.0..=95.0).contains(&opacity)||opacity.fract()!=0.0{return None}
 let auto=v.get("autoAccent")?.boolean()?;let animate=v.get("animate")?.boolean()?;
 let alt=v.get("altCalendar")?.str()?;if !["off","gregorian","persian","islamic","hebrew","chinese","vietnamese","korean"].contains(&alt){return None}
 let mut pins=Vec::new();
 for p in v.get("pinList")?.str()?.split(';').filter(|s|!s.is_empty()){
  let id=p.strip_prefix("applications:")?;if !desktop_id(id)||pins.len()>=24{return None}
  if !pins.contains(&id){pins.push(id)}
 }
 let mut assigned=BTreeSet::new();let mut folders=Vec::new();
 if let Some(array)=v.get("pinFolders").and_then(V::arr){
  if array.len()>12{return None}
  let mut names=BTreeSet::new();
  for folder in array{
   let name=folder.get("name")?.str()?.trim();if name.is_empty()||name.chars().count()>40||name.chars().any(|c|c.is_control())||!names.insert(name){return None}
   let mut apps=Vec::new();
   for id in folder.get("apps")?.arr()?.iter().map(V::str){let id=id?;if !desktop_id(id)||!pins.contains(&id)||!assigned.insert(id)||apps.len()>=24{return None}apps.push(json::string(id))}
   folders.push(format!(r#"{{"name":{},"apps":[{}]}}"#,json::string(name),apps.join(",")));
  }
 }
 let mut extra=String::new();
 for key in ["transparentPanel","wallpaperTint","calmMotion","dockMiddleClose","dockWheelCycle","dockGroupCycle","dockSeparateWindows","dockWheelVolume","desktopWheelSwitch","desktopClickOverview","respectPowerSaver","highContrast","macTypography","tasksForScreen","statusClock","statusWeather","statusNetwork","statusSound","statusBattery","statusBatteryWithWeather","statusMicrophone","statusCamera"]{
   if let Some(value)=v.get(key){extra.push_str(&format!(",\"{key}\":{}",value.boolean()?));}
 }
 for (key,allowed) in [("glassMode",&["live","wallpaper","solid"][..]),("animationSpeed",&["slow","normal","fast"][..]),("appDisplayMode",&["list","tiles"][..]),("primaryCalendar",&["gregorian","persian","islamic","hebrew"][..]),("glassBorderMode",&["normal","clear","off"][..]),("startSize",&["small","normal","large"][..]),("startBrowseMode",&["categories","alphabet"][..]),("weatherUnits",&["C","F"][..]),("calendarWeekStart",&["auto","monday","saturday","sunday"][..]),("panelMeterMode",&["full","compact","number"][..]),("gpuMeterMode",&["load","memory","temperature"][..]),("statusBatteryPercent",&["always","low","never"][..]),("startPlacement",&["middle","button","pill"][..]),("startButtonStyle",&["squares","smooth"][..])]{
   if let Some(value)=v.get(key){let x=value.str()?;if !allowed.contains(&x){return None}extra.push_str(&format!(",\"{key}\":{}",json::string(x)));}
 }
 for key in ["glassCorners","glassShadowStrength"]{
   if let Some(value)=v.get(key){let n=value.num()?;if !(0.0..=100.0).contains(&n)||n.fract()!=0.0{return None}
    extra.push_str(&format!(",\"{key}\":{}",n as i32));}
 }
 let mut layout=None;
 if let Some(value)=v.get("islandLayout"){
   let raw=value.str()?;if raw.len()>512{return None}let a=parse(raw)?;let keys=island_keys(&a)?;
   if !keys.contains(&"dock"){return None}
   let canonical=format!("[{}]",keys.iter().map(|x|json::string(x)).collect::<Vec<_>>().join(","));
   extra.push_str(&format!(",\"islandLayout\":{}",json::string(&canonical)));
   layout=Some(keys.iter().map(|k|k.to_string()).collect::<Vec<_>>());
 }
 // A grouped layout is one atomic preference: the mode, complete layout,
 // and exactly three ordered rows must agree. Old schema-1 files omit both.
 if v.get("islandGroupMode").is_some()||v.get("islandGroups").is_some(){
   let mode=v.get("islandGroupMode")?.boolean()?;
   let layout=layout.as_ref()?.iter().map(String::as_str).collect::<Vec<_>>();
   let raw=v.get("islandGroups")?.str()?;
   let groups=canonical_groups(raw,&layout)?;
   extra.push_str(&format!(",\"islandGroupMode\":{mode},\"islandGroups\":{}",json::string(&groups)));
 }
 for (key,allowed) in [("mainTilePrefs",&["wifi","bluetooth","audio","power","quiet","focus","theme","screenshot"][..]),("extraTilePrefs",&["vpn","hotspot","radio","nightlight","devices","keyboard","microphone"][..])]{
   if let Some(value)=v.get(key){let a=parse(value.str()?)?;let mut keys=Vec::new();for x in a.arr()?{let k=x.str()?;if !allowed.contains(&k)||keys.contains(&k){return None}keys.push(k);}let canonical=format!("[{}]",keys.iter().map(|x|json::string(x)).collect::<Vec<_>>().join(","));extra.push_str(&format!(",\"{key}\":{}",json::string(&canonical)));}
 }
 Some(format!(r#"{{"schema":1,"themeMode":{},"accent":{},"glassOpacity":{},"autoAccent":{auto},"animate":{animate},"pinList":{},"pinFolders":[{}],"altCalendar":{}{extra}}}"#,json::string(mode),json::string(accent),opacity as i32,json::string(&pins.iter().map(|p|format!("applications:{p}")).collect::<Vec<_>>().join(";")),folders.join(","),json::string(alt)))
}
fn path(token:&str)->Option<String>{
 let s=unhex(token,1024)?;let p=Path::new(&s);(p.is_absolute()&&p.extension().and_then(|s|s.to_str()).is_some_and(|s|s.eq_ignore_ascii_case("json"))).then_some(s)
}
pub fn export(path_token:&str,data_token:&str)->String{
 let work=||->Option<()>{
  let path=path(path_token)?;let content=normalize(&unhex(data_token,8192)?)?;
  let mut f=OpenOptions::new().create_new(true).write(true).mode(0o600).open(path).ok()?;
  f.write_all(content.as_bytes()).ok()?;f.write_all(b"\n").ok()?;Some(())
 };
 format!(r#"{{"ok":{}}}"#,work().is_some())
}
pub fn import(path_token:&str)->String{
 let work=||->Option<String>{
  let path=path(path_token)?;let md=fs::symlink_metadata(&path).ok()?;if !md.is_file()||md.len()>16384{return None}
  let mut s=String::new();fs::File::open(path).ok()?.take(16385).read_to_string(&mut s).ok()?;
  if s.len()>16384{return None}normalize(&s)
 };
 work().map(|s|format!(r#"{{"ok":true,"prefs":{s}}}"#)).unwrap_or(r#"{"ok":false}"#.into())
}
#[cfg(test)]mod tests{
 use super::*;
 const GOOD:&str=r##"{"schema":1,"themeMode":"light","accent":"#abcdef","glassOpacity":62,"autoAccent":false,"animate":true,"pinList":"applications:firefox.desktop;applications:org.kde.dolphin.desktop","pinFolders":[{"name":"Работа","apps":["firefox.desktop"]}],"altCalendar":"off","calendarFile":"/private/calendar.ics","notificationCodes":true}"##;
 #[test]fn allowlist(){let s=normalize(GOOD).unwrap();assert!(!s.contains("calendarFile")&&!s.contains("notificationCodes"));assert!(s.contains("Работа")&&s.contains("firefox.desktop"));assert!(normalize(&GOOD.replace("applications:firefox.desktop","file:///tmp/x.desktop")).is_none());assert!(normalize(&GOOD.replace("light","bad")).is_none());assert!(normalize(&GOOD.replace("62","99")).is_none());}
 #[test]fn new_layouts(){let s=GOOD.trim_end_matches('}').to_owned()+r#","islandLayout":"[\"dock\",\"layout\"]","primaryCalendar":"hebrew","mainTilePrefs":"[\"audio\"]","extraTilePrefs":"[\"keyboard\"]"}"#;let p=normalize(&s).unwrap();assert!(p.contains("primaryCalendar"));assert!(p.contains("mainTilePrefs"));assert!(normalize(&s.replace("keyboard","notallowed")).is_none());}
 #[test]fn visual_and_microphone_prefs(){let s=GOOD.trim_end_matches('}').to_owned()+r#","glassMode":"wallpaper","macTypography":true,"tasksForScreen":true,"dockTitleUnread":true,"extraTilePrefs":"[\"microphone\"]"}"#;let p=normalize(&s).unwrap();assert!(p.contains("wallpaper")&&p.contains("macTypography")&&p.contains("microphone"));assert!(!p.contains("dockTitleUnread"));assert!(normalize(&s.replace("wallpaper","invalid")).is_none());}
 fn with(extra:&str)->String{format!("{},{}{}",GOOD.trim_end_matches('}'),extra,"}")}
 const GROUPED:&str=r#""islandLayout":"[\"dock\",\"clock\",\"pill\",\"ai\"]","islandGroupMode":true,"islandGroups":"{\"start\":[\"dock\"],\"middle\":[\"pill\"],\"end\":[\"ai\",\"clock\"]}","glassCorners":42,"glassBorderMode":"clear","glassShadowStrength":70,"startSize":"small","startBrowseMode":"alphabet","weatherUnits":"F""#;
 #[test]fn portable_visual_roundtrip(){
   let s=with(GROUPED);let n=normalize(&s).unwrap();
   let v=parse(&n).unwrap();
   assert_eq!(v.get("islandGroupMode").unwrap().boolean(),Some(true));
   assert_eq!(v.get("islandGroups").unwrap().str(),Some(r#"{"start":["dock"],"middle":["pill"],"end":["ai","clock"]}"#));
   assert_eq!(v.get("glassCorners").unwrap().num(),Some(42.0));
   assert_eq!(v.get("glassShadowStrength").unwrap().num(),Some(70.0));
   for (k,value) in [("glassBorderMode","clear"),("startSize","small"),("startBrowseMode","alphabet"),("weatherUnits","F")]{assert_eq!(v.get(k).unwrap().str(),Some(value));}
   assert_eq!(normalize(&n).as_deref(),Some(n.as_str()));
   let disabled=normalize(&s.replace(r#""islandGroupMode":true"#,r#""islandGroupMode":false"#)).unwrap();
   assert_eq!(parse(&disabled).unwrap().get("islandGroupMode").unwrap().boolean(),Some(false));
   let old=parse(&normalize(GOOD).unwrap()).unwrap();
   for k in ["islandGroups","islandGroupMode","glassCorners","glassBorderMode","glassShadowStrength","startSize","startBrowseMode","weatherUnits"]{assert!(old.get(k).is_none());}
 }
 #[test]fn grouped_validation_strict(){
   let s=with(GROUPED);
   for (from,to) in [(r#"\"ai\",\"clock\""#,r#"\"ai\",\"ai\""#),(r#"\"ai\",\"clock\""#,r#"\"dock\",\"clock\""#),(r#"\"ai\",\"clock\""#,r#"\"clock\""#),(r#"\"ai\",\"clock\""#,r#"\"gpu\",\"clock\""#),(r#"\"ai\",\"clock\""#,r#"\"/private/path\",\"clock\""#),(r#"\"middle\""#,r#"\"extra\""#),(r#"\"middle\""#,r#"\"start\""#),(r#"\"dock\",\"clock\""#,r#"\"dock\",\"dock\""#),(r#""islandGroupMode":true"#,r#""islandGroupMode":"true""#),("islandGroupMode","missingMode"),("islandGroups","missingGroups"),("islandLayout","missingLayout")]{
     let changed=s.replace(from,to);assert_ne!(changed,s,"fixture {from}");assert!(normalize(&changed).is_none(),"accepted {from} -> {to}");
   }
 }
 #[test]fn visual_validation_and_privacy(){
   let s=with(GROUPED);
   for (from,to) in [(r#""glassCorners":42"#,r#""glassCorners":101"#),(r#""glassCorners":42"#,r#""glassCorners":3.5"#),(r#""glassShadowStrength":70"#,r#""glassShadowStrength":-1"#),(r#""glassShadowStrength":70"#,r#""glassShadowStrength":"70""#),(r#""glassBorderMode":"clear""#,r#""glassBorderMode":"opaque""#),(r#""startSize":"small""#,r#""startSize":"XL""#),(r#""startBrowseMode":"alphabet""#,r#""startBrowseMode":null"#),(r#""weatherUnits":"F""#,r#""weatherUnits":"K""#)]{
      assert!(normalize(&s.replace(from,to)).is_none());
   }
   let private=["aiAccount","aiStatusFile","provider","hiddenApps","recentApps","screenTimeHistory","weatherLocation","weatherEnabled","selectedNetworkDevice","selectedDiskDevice","clipboardEnabled","privacyIndicators","remoteUpdateUrl"];
   let extra=private.iter().map(|k|format!(r#"{k:?}:"PRIVATE_CANARY""#)).collect::<Vec<_>>().join(",");
   let n=normalize(&with(&format!("{GROUPED},{extra}"))).unwrap();
   assert!(!n.contains("PRIVATE_CANARY"));
   for k in private{assert!(!n.contains(k));}
 }
 #[test]fn portable_week_start(){
  for mode in ["auto","monday","saturday","sunday"]{
   let input=with(&format!(r#""calendarWeekStart":"{mode}""#));let output=normalize(&input).unwrap();
   assert_eq!(parse(&output).unwrap().get("calendarWeekStart").unwrap().str(),Some(mode));
  }
  assert!(normalize(&with(r#""calendarWeekStart":"friday""#)).is_none());
  assert!(normalize(&with(r#""calendarWeekStart":6"#)).is_none());
  assert!(parse(&normalize(GOOD).unwrap()).unwrap().get("calendarWeekStart").is_none());
 }
 const METER_START:&str=r#""panelMeterMode":"compact","gpuMeterMode":"memory","statusBatteryPercent":"low","startPlacement":"button","startButtonStyle":"smooth","statusClock":false,"statusWeather":true,"statusNetwork":false,"statusSound":true,"statusBattery":false,"statusBatteryWithWeather":true,"statusMicrophone":false,"statusCamera":true"#;
 const DISPLAY_BOOL:[&str;8]=["statusClock","statusWeather","statusNetwork","statusSound","statusBattery","statusBatteryWithWeather","statusMicrophone","statusCamera"];
 const DISPLAY_ENUMS:[(&str,&[&str]);5]=[("panelMeterMode",&["full","compact","number"]),("gpuMeterMode",&["load","memory","temperature"]),("statusBatteryPercent",&["always","low","never"]),("startPlacement",&["middle","button","pill"]),("startButtonStyle",&["squares","smooth"])];
 #[test]fn meter_start_portable_roundtrip_and_old(){
  let input=with(METER_START);let output=normalize(&input).unwrap();let restored=parse(&output).unwrap();
  for (key,value) in [("panelMeterMode","compact"),("gpuMeterMode","memory"),("statusBatteryPercent","low"),("startPlacement","button"),("startButtonStyle","smooth")]{assert_eq!(restored.get(key).unwrap().str(),Some(value));}
  for (key,value) in DISPLAY_BOOL.into_iter().zip([false,true,false,true,false,true,false,true]){assert_eq!(restored.get(key).unwrap().boolean(),Some(value));}
  assert_eq!(normalize(&output).as_deref(),Some(output.as_str()));
  let old=normalize(GOOD).unwrap();let old=parse(&old).unwrap();for key in DISPLAY_BOOL{assert!(old.get(key).is_none());}for (key,_) in DISPLAY_ENUMS{assert!(old.get(key).is_none());}
  for (key,values) in DISPLAY_ENUMS{for value in values{let output=normalize(&with(&format!(r#"{key:?}:{value:?}"#))).unwrap();assert_eq!(parse(&output).unwrap().get(key).unwrap().str(),Some(*value));}}
 }
 #[test]fn meter_start_portable_strict_and_private(){
  for (key,_) in DISPLAY_ENUMS {for value in [r#""picture""#,r#""file:///PRIVATE_CANARY.png""#,"null","false","12","{}"]{assert!(normalize(&with(&format!(r#"{key:?}:{value}"#))).is_none(),"accepted {key}: {value}");}}
  for key in DISPLAY_BOOL{for value in [r#""true""#,"1","null","[]"]{assert!(normalize(&with(&format!(r#"{key:?}:{value}"#))).is_none(),"accepted {key}: {value}");}}
  let n=normalize(&with(&format!(r#"{METER_START},"gpuMeterDevice":"PRIVATE_CANARY","startButtonPicture":"file:///PRIVATE_CANARY.png","wallpaperUndo":"PRIVATE_CANARY","wallpaperPath":"PRIVATE_CANARY","privacyIndicators":true"#))).unwrap();
  for k in ["PRIVATE_CANARY","gpuMeterDevice","startButtonPicture","wallpaperUndo","wallpaperPath","privacyIndicators"]{assert!(!n.contains(k));}
 }
 #[test]fn no_overwrite(){let d=std::env::temp_dir().join(format!("smooth-prefs-{}",std::process::id()));fs::create_dir_all(&d).unwrap();let f=d.join("prefs.json");let hex=|s:&str|s.as_bytes().iter().map(|b|format!("{b:02x}")).collect::<String>();let a=hex(&f.to_string_lossy());let b=hex(GOOD);assert!(export(&a,&b).contains("true"));assert!(import(&a).contains("true"));assert!(export(&a,&b).contains("false"));fs::remove_dir_all(d).unwrap();}
}
