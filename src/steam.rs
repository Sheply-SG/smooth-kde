// SPDX-License-Identifier: GPL-3.0-only
// Local optional Steam catalog. Never logs into Steam, downloads assets or opens network
// requests. Only official library paths and app manifests are read after explicit opt-in.
use crate::{json,search};
use std::{path::{Path,PathBuf},fs,env,collections::{BTreeMap,BTreeSet},process::{Command,Stdio}};
#[derive(Clone,Debug,PartialEq,Eq)] struct Game{id:u32,name:String}
fn quoted_pair(line:&str)->Option<(String,String)>{
 let mut s=line.trim(); if !s.starts_with('"'){return None}
 let field=|s:&mut &str|->Option<String>{
  let mut rest=s.strip_prefix('"')?;let mut result=String::new();
  while !rest.is_empty(){let c=rest.chars().next()?;rest=&rest[c.len_utf8()..];match c{'"'=>{*s=rest.trim_start();return Some(result)},'\\'=>{let n=rest.chars().next()?;rest=&rest[n.len_utf8()..];if n=='"'||n=='\\'{result.push(n)}else{result.push('\\');result.push(n)}},_=>result.push(c)}}
  None
 };
 Some((field(&mut s)?,field(&mut s)?))
}
fn text(p:&Path,max:u64)->Option<String>{let m=fs::metadata(p).ok()?;if !m.is_file()||m.len()>max{return None}fs::read_to_string(p).ok()}
fn library_paths(root:&Path)->Vec<PathBuf>{
 let mut out=vec![root.to_owned()];
 if let Some(content)=text(&root.join("steamapps/libraryfolders.vdf"),2*1024*1024){
  for line in content.lines().take(30_000){if let Some((key,value))=quoted_pair(line){
   if key=="path"||key.bytes().all(|c|c.is_ascii_digit()){
    let p=PathBuf::from(value);if p.is_absolute()&&p.join("steamapps").is_dir()&&!out.contains(&p){out.push(p);if out.len()>=32{break}}
   }
  }}
 }out
}
fn game(path:&Path)->Option<Game>{
 let filename=path.file_stem()?.to_str()?;
 let expected=filename.strip_prefix("appmanifest_")?.parse::<u32>().ok().filter(|n|*n>0)?;
 let content=text(path,256*1024)?;
 let mut id=None;let mut name=None;let mut state=None;
 for line in content.lines().take(5000){if let Some((key,value))=quoted_pair(line){
  match key.to_ascii_lowercase().as_str(){"appid"=>id=value.parse::<u32>().ok(),"name"=>name=Some(value),"stateflags"=>state=value.parse::<u32>().ok(),_=>{}}
 }}
 let name=name?.trim().chars().take(200).collect::<String>();
 // State flag 4 means installed fully. Some older manifests lack it: do not infer install.
 if id!=Some(expected)||name.is_empty()||state.unwrap_or(0)&4==0{return None}
 Some(Game{id:expected,name})
}
fn inventory()->Vec<Game>{
 let Some(home)=env::var_os("HOME").map(PathBuf::from)else{return vec![]};
 let roots=[home.join(".local/share/Steam"),home.join(".steam/steam"),home.join(".steam/root"),home.join(".var/app/com.valvesoftware.Steam/.local/share/Steam")];
 let mut seen=BTreeSet::new();let mut games=BTreeMap::new();
 for root in roots{if !root.is_dir(){continue}
  for library in library_paths(&root){let Ok(real)=fs::canonicalize(library.join("steamapps"))else{continue};if !seen.insert(real.clone()){continue}
   let Ok(entries)=fs::read_dir(real)else{continue};
   for item in entries.flatten().take(3000){if games.len()>=1000{break}let path=item.path();if path.extension().and_then(|s|s.to_str())!=Some("acf"){continue}
    if let Some(g)=game(&path){games.insert(g.id,g);}
   }
  }
 }games.into_values().collect()
}
pub fn list(query:Option<&str>)->String{
 let q=query.unwrap_or("").trim();let alt=search::other_layout(q);
 let mut rows:Vec<_>=inventory().into_iter().filter_map(|g|{
  let score=if q.is_empty(){0}else{search::score(q,&g.name).or_else(||alt.as_ref().and_then(|s|search::score(s,&g.name)))?};Some((score,g))
 }).collect();rows.sort_by(|a,b|b.0.cmp(&a.0).then_with(||a.1.name.to_lowercase().cmp(&b.1.name.to_lowercase())));
 format!("[{}]",rows.into_iter().take(120).map(|(_,g)|format!(r#"{{"id":{},"name":{}}}"#,g.id,json::string(&g.name))).collect::<Vec<_>>().join(","))
}
pub fn launch(id:&str)->Result<(),String>{
 let id=id.parse::<u32>().ok().filter(|id|inventory().iter().any(|g|g.id==*id)).ok_or("Steam game is not installed")?.to_string();
 let start=|cmd:&str,args:&[&str]|Command::new(cmd).args(args).stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::null()).spawn().is_ok();
 (start("steam",&["-applaunch",&id])||start("flatpak",&["run","com.valvesoftware.Steam","-applaunch",&id])).then_some(()).ok_or("Steam launcher unavailable".into())
}
#[cfg(test)]mod tests{
 use super::*;
 #[test]fn vdf_pair(){assert_eq!(quoted_pair(r#"  "path" "/a/space here" "#),Some(("path".into(),"/a/space here".into())));assert_eq!(quoted_pair(r#"  "name" "A \"quoted\" title" "#),Some(("name".into(),"A \"quoted\" title".into())));assert!(quoted_pair("{").is_none());}
 #[test]fn manifest(){let p=std::env::temp_dir().join(format!("smooth-steam-test-{}",std::process::id()));fs::create_dir_all(&p).unwrap();let f=p.join("appmanifest_123.acf");let make=|id,state|format!("\"appid\" \"{id}\"\n\"name\" \"Example Game\"\n\"StateFlags\" \"{state}\"\n");fs::write(&f,make(123,4)).unwrap();assert_eq!(game(&f),Some(Game{id:123,name:"Example Game".into()}));fs::write(&f,make(321,4)).unwrap();assert!(game(&f).is_none());fs::write(&f,make(123,2)).unwrap();assert!(game(&f).is_none());fs::remove_dir_all(p).unwrap();}
}
