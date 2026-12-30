// SPDX-License-Identifier: GPL-3.0-only
//! KScreen per-output brightness. Only exact, connected external DRM connectors
//! with unique validated EDID qualify. No sudo, DDC scans or internal panels.
use crate::{feeds::{V,parse},json};
use std::{fs,io::Read,path::Path,process::{Command,Stdio}};
const DRM:&str="/sys/class/drm";
const DOCTOR:&str="/usr/bin/kscreen-doctor";
#[derive(Clone,Debug,PartialEq,Eq)]
struct Display{connector:String,token:String,pct:u32}
fn call(args:&[&str])->Option<String>{
 let mut c=Command::new("/usr/bin/timeout").args(["--kill-after=1s","4s",DOCTOR]).args(args)
 .env("LC_ALL","C").stdin(Stdio::null()).stdout(Stdio::piped()).stderr(Stdio::null()).spawn().ok()?;
 let mut b=Vec::new();let ok=c.stdout.take()?.take(1024*1024+1).read_to_end(&mut b).is_ok();let status=c.wait().ok()?;
 if !ok||b.len()>1024*1024||!status.success(){return None}String::from_utf8(b).ok()
}
fn external_name(name:&str)->bool{
 ["HDMI-A-","HDMI-B-","HDMI-","DP-","DVI-D-","DVI-I-","DVI-A-","DVI-","VGA-"].iter().any(|p|
 name.strip_prefix(p).is_some_and(|v|!v.is_empty()&&v.len()<=16&&v.split('-').all(|n|!n.is_empty()&&n.bytes().all(|b|b.is_ascii_digit()))))
}
fn valid_edid(edid:&[u8])->bool{
 edid.len()>=128&&edid.len()<=512&&edid.len()%128==0&&edid.starts_with(&[0,255,255,255,255,255,255,0])
 &&edid.len()==128*(1+usize::from(edid[126]))&&edid.chunks(128).all(|c|c.iter().fold(0u8,|a,b|a.wrapping_add(*b))==0)
}
fn identity(drm:&Path,connector:&str)->Option<Vec<u8>>{
 let suffix=format!("-{connector}");let mut matches=Vec::new();
 for p in fs::read_dir(drm).ok()?.take(128){
 let p=p.ok()?;let n=p.file_name().into_string().ok()?;
 let Some(card)=n.strip_suffix(&suffix).and_then(|s|s.strip_prefix("card"))else{continue};
 if card.is_empty()||!card.bytes().all(|b|b.is_ascii_digit()){continue}
 if fs::read_to_string(p.path().join("status")).ok()?.trim()!="connected"{continue}
 let mut bytes=Vec::new();fs::File::open(p.path().join("edid")).ok()?.take(513).read_to_end(&mut bytes).ok()?;
 if !valid_edid(&bytes){return None}let mut id=n.into_bytes();id.push(0);id.extend(bytes);matches.push(id);
 }
 if matches.len()!=1{return None}matches.pop()
}
fn rows(v:&V,identity:impl Fn(&str)->Option<Vec<u8>>)->Option<Vec<Display>>{
 let outputs=v.get("outputs")?.arr()?;if outputs.len()>32{return None}
 let mut displays=Vec::new();
 for d in outputs{
 let Some(name)=d.get("name").and_then(V::str).filter(|n|external_name(n))else{continue};
 if outputs.iter().filter(|x|x.get("name").and_then(V::str)==Some(name)).count()!=1{continue}
 if d.get("connected").and_then(V::boolean)!=Some(true)||d.get("enabled").and_then(V::boolean)!=Some(true){continue}
 // libkscreen Type: VGA,DVI variants,HDMI,DisplayPort. Unknown and Panel denied.
 if !matches!(d.get("type").and_then(V::num),Some(1.0|2.0|3.0|4.0|5.0|6.0|14.0)){continue}
 let Some(pct)=d.get("brightness").and_then(V::num).filter(|b|(0.0..=1.0).contains(b))else{continue};
 let Some(id)=d.get("id").and_then(V::num).filter(|x|*x>=0.0&&*x<=i32::MAX as f64&&x.fract()==0.0)else{continue};
 let Some(mut ident)=identity(name)else{continue};ident.extend(format!(":{id:.0}:{name}").as_bytes());
 let token=format!("{:016x}",ident.iter().fold(0xcbf29ce484222325u64,|h,b|(h^u64::from(*b)).wrapping_mul(0x100000001b3)));
 displays.push(Display{connector:name.to_owned(),token,pct:(pct*100.0).round() as u32});
 }
 if displays.iter().any(|a|displays.iter().filter(|b|b.token==a.token).count()>1){return None}
 Some(displays)
}
fn read()->Option<Vec<Display>>{rows(&parse(&call(&["-j"])?)?,|n|identity(Path::new(DRM),n))}
pub fn list()->String{
 match read(){Some(rows)=>format!(r#"{{"available":true,"displays":[{}]}}"#,rows.iter().map(|d|format!(r#"{{"connector":{},"token":{},"percent":{}}}"#,json::string(&d.connector),json::string(&d.token),d.pct)).collect::<Vec<_>>().join(",")),None=>r#"{"available":false,"displays":[]}"#.into()}
}
fn action(rows:&[Display],token:&str,pct:&str)->Option<String>{
 if token.len()!=16||!token.bytes().all(|b|b.is_ascii_hexdigit()&&!b.is_ascii_uppercase())||!pct.bytes().all(|b|b.is_ascii_digit()){return None}
 let n=pct.parse::<u32>().ok()?;if !(5..=100).contains(&n){return None}
 let d=rows.iter().find(|r|r.token==token)?;if !external_name(&d.connector){return None}
 Some(format!("output.{}.brightness.{n}",d.connector))
}
pub fn set(token:&str,pct:&str)->String{
 let ok=read().and_then(|r|action(&r,token,pct)).and_then(|arg|call(&[&arg])).is_some();
 format!(r#"{{"ok":{ok}}}"#)
}
#[cfg(test)]mod tests{use super::*;
 fn sample(name:&str,kind:u8,pct:&str)->String{format!(r#"{{"outputs":[{{"id":1,"name":"{name}","type":{kind},"connected":true,"enabled":true,"brightness":{pct}}}]}}"#)}
 #[test]fn safe_selection(){let rows=rows(&parse(&sample("DP-1",14,"0.82")).unwrap(),|_|Some(vec![1])).unwrap();assert_eq!(rows[0].pct,82);assert_eq!(action(&rows,&rows[0].token,"70").unwrap(),"output.DP-1.brightness.70");for p in ["0","101",";id","-10","5.5"]{assert!(action(&rows,&rows[0].token,p).is_none())}assert!(action(&rows,"0000000000000000","70").is_none());}
 #[test]fn no_internal_unknown_or_invalid(){for(name,t,pct)in[("eDP-1",7,"0.8"),("LVDS-1",7,"0.8"),("DP-1",0,"0.8"),("DP-1",7,"0.8"),("DP-1",14,"1.2"),("DP-1;id",14,"0.8")]{assert!(rows(&parse(&sample(name,t,pct)).unwrap(),|_|Some(vec![1])).unwrap().is_empty());}assert!(rows(&parse(&sample("DP-1",14,"0.8")).unwrap(),|_|None).unwrap().is_empty());}
 #[test]fn identity_checked(){let mut edid=vec![0;128];edid[..8].copy_from_slice(&[0,255,255,255,255,255,255,0]);edid[127]=6;assert!(valid_edid(&edid));edid[8]=3;assert!(!valid_edid(&edid));let old=rows(&parse(&sample("DP-1",14,"0.8")).unwrap(),|_|Some(vec![1])).unwrap();let new=rows(&parse(&sample("DP-1",14,"0.8")).unwrap(),|_|Some(vec![2])).unwrap();assert!(action(&new,&old[0].token,"70").is_none());}
}
pub fn settings()->String{
 let ok=Command::new("/usr/bin/kcmshell6").arg("kcm_kscreen").stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::null()).spawn().is_ok();
 format!(r#"{{"ok":{ok}}}"#)
}
