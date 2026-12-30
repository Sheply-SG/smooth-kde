// SPDX-License-Identifier: GPL-3.0-only
//! Read the configured local Plasma wallpaper filename; never contact a remote source.
use std::{env,fs,path::{Path,PathBuf}};
use crate::json;
fn local_path(value:&str)->Option<PathBuf>{
 let s=value.trim();
 let text=if let Some(raw)=s.strip_prefix("file://"){
  if !raw.starts_with('/') {return None}
  let bytes=raw.as_bytes();let mut b=Vec::new();let mut i=0;
  while i<bytes.len(){if bytes[i]==b'%' {let a=*bytes.get(i+1)?;let c=*bytes.get(i+2)?;let a=(a as char).to_digit(16)?;let c=(c as char).to_digit(16)?;b.push((a*16+c) as u8);i+=3}else{b.push(bytes[i]);i+=1}}
  String::from_utf8(b).ok()?
 }else{if !s.starts_with('/') {return None}s.to_owned()};
 if text.chars().any(|c|c.is_control())||text.len()>4096{return None}Some(PathBuf::from(text))
}
fn image(p:&Path)->bool{
 if !p.extension().and_then(|e|e.to_str()).is_some_and(|e|matches!(e.to_ascii_lowercase().as_str(),"png"|"jpg"|"jpeg"|"webp"|"bmp"|"avif")){return false}
 fs::metadata(p).is_ok_and(|m|m.is_file()&&m.len()<=40*1024*1024)
}
fn actual_path(p:PathBuf)->Option<PathBuf>{
 if image(&p){return Some(p)}
 let dir=p.join("contents/images");if !dir.is_dir(){return None}
 fs::read_dir(dir).ok()?.take(128).flatten().map(|x|x.path()).filter(|p|image(p)).min_by_key(|p| {
  let n=p.file_stem().and_then(|s|s.to_str()).and_then(|s|s.split_once('x')).and_then(|(w,h)|Some(w.parse::<u32>().ok()?.saturating_mul(h.parse::<u32>().ok()?))).unwrap_or(0);
  n.abs_diff(1920*1080)
 })
}
fn candidates(body:&str,screen:i32)->Vec<PathBuf>{
 use std::collections::BTreeMap;
 let mut screens=BTreeMap::new();let mut images=BTreeMap::new();let mut group=String::new();
 for line in body.lines(){
  let l=line.trim();if l.starts_with('['){group=l.to_owned();continue}
  let Some(rest)=group.strip_prefix("[Containments][") else{continue};let Some((id,suffix))=rest.split_once(']') else{continue};let Ok(id)=id.parse::<u32>() else{continue};
  if suffix.is_empty(){if let Some(v)=l.strip_prefix("lastScreen="){if let Ok(n)=v.parse::<i32>(){screens.insert(id,n);}}}
  if suffix=="[Wallpaper][org.kde.image][General]"||suffix=="[Wallpaper][org.kde.slideshow][General]"{
   if let Some(v)=l.strip_prefix("Image=").and_then(local_path){images.insert(id,v);}
  }
 }
 let mut out:Vec<_>=images.into_iter().collect();out.sort_by_key(|(id,_)|if screens.get(id)==Some(&screen){0}else{1});
 out.into_iter().map(|(_,p)|p).collect()
}
fn path(screen:i32)->Option<PathBuf>{
 let file=env::var_os("XDG_CONFIG_HOME").map(PathBuf::from).or_else(||env::var_os("HOME").map(|h|PathBuf::from(h).join(".config")))?.join("plasma-org.kde.plasma.desktop-appletsrc");
 if fs::metadata(&file).ok()?.len()>2*1024*1024{return None}
 let body=fs::read_to_string(file).ok()?;
 candidates(&body,screen).into_iter().find_map(actual_path)
}
pub fn sample(screen:&str)->String{
 let p=screen.parse::<i32>().ok().filter(|n|(-1..=32).contains(n)).and_then(path);
 p.and_then(|p|p.to_str().map(json::string)).unwrap_or_else(||"null".into())
}
#[cfg(test)]mod tests{use super::*;
 #[test]fn local_only(){assert_eq!(local_path("file:///tmp/a%20b.png"),Some(PathBuf::from("/tmp/a b.png")));assert!(local_path("https://example.com/a.png").is_none());assert!(local_path("file://host/tmp/a.png").is_none());assert!(local_path("file:///tmp/%00.png").is_none());}
 #[test]fn follows_screen(){let s="[Containments][2]\nlastScreen=0\n[Containments][2][Wallpaper][org.kde.image][General]\nImage=file:///a.png\n[Containments][9]\nlastScreen=1\n[Containments][9][Wallpaper][org.kde.image][General]\nImage=file:///b.png\n[Containments][2][Applets][3][Configuration]\nImage=/no.png";assert_eq!(candidates(s,1),vec![PathBuf::from("/b.png"),PathBuf::from("/a.png")]);}
}
