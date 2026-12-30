// SPDX-License-Identifier: GPL-3.0-only
//! Explicit user-selected clipboard pins. No monitoring, background history, network or export.
//! Local plaintext mode only after explicit UI warning. Private file and fail-closed directory validation.
use crate::{desk::{fingerprint,pin_permitted}, feeds::parse,json};
use std::{fs,io::{Read,Write},path::{Path,PathBuf,Component},os::{fd::AsRawFd,unix::fs::{MetadataExt,OpenOptionsExt,PermissionsExt}},time::{SystemTime,UNIX_EPOCH}};
const MAX:usize=65536;
const MAX_ROWS:usize=20;
const NOFOLLOW:i32=0x20000;
const DIRECTORY:i32=0x10000;
const NONBLOCK:i32=0x800;
const NAME:&str="pins.json";
unsafe extern "C"{fn getuid()->u32; fn flock(fd:i32,operation:i32)->i32;}
fn uid()->u32{unsafe{getuid()}}
fn token(s:&str)->bool{s.len()==16&&s.bytes().all(|b|b.is_ascii_hexdigit())}
fn directory()->Option<PathBuf>{
    // Deliberately separate from exported applet preferences.
    let home=std::env::var_os("HOME").map(PathBuf::from).filter(|p|p.is_absolute())?;
    Some(home.join(".smooth-clipboard-pins"))
}
fn safe_parent(path:&Path,who:u32)->Option<fs::File>{
    if who==0||!path.is_absolute(){return None}
    let mut p=PathBuf::new();
    for c in path.components(){
        match c{Component::RootDir|Component::Normal(_)=>p.push(c),_=>return None}
        let m=fs::symlink_metadata(&p).ok()?;
        if !m.is_dir()||m.file_type().is_symlink(){return None}
    }
    let f=fs::OpenOptions::new().read(true).custom_flags(DIRECTORY|NOFOLLOW).open(path).ok()?;
    let m=f.metadata().ok()?;
    (m.uid()==who&&m.mode()&0o022==0).then_some(f)
}
fn anchored(f:&fs::File)->PathBuf{PathBuf::from(format!("/proc/self/fd/{}",f.as_raw_fd()))}
fn open_dir(path:&Path,who:u32,create:bool)->Result<Option<fs::File>,&'static str>{
    let parent=safe_parent(path.parent().ok_or("invalid_directory")?,who).ok_or("unsafe_directory")?;
    let d=anchored(&parent).join(path.file_name().ok_or("invalid_directory")?);
    match fs::symlink_metadata(&d) {
        Ok(m)=>if !m.is_dir()||m.uid()!=who||m.mode()&0o777!=0o700{return Err("unsafe_directory")},
        Err(e) if e.kind()==std::io::ErrorKind::NotFound=>{
            if !create{return Ok(None)}
            use std::os::unix::fs::DirBuilderExt;
            fs::DirBuilder::new().mode(0o700).create(&d).map_err(|_|"directory_create_failed")?;
        },
        _=>return Err("unsafe_directory")
    }
    let f=fs::OpenOptions::new().read(true).custom_flags(DIRECTORY|NOFOLLOW).open(d).map_err(|_|"unsafe_directory")?;
    let m=f.metadata().map_err(|_|"unsafe_directory")?;
    if m.uid()!=who||m.mode()&0o777!=0o700{return Err("unsafe_directory")}
    Ok(Some(f))
}
fn safe_file(m:&fs::Metadata,who:u32)->bool{m.is_file()&&m.uid()==who&&m.nlink()==1&&m.mode()&0o777==0o600}
fn acquire(dir:&fs::File,who:u32)->Result<fs::File,&'static str>{
    let p=anchored(dir).join(".lock");
    let f=fs::OpenOptions::new().read(true).write(true).create(true).mode(0o600).custom_flags(NOFOLLOW|NONBLOCK).open(p).map_err(|_|"lock_failed")?;
    if !safe_file(&f.metadata().map_err(|_|"lock_failed")?,who)||unsafe{flock(f.as_raw_fd(),2|4)}!=0{return Err("busy_or_unsafe")}
    Ok(f)
}
type Rows=Vec<String>;
pub(crate) fn decode(data:&str)->Result<Rows,&'static str>{
    if data.len()>MAX{return Err("limit")}
    let value=parse(data).ok_or("invalid_store")?;
    if value.get("format").and_then(|v|v.str())!=Some("smooth-pins-1"){return Err("invalid_store")}
    let rows=value.get("items").and_then(|v|v.arr()).ok_or("invalid_store")?;
    if rows.len()>MAX_ROWS{return Err("limit")}
    let mut result=Vec::new();
    let mut ids=std::collections::BTreeSet::new();
    for v in rows{
        let text=v.str().ok_or("invalid_store")?;
        if !pin_permitted(text)||!ids.insert(fingerprint(text)){return Err("invalid_or_protected_store")}
        result.push(text.to_owned());
    }
    Ok(result)
}
pub(crate) fn encode(rows:&[String])->Result<String,&'static str>{
    if rows.len()>MAX_ROWS{return Err("limit")}
    let data=format!(r#"{{"format":"smooth-pins-1","items":[{}]}}"#,rows.iter().map(|r|json::string(r)).collect::<Vec<_>>().join(","));
    if data.len()>MAX{return Err("limit")} decode(&data)?;Ok(data)
}
fn load(dir:&fs::File,who:u32)->Result<Rows,&'static str>{
    let p=anchored(dir).join(NAME);
    let mut f=match fs::OpenOptions::new().read(true).custom_flags(NOFOLLOW|NONBLOCK).open(p) {
        Ok(f)=>f,Err(e)if e.kind()==std::io::ErrorKind::NotFound=>return Ok(vec![]),Err(_)=>return Err("unsafe_store")
    };
    let m=f.metadata().map_err(|_|"unsafe_store")?;
    if !safe_file(&m,who)||m.len()>MAX as u64{return Err("unsafe_store")}
    let mut data=String::new();
    (&mut f).take(MAX as u64+1).read_to_string(&mut data).map_err(|_|"invalid_store")?;
    decode(&data)
}
fn save(dir:&fs::File,who:u32,rows:&[String])->Result<(),&'static str>{
    let data=encode(rows)?;
    let parent=anchored(dir);let path=parent.join(NAME);
    match fs::symlink_metadata(&path){Ok(m)if !safe_file(&m,who)=>return Err("unsafe_store"),Err(e)if e.kind()!=std::io::ErrorKind::NotFound=>return Err("unsafe_store"),_=>{}}
    let ts=SystemTime::now().duration_since(UNIX_EPOCH).map_err(|_|"clock")?.as_nanos();
    let tmp=parent.join(format!(".pins-{ts}-{}.tmp",std::process::id()));
    let mut f=fs::OpenOptions::new().write(true).create_new(true).mode(0o600).custom_flags(NOFOLLOW).open(&tmp).map_err(|_|"write_failed")?;
    let ok=f.set_permissions(fs::Permissions::from_mode(0o600)).and_then(|_|f.write_all(data.as_bytes())).and_then(|_|f.sync_all()).is_ok();
    if !ok{let _=fs::remove_file(tmp);return Err("write_failed")}
    // Protected 0700 directory, regular file, lock serializes all Smooth writers.
    match fs::symlink_metadata(&path){Ok(m)if !safe_file(&m,who)=>{let _=fs::remove_file(tmp);return Err("unsafe_store")},Err(e)if e.kind()!=std::io::ErrorKind::NotFound=>{let _=fs::remove_file(tmp);return Err("unsafe_store")},_=>{}}
    if fs::rename(&tmp,path).is_err(){let _=fs::remove_file(tmp);return Err("write_failed")}
    dir.sync_all().map_err(|_|"sync_failed")?;
    Ok(())
}
pub(crate) fn response(rows:Rows)->String{
    let brief=rows.iter().map(|text|{
        let p=text.split_whitespace().collect::<Vec<_>>().join(" ").chars().take(180).collect::<String>();
        format!(r#"{{"id":{},"preview":{}}}"#,json::string(&fingerprint(text)),json::string(&p))
    }).collect::<Vec<_>>();
    format!(r#"{{"ok":true,"items":[{}]}}"#,brief.join(","))
}
pub(crate) fn error(e:&str)->String{format!(r#"{{"ok":false,"reason":{}}}"#,json::string(e))}
fn list_at(path:&Path,who:u32)->Result<Rows,&'static str>{match open_dir(path,who,false)?{Some(d)=>load(&d,who),None=>Ok(vec![])}}
fn pin_at(path:&Path,who:u32,text:&str)->Result<Rows,&'static str>{
    if !pin_permitted(text){return Err("protected_or_changed")}
    let d=open_dir(path,who,true)?.ok_or("directory_create_failed")?;
    let _lock=acquire(&d,who)?;
    let mut rows=load(&d,who)?;
    if rows.iter().any(|r|r==text){return Ok(rows)}
    if rows.iter().any(|r|fingerprint(r)==fingerprint(text)){return Err("identifier_collision")}
    rows.insert(0,text.to_owned());save(&d,who,&rows)?;Ok(rows)
}
fn unpin_at(path:&Path,who:u32,id:&str)->Result<Rows,&'static str>{
    if !token(id){return Err("invalid_id")}
    let d=open_dir(path,who,false)?.ok_or("changed")?;
    let _lock=acquire(&d,who)?;
    let mut rows=load(&d,who)?;let prior=rows.len();rows.retain(|r|fingerprint(r)!=id);
    if prior==rows.len(){return Err("changed")}save(&d,who,&rows)?;Ok(rows)
}
pub fn list()->String{directory().ok_or("unsafe_directory").and_then(|p|list_at(&p,uid())).map(response).unwrap_or_else(error)}
pub fn pin(text:&str)->String{directory().ok_or("unsafe_directory").and_then(|p|pin_at(&p,uid(),text)).map(response).unwrap_or_else(error)}
pub fn unpin(id:&str)->String{directory().ok_or("unsafe_directory").and_then(|p|unpin_at(&p,uid(),id)).map(response).unwrap_or_else(error)}
pub fn text(id:&str)->String{
    if !token(id){return r#"{"available":false}"#.into()}
    directory().and_then(|p|list_at(&p,uid()).ok()).and_then(|rows|rows.into_iter().find(|r|fingerprint(r)==id&&pin_permitted(r)))
        .map(|r|format!(r#"{{"available":true,"text":{}}}"#,json::string(&r))).unwrap_or_else(||r#"{"available":false}"#.into())
}
#[cfg(test)]mod tests{
    use super::*;
    #[test]fn safe_and_bounded(){
        for t in ["password=synthetic","one time OTP test","code 123456","https://user:fixture@example.invalid","https://example.invalid/?access_token=hidden","file:///tmp/fixture","▨ 100x200","ABC123456789xyz"] {assert!(!pin_permitted(t),"{t}")}
        assert!(pin_permitted("a fixture sentence"));assert!(pin_permitted("https://example.invalid/docs"));assert!(pin_permitted("#abc"));
        assert!(encode(&vec!["one sample phrase".into();21]).is_err());assert!(decode("{\"format\":\"smooth-pins-1\",\"items\":[\"password=fixture\"]}").is_err());
    }
    #[test]fn atomic_private_fixture(){
        let who=uid();if who==0{return}
        use std::os::unix::fs::{DirBuilderExt,symlink};
        let parent=std::env::temp_dir().join(format!("smooth-pins-test-{}-{}",std::process::id(),SystemTime::now().duration_since(UNIX_EPOCH).unwrap().as_nanos()));
        fs::DirBuilder::new().mode(0o700).create(&parent).unwrap();
        let d=parent.join("store");assert!(list_at(&d,who).unwrap().is_empty());assert!(!d.exists());
        let a=pin_at(&d,who,"a fixture sentence").unwrap();assert_eq!(a.len(),1);assert_eq!(fs::metadata(d.join(NAME)).unwrap().mode()&0o777,0o600);
        assert_eq!(pin_at(&d,who,"a fixture sentence").unwrap().len(),1);
        assert_eq!(list_at(&d,who).unwrap(),a);assert!(unpin_at(&d,who,&fingerprint(&a[0])).unwrap().is_empty());
        fs::remove_file(d.join(NAME)).unwrap(); symlink(parent.join("does-not-exist"),d.join(NAME)).unwrap(); assert!(pin_at(&d,who,"another test sentence").is_err());
        fs::remove_dir_all(parent).unwrap();
    }
}
