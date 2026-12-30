// SPDX-License-Identifier: GPL-3.0-only
use crate::json;
use std::{process::{Command,Stdio},time::{Instant,Duration},thread,io::Read,fs,env,path::PathBuf};
fn run(program:&str,args:&[&str])->Option<String>{
 let mut c=Command::new(program).args(args).env("LC_ALL","C").stdin(Stdio::null()).stdout(Stdio::piped()).stderr(Stdio::null()).spawn().ok()?;
 let deadline=Instant::now()+Duration::from_millis(650);
 loop{match c.try_wait(){Ok(Some(s))=>{if !s.success(){return None;}break;},Ok(None)if Instant::now()<deadline=>thread::sleep(Duration::from_millis(15)),_=>{let _=c.kill();let _=c.wait();return None;}}}
 let mut s=String::new();c.stdout.take()?.take(65536).read_to_string(&mut s).ok()?;Some(s.trim().to_owned())
}
fn launch(program:&str,args:&[&str])->bool{Command::new(program).args(args).stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::null()).spawn().is_ok()}
fn vol(s:&str)->Option<f64>{s.split_whitespace().nth(1)?.parse::<f64>().ok().map(|x|x*100.0)}
fn bright(s:&str)->Option<f64>{s.lines().next()?.split(',').nth(3)?.trim_end_matches('%').parse::<f64>().ok()}
fn bool_json(x:Option<bool>)->String{x.map(|x|x.to_string()).unwrap_or("null".into())}
// Full status remains the settings entrypoint; background panel status skips
// brightness/Wi-Fi/Bluetooth and any meter not currently needed.
const AUDIO:u8=1;const POWER:u8=2;const DISK:u8=4;const ALL:u8=7;
pub fn status()->String{status_scoped(ALL,true)}
pub fn panel_status(mask:u8)->Option<String>{if mask==0||mask>ALL{return None}Some(status_scoped(mask,false))}
fn status_scoped(mask:u8,details:bool)->String{
 let want=|bit|mask&bit!=0;
 let v=want(AUDIO).then(||run("wpctl",&["get-volume","@DEFAULT_AUDIO_SINK@"])).flatten();
 let b=details.then(||run("brightnessctl",&["-m"])).flatten();
 let wifi=details.then(||run("nmcli",&["radio","wifi"])).flatten().and_then(|x|match x.as_str(){"enabled"=>Some(true),"disabled"=>Some(false),_=>None});
 let bt=details.then(||run("bluetoothctl",&["show"])).flatten().and_then(|x|x.lines().find(|l|l.trim().starts_with("Powered:")).map(|l|l.trim().ends_with("yes")));
 let power=want(POWER).then(||run("powerprofilesctl",&["get"])).flatten().unwrap_or_default();
 let df=want(DISK).then(||run("df",&["-B1","--output=avail,pcent","/"])).flatten();
 let disk=df.as_deref().and_then(|s|s.lines().last()?.split_whitespace().nth(1)?.trim_end_matches('%').parse::<f64>().ok());
 let free=df.as_deref().and_then(|s|s.lines().last()?.split_whitespace().next()?.parse::<f64>().ok()).map(|b|b/1073741824.0);
 format!(r#"{{"volume":{},"muted":{},"brightness":{},"wifi":{},"bluetooth":{},"power":{},"disk":{},"disk_free_gib":{}}}"#,json::percent(v.as_deref().and_then(vol)),bool_json(v.as_ref().map(|s|s.contains("[MUTED]"))),json::percent(b.as_deref().and_then(bright)),bool_json(wifi),bool_json(bt),json::string(&power),json::percent(disk),json::number(free))
}
pub fn volume_state()->String{
 let v=run("wpctl",&["get-volume","@DEFAULT_AUDIO_SINK@"]);
 format!(r#"{{"volume":{},"muted":{}}}"#,json::percent(v.as_deref().and_then(vol)),bool_json(v.as_ref().map(|s|s.contains("[MUTED]"))))
}
pub fn action(a:&str,value:Option<&str>)->Result<(),String>{
 let ok=match a{
 "volume"=>{let v=value.and_then(|x|x.parse::<u8>().ok()).filter(|x|*x<=100).ok_or("Expected 0–100")?;run("wpctl",&["set-volume","@DEFAULT_AUDIO_SINK@",&format!("{v}%")]).is_some()},
 "mute"=>run("wpctl",&["set-mute","@DEFAULT_AUDIO_SINK@","toggle"]).is_some(),
 "brightness"=>{let v=value.and_then(|x|x.parse::<u8>().ok()).filter(|x|*x<=100&&*x>=5).ok_or("Expected 5–100")?;run("brightnessctl",&["set",&format!("{v}%")]).is_some()},
 "wifi-on"=>run("nmcli",&["radio","wifi","on"]).is_some(),"wifi-off"=>run("nmcli",&["radio","wifi","off"]).is_some(),
 "bluetooth-on"=>run("bluetoothctl",&["power","on"]).is_some(),"bluetooth-off"=>run("bluetoothctl",&["power","off"]).is_some(),
 "performance"|"balanced"|"power-saver"=>run("powerprofilesctl",&["set",a]).is_some(),
 "network"=>launch("kcmshell6",&["kcm_networkmanagement"])||launch("systemsettings",&[]),
 "bluetooth"=>launch("kcmshell6",&["kcm_bluetooth"])||launch("systemsettings",&[]),
 "desktop-effects"=>launch("kcmshell6",&["kcm_kwin_effects"]),
 "touchscreen-gestures"=>launch("kcmshell6",&["kcm_kwintouchscreen"]),
 "display"=>launch("kcmshell6",&["kcm_kscreen"])||launch("systemsettings",&[]),
 "sound"=>launch("kcmshell6",&["kcm_pulseaudio"])||launch("systemsettings",&[]),
 "nightlight"=>launch("kcmshell6",&["kcm_nightlight"])||launch("systemsettings",&[]),
 "color-picker"=>launch("kcolorchooser",&[]),
 "search"=>launch("krunner",&[]),"screenshot"=>launch("spectacle",&[]),"system"=>launch("systemsettings",&[]),
 "monitor"=>launch("plasma-systemmonitor",&[]),"calendar"=>launch("korganizer",&[]),
 "clipboard"=>["qdbus6","qdbus-qt6","qdbus"].iter().any(|p|run(p,&["org.kde.klipper","/klipper","org.kde.klipper.klipper.showKlipperPopupMenu"]).is_some()),
 "show-desktop"=>{let v=run("busctl",&["--user","get-property","org.kde.KWin","/KWin","org.kde.KWin","showingDesktop"]);match v.as_deref(){Some("b true")=>run("busctl",&["--user","call","org.kde.KWin","/KWin","org.kde.KWin","showDesktop","b","false"]).is_some(),Some("b false")=>run("busctl",&["--user","call","org.kde.KWin","/KWin","org.kde.KWin","showDesktop","b","true"]).is_some(),_=>false}},
 "overview"=>["qdbus6","qdbus-qt6","qdbus"].iter().any(|p|run(p,&["org.kde.kglobalaccel","/component/kwin","org.kde.kglobalaccel.Component.invokeShortcut","Overview"]).is_some()),
 _=>return Err("Unknown action".into())
 };
 ok.then_some(()).ok_or_else(||"Action unavailable on this system".into())
}
pub fn alert(title:&str){let title=title.chars().take(200).collect::<String>();let _=launch("notify-send",&["--app-name=Smooth Plasma","--","Smooth Plasma",&title]);}
pub fn limits()->String{
 let Some(dir)=env::var_os("XDG_CONFIG_HOME").map(PathBuf::from).or_else(||env::var_os("HOME").map(|h|PathBuf::from(h).join(".config")))else{return "[]".into();};
 let path=dir.join("smooth-plasma/limits.json");
 if fs::metadata(&path).map(|m|m.len()>65536).unwrap_or(true){return "[]".into();}
 fs::read_to_string(path).unwrap_or_else(|_|"[]".into())
}
#[cfg(test)]mod tests{use super::*;
#[test]fn rejects_invalid_panel_mask(){assert!(panel_status(0).is_none());assert!(panel_status(8).is_none());}
#[test]fn parses_volume(){assert_eq!(vol("Volume: 0.42 [MUTED]"),Some(42.0));}
#[test]fn parses_brightness(){assert_eq!(bright("intel_backlight,backlight,84,42%,200"),Some(42.0));}
#[test]fn rejects_actions(){assert!(action("rm",None).is_err());assert!(action("brightness",Some("0")).is_err());assert!(action("volume",Some("101")).is_err());}
}
