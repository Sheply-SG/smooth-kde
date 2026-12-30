// SPDX-License-Identifier: GPL-3.0-only
use crate::{json,search};
use std::{collections::{BTreeMap,BTreeSet},env,fs,path::{Path,PathBuf},process::{Command,Stdio}};

#[derive(Debug,Clone)]struct App{ id:String,name:String,icon:String,comment:String,path:PathBuf,categories:Vec<String> }
fn entries(root:&Path,dir:&Path,depth:u8,out:&mut Vec<(String,PathBuf)>) {
    if depth>5||out.len()>6000{return;}
    let Ok(items)=fs::read_dir(dir)else{return;};
    for item in items.flatten(){let p=item.path();let Ok(t)=item.file_type()else{continue;};
        if t.is_dir(){entries(root,&p,depth+1,out);}
        else if p.extension().and_then(|s|s.to_str())==Some("desktop")&&(t.is_file()||t.is_symlink()){
            if let Ok(rel)=p.strip_prefix(root){if let Some(id)=rel.to_str(){out.push((id.replace('/',"-"),p));}}
        }
    }
}
fn parse(s:&str,id:&str,path:PathBuf,lang:&str,desktop:&str)->Option<App>{
    let mut group=false; let mut m=BTreeMap::new();
    for l in s.lines(){let l=l.trim();
        if l.starts_with('['){if group {break;}group=l=="[Desktop Entry]";continue;}
        if group&&!l.starts_with('#'){if let Some((k,v))=l.split_once('='){m.insert(k.trim(),v.trim());}}
    }
    if m.get("Type")!=Some(&"Application")||m.get("Hidden")==Some(&"true")||m.get("NoDisplay")==Some(&"true"){return None;}
    if let Some(show)=m.get("OnlyShowIn"){if !show.split(';').any(|x|x.eq_ignore_ascii_case(desktop)){return None;}}
    if let Some(hide)=m.get("NotShowIn"){if hide.split(';').any(|x|x.eq_ignore_ascii_case(desktop)){return None;}}
    let key=format!("Name[{}]",lang);
    let name=*m.get(key.as_str()).or_else(||m.get("Name"))?;
    if name.is_empty() || (!m.contains_key("Exec")&&m.get("DBusActivatable")!=Some(&"true")){return None;}
    Some(App{id:id.to_owned(),name:name.replace("\\s"," "),icon:m.get("Icon").copied().unwrap_or("application-x-executable").to_owned(),comment:m.get("Comment").copied().unwrap_or("").to_owned(),path,categories:m.get("Categories").copied().unwrap_or("").split(';').filter(|x|!x.is_empty()).take(24).map(str::to_owned).collect()})
}
fn inventory()->Vec<App>{
    let home=env::var_os("XDG_DATA_HOME").map(PathBuf::from).or_else(||env::var_os("HOME").map(|v|PathBuf::from(v).join(".local/share")));
    let mut dirs=home.into_iter().collect::<Vec<_>>();
    dirs.extend(env::var("XDG_DATA_DIRS").unwrap_or("/usr/local/share:/usr/share".into()).split(':').filter(|s|!s.is_empty()).map(PathBuf::from));
    let lang=env::var("LC_MESSAGES").or_else(|_|env::var("LANG")).unwrap_or("ru".into()).split(['_','.']).next().unwrap_or("ru").to_owned();
    let mut seen=BTreeSet::new();let mut result=Vec::new();
    for d in dirs{let root=d.join("applications");let mut found=Vec::new();entries(&root,&root,0,&mut found);found.sort_by(|a,b|a.0.cmp(&b.0));
        for(id,path)in found{if !seen.insert(id.clone()){continue;}
            if fs::metadata(&path).map(|m|m.len()>131072).unwrap_or(true){continue;}
            if let Ok(s)=fs::read_to_string(&path){if let Some(a)=parse(&s,&id,path,&lang,"KDE"){result.push(a);}}
        }
    }
    result
}
fn hex(s:&str)->String{s.as_bytes().iter().map(|b|format!("{b:02x}")).collect()}
pub(crate)fn unhex(s:&str)->Option<String>{
    if s.len()>2048||s.len()%2!=0||!s.bytes().all(|b|b.is_ascii_hexdigit()){return None;}
    let b=(0..s.len()).step_by(2).map(|i|u8::from_str_radix(&s[i..i+2],16)).collect::<Result<Vec<_>,_>>().ok()?;
    String::from_utf8(b).ok()
}
pub fn list(query:Option<&str>)->String{ranked(query,None)}
pub fn ranked(query:Option<&str>,habits:Option<&crate::habits::Habits>)->String{
    let q=query.unwrap_or("").trim();
    let groups=crate::categories::menu_groups();let alt=search::other_layout(q); let lifts=habits.map(|h|h.lifts(q)).unwrap_or_default();
    let mut found:Vec<(i32,App)>=inventory().into_iter().filter_map(|a|{
        if q.is_empty(){Some((0,a))}else {
            let score=search::score(q,&a.name).or_else(||search::score(q,&a.id)).or_else(||alt.as_ref().and_then(|x|search::score(x,&a.name)))?;
            Some((score+lifts.get(a.id.as_str()).copied().unwrap_or(0),a))
        }
    }).collect();
    found.sort_by(|a,b|b.0.cmp(&a.0).then_with(||a.1.name.to_lowercase().cmp(&b.1.name.to_lowercase())));
    format!("[{}]",found.iter().take(if q.is_empty(){1200}else{250}).map(|(_,a)|format!(r#"{{"id":{},"name":{},"icon":{},"comment":{},"token":{},"categoryPath":[{}]}}"#,json::string(&a.id),json::string(&a.name),json::string(&a.icon),json::string(&a.comment),json::string(&hex(&a.id)),crate::categories::classify(&a.categories,&groups).into_iter().map(|s|json::string(&s)).collect::<Vec<_>>().join(","))).collect::<Vec<_>>().join(","))
}
pub fn learn(token:&str,query:&str,path:&Path)->bool{
 let Some(id)=unhex(token)else{return false};
 if !inventory().iter().any(|a|a.id==id)||query.trim().is_empty()||query.chars().count()>100||crate::secrets::looks_secret(query)||query.contains("://"){return false}
 let mut habits=crate::habits::Habits::load(path);
 let now=std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map(|s|s.as_secs() as i64).unwrap_or(0);
 habits.learn(query,&id,now);habits.save(path)
}
pub fn launch(token:&str)->Result<(),String>{
    let id=unhex(token).ok_or("Malformed ID")?;
    let a=inventory().into_iter().find(|a|a.id==id).ok_or("Application not found")?;
    for program in ["kioclient6","kioclient"] {
        if Command::new(program).arg("exec").arg(&a.path).stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::null()).spawn().is_ok(){return Ok(());}
    }
    Command::new("gtk-launch").arg(&a.id).stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::null()).spawn().map(|_|()).map_err(|_|"No desktop launcher available".into())
}
// Explicit application menu actions. Resolve only the existing XDG inventory ID.
fn reveal_path(token:&str)->Option<PathBuf>{
    let id=unhex(token)?;
    let a=inventory().into_iter().find(|a|a.id==id)?;
    if !a.path.is_absolute()||a.path.extension()?.to_str()?!="desktop"||!a.path.is_file(){return None}
    Some(a.path)
}
pub fn reveal(token:&str)->bool{
    let Some(path)=reveal_path(token)else{return false};
    if Command::new("dolphin").arg("--select").arg(&path).stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::null()).spawn().is_ok(){return true}
    let Some(parent)=path.parent()else{return false};
    Command::new("xdg-open").arg(parent).stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::null()).spawn().is_ok()
}
// A drop may contain registered application IDs or exact installed desktop paths.
 // Resolve against fresh XDG inventory; never copy, execute or register arbitrary files.
