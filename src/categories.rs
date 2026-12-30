// SPDX-License-Identifier: GPL-3.0-only
// Fallback for environments where the native Kicker tree is unavailable. Parse the local
// installed XDG menu metadata without XML external entity resolution or remote access.
use std::{collections::BTreeMap,fs,path::{Path,PathBuf},env};
type Paths=BTreeMap<String,Vec<String>>;
fn directory_label(path:&Path,lang:&str)->Option<String>{
 let md=fs::metadata(path).ok()?;if !md.is_file()||md.len()>128*1024{return None}
 let text=fs::read_to_string(path).ok()?;let mut def=None;let mut localized=None;
 let key=format!("Name[{lang}]=");
 for l in text.lines(){if let Some(v)=l.strip_prefix("Name="){def=Some(v)}if let Some(v)=l.strip_prefix(&key){localized=Some(v)}}
 let label=localized.or(def)?.trim().trim_start_matches('•').trim().chars().take(100).collect::<String>();
 (!label.is_empty()).then_some(label)
}
fn parse_menu(text:&str,mut label:impl FnMut(&str)->String)->Paths{
 let mut out=Paths::new();let mut stack:Vec<Option<String>>=vec![];let mut rest=text;let mut exclude=0usize;
 while let Some(at)=rest.find('<'){
  rest=&rest[at..];
  // Do not process DTDs/entities/attributes; consume comments as inert text.
  if rest.starts_with("<!--"){let Some(end)=rest.find("-->")else{break};rest=&rest[end+3..];continue}
  let Some(end)=rest.find('>')else{break};let tag=&rest[1..end];rest=&rest[end+1..];
  match tag.trim(){
   "Menu"=>{if stack.len()>=32{break}stack.push(None)},
   "/Menu"=>{stack.pop();},
   "Exclude"=>exclude+=1,"/Exclude"=>exclude=exclude.saturating_sub(1),
   "Directory"=>{if let Some(n)=rest.find("</Directory>"){let file=rest[..n].trim();if let Some(slot)=stack.last_mut(){*slot=Some(label(file))}rest=&rest[n+12..];}},
   "Category" if exclude==0=>{if let Some(n)=rest.find("</Category>"){let id=rest[..n].trim();if id.len()<=128&&id.bytes().all(|b|b.is_ascii_alphanumeric()||b"._-".contains(&b)){
    let path:Vec<_>=stack.iter().skip(1).filter_map(Clone::clone).filter(|s|!s.is_empty()).collect();
    if !path.is_empty()&&out.get(id).is_none_or(|old|old.len()<path.len()){out.insert(id.to_owned(),path);}
   }rest=&rest[n+11..];}},_=>{}
  }
 }out
}
pub fn menu_groups()->Paths{
 let lang=env::var("LC_MESSAGES").or_else(|_|env::var("LANG")).unwrap_or("ru".into()).split(['_','.']).next().unwrap_or("ru").to_owned();
 let mut data_dirs=env::var_os("XDG_DATA_HOME").map(PathBuf::from).or_else(||env::var_os("HOME").map(|h|PathBuf::from(h).join(".local/share"))).into_iter().collect::<Vec<_>>();
 data_dirs.extend(env::var("XDG_DATA_DIRS").unwrap_or("/usr/local/share:/usr/share".into()).split(':').filter(|s|!s.is_empty()).map(PathBuf::from));
 let cfg=env::var("XDG_CONFIG_DIRS").unwrap_or("/etc/xdg".into());
 let mut out=Paths::new();
 for dir in cfg.split(':').filter(|s|!s.is_empty()){
  for sub in ["applications-merged","plasma-applications-merged"]{
   let Ok(entries)=fs::read_dir(Path::new(dir).join("menus").join(sub))else{continue};
   for item in entries.flatten().take(100){
    let p=item.path();if p.extension().and_then(|x|x.to_str())!=Some("menu"){continue}
    if fs::metadata(&p).map(|m|!m.is_file()||m.len()>2*1024*1024).unwrap_or(true){continue}
    let Ok(s)=fs::read_to_string(&p)else{continue};
    let rows=parse_menu(&s,|file|{
      if file.contains('/')||file.contains('\\')||!file.ends_with(".directory"){return String::new()}
      data_dirs.iter().find_map(|d|directory_label(&d.join("desktop-directories").join(file),&lang)).unwrap_or_else(||file.trim_end_matches(".directory").replace('-', " "))
    });
    for(k,v)in rows{if out.get(&k).is_none_or(|old:&Vec<String>|old.len()<v.len()){out.insert(k,v);}}
   }
  }
 }out
}
pub fn classify(cats:&[String],menus:&Paths)->Vec<String>{
 if let Some(path)=cats.iter().filter_map(|c|menus.get(c)).max_by_key(|p|p.len()){return path.clone()}
 // Kali packages carry dedicated category ids. If the menu metadata is absent, do not
 // flatten them into ordinary applications; preserve the named category as a folder.
 if let Some(c)=cats.iter().find(|c|c.starts_with("kali-")){return vec!["Kali Linux".into(),c.trim_start_matches("kali-").replace('-', " ")]}
 for (key,name) in [("AudioVideo","Мультимедиа"),("Audio","Звук"),("Video","Видео"),("Development","Разработка"),("Education","Образование"),("Game","Игры"),("Graphics","Графика"),("Network","Интернет и сеть"),("Office","Офис"),("Science","Наука"),("Settings","Настройки"),("System","Система"),("Utility","Утилиты")]{
  if cats.iter().any(|c|c==key){return vec![name.into()]}
 }vec!["Прочее".into()]
}
#[cfg(test)]mod tests{
 use super::*;
 #[test]fn nested_local_menu(){let s="<Menu><Name>Applications</Name><Menu><Directory>kali-recon.directory</Directory><Include><Category>kali-recon</Category></Include><Menu><Directory>kali-network.directory</Directory><Include><Category>kali-network</Category></Include><Exclude><Category>ignored</Category></Exclude></Menu></Menu></Menu>";let m=parse_menu(s,|s|s.into());assert_eq!(m["kali-network"],vec!["kali-recon.directory","kali-network.directory"]);assert!(!m.contains_key("ignored"));assert_eq!(classify(&["kali-recon".into(),"kali-network".into()],&m).len(),2)}
 #[test]fn fallback(){assert_eq!(classify(&["Network".into(),"WebBrowser".into()],&Paths::new()),vec!["Интернет и сеть"]);assert_eq!(classify(&["kali-foo".into()],&Paths::new()),vec!["Kali Linux","foo"])}
}