fn resolve_pin_urls(urls:&[String],apps:&[App])->Option<Vec<String>>{
 if urls.is_empty()||urls.len()>16{return None}
 let mut ids=Vec::new();
 for url in urls{
  let id=if let Some(id)=url.strip_prefix("applications:"){
   apps.iter().find(|a|a.id==id)?.id.clone()
  } else {
   let encoded=url.strip_prefix("file://")?;
   if !encoded.starts_with('/')||encoded.contains(['?','#','\r','\n']){return None}
   let mut b=Vec::new();let mut i=0;let src=encoded.as_bytes();
   while i<src.len(){if src[i]==b'%' {let h=std::str::from_utf8(src.get(i+1..i+3)?).ok()?;b.push(u8::from_str_radix(h,16).ok()?);i+=3}else{b.push(src[i]);i+=1}}
   let decoded=String::from_utf8(b).ok()?;
   if decoded.chars().any(|c|c.is_control())||decoded.split('/').any(|p|p==".."||p=="."){return None}
   let path=Path::new(&decoded);
   // Exact source path, not basename matching. XDG inventory has already validated Type=Application.
   apps.iter().find(|a|a.path==path&&a.path.is_absolute())?.id.clone()
  };
  if !id.ends_with(".desktop")||id.len()>160||!id.bytes().all(|c|c.is_ascii_alphanumeric()||b"._+-".contains(&c)){return None}
  if !ids.contains(&id){ids.push(id)}
 }
 Some(ids)
}
pub fn pin_drop(token:&str)->String{
 let out=(||->Option<Vec<String>>{
  if token.len()>32768||token.len()%2!=0||!token.bytes().all(|c|c.is_ascii_hexdigit()){return None}
  let bytes=(0..token.len()).step_by(2).map(|i|u8::from_str_radix(&token[i..i+2],16)).collect::<Result<Vec<_>,_>>().ok()?;
  let text=String::from_utf8(bytes).ok()?;
  let v=crate::feeds::parse(&text)?;
  let urls=v.arr()?.iter().map(|x|x.str().map(str::to_owned)).collect::<Option<Vec<_>>>()?;
  resolve_pin_urls(&urls,&inventory())
 })();
 out.map(|ids|format!(r#"{{"ok":true,"ids":[{}]}}"#,ids.iter().map(|id|json::string(id)).collect::<Vec<_>>().join(","))).unwrap_or_else(||r#"{"ok":false,"ids":[]}"#.into())
}
pub fn package_manager()->bool{
    // Do not invoke package install/uninstall or pass any package name.
    Command::new("plasma-discover").stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::null()).spawn().is_ok()
}
#[cfg(test)]mod tests{use super::*;
#[test]fn localized(){let a=parse("[Desktop Entry]\nType=Application\nName=File Manager\nName[ru]=Файлы\nIcon=folder\nExec=example\n","a.desktop",PathBuf::from("a"),"ru","KDE").unwrap();assert_eq!(a.name,"Файлы");}
#[test]fn hidden(){assert!(parse("[Desktop Entry]\nType=Application\nName=Hidden\nHidden=true\nExec=foo\n","x",PathBuf::new(),"ru","KDE").is_none());}
#[test]fn safe_encoding(){assert_eq!(unhex(&hex("Файл.desktop")).as_deref(),Some("Файл.desktop"));assert!(unhex(";rm").is_none());}
#[test]fn pin_drop_registered_only(){
 let apps=vec![parse("[Desktop Entry]\nType=Application\nName=Safe\nExec=false\n","safe.desktop",PathBuf::from("/usr/share/applications/safe.desktop"),"en","KDE").unwrap(),parse("[Desktop Entry]\nType=Application\nName=Test\nExec=false\n","other.desktop",PathBuf::from("/test/apps/Other App.desktop"),"en","KDE").unwrap()];
 let f=|v:&[&str]|resolve_pin_urls(&v.iter().map(|x|x.to_string()).collect::<Vec<_>>(),&apps);
 assert_eq!(f(&["applications:safe.desktop","file:///usr/share/applications/safe.desktop","file:///test/apps/Other%20App.desktop"]).unwrap(),["safe.desktop","other.desktop"]);
 for urls in [&["applications:unknown.desktop"][..],&["file:///tmp/safe.desktop"],&["file://remote/usr/share/applications/safe.desktop"],&["file:///usr/share/applications/%2e%2e/applications/safe.desktop"],&["file:///usr/share/applications/safe.desktop?X"],&["file:///test/apps/Other%00App.desktop"],&["applications:safe.desktop","https://example.test/x.desktop"],&["file:///usr/share/applications/safe.desktop%0a"],&[]]{assert!(f(urls).is_none(),"{urls:?}")}
}
}
