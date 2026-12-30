// SPDX-License-Identifier: GPL-3.0-only
//! Optional encrypted pins. The only transport is a sibling, packaged KF6 helper via bounded pipes.
//! No default wallet discovery, no automatic unlock, no legacy plaintext fallback or migration.
use crate::{clip_pins::{decode,encode,response,error},desk::{pin_permitted,fingerprint},json};
use std::{fs,io::{Read,Write},path::{Path,PathBuf,Component},process::{Command,Stdio},os::{fd::AsRawFd,unix::fs::{MetadataExt,OpenOptionsExt}}};
const MAX:usize=65536;
const MAX_ROWS:usize=20;
const NOFOLLOW:i32=0x20000;
const NONBLOCK:i32=0x800;
const DIRECTORY:i32=0x10000;
unsafe extern "C"{fn getuid()->u32;fn flock(fd:i32,operation:i32)->i32;}
fn uid()->u32{unsafe{getuid()}}
fn token(s:&str)->bool{s.len()==16&&s.bytes().all(|b|b.is_ascii_hexdigit())}
fn private_dir(path:&Path,who:u32)->Option<fs::File>{
    if who==0||!path.is_absolute(){return None}
    let mut p=PathBuf::new();
    for c in path.components(){
        match c{Component::RootDir|Component::Normal(_)=>p.push(c),_=>return None}
        let m=fs::symlink_metadata(&p).ok()?;
        if !m.is_dir()||m.file_type().is_symlink(){return None}
    }
    let f=fs::OpenOptions::new().read(true).custom_flags(DIRECTORY|NOFOLLOW).open(path).ok()?;
    let m=f.metadata().ok()?;
    (m.uid()==who&&m.mode()&0o777==0o700).then_some(f)
}
fn lock()->Result<fs::File,&'static str>{
    let who=uid();
    let p=std::env::var_os("XDG_RUNTIME_DIR").map(PathBuf::from).ok_or("runtime_unavailable")?;
    let d=private_dir(&p,who).ok_or("runtime_unsafe")?;
    let p=PathBuf::from(format!("/proc/self/fd/{}",d.as_raw_fd())).join("smooth-kwallet-pins.lock");
    let f=fs::OpenOptions::new().read(true).write(true).create(true).mode(0o600).custom_flags(NOFOLLOW|NONBLOCK).open(p).map_err(|_|"lock_failed")?;
    let m=f.metadata().map_err(|_|"lock_failed")?;
    if !m.is_file()||m.uid()!=who||m.nlink()!=1||m.mode()&0o777!=0o600||unsafe{flock(f.as_raw_fd(),2|4)}!=0{return Err("busy_or_unsafe")}
    Ok(f)
}
/// Compare-and-replace uses byte-exact previous snapshot; None means missing entry, never a failed read.
trait SecretStore{
    fn read(&mut self)->Result<Option<Vec<u8>>,&'static str>;
    fn replace(&mut self,expected:Option<&[u8]>,replacement:Option<&[u8]>)->Result<(),&'static str>;
}
struct WalletStore{helper:PathBuf}
impl WalletStore{
    fn new()->Result<Self,&'static str>{
        let current=std::env::current_exe().map_err(|_|"helper_unavailable")?;
        let path=current.parent().ok_or("helper_unavailable")?.join("smooth-kwallet-helper");
        let m=fs::symlink_metadata(&path).map_err(|_|"helper_unavailable")?;
        if !m.is_file()||m.file_type().is_symlink()||!(m.uid()==uid()||m.uid()==0)||m.mode()&0o022!=0||m.mode()&0o111==0{return Err("helper_unavailable")}
        // The helper's version entry point exits before Qt, D-Bus or any wallet API.
        let mut c=Command::new("/usr/bin/timeout").args(["-k","1s","2s"]).arg(&path).arg("--protocol-version")
            .stdin(Stdio::null()).stdout(Stdio::piped()).stderr(Stdio::null()).spawn().map_err(|_|"helper_unavailable")?;
        let mut version=Vec::new();
        let ok=c.stdout.take().is_some_and(|r|r.take(128).read_to_end(&mut version).is_ok());
        if !ok||version.len()>=128{let _=c.kill();let _=c.wait();return Err("helper_unavailable")}
        if !c.wait().is_ok_and(|s|s.success())||version!=b"SMOOTH-KWALLET-1\n"{return Err("helper_incompatible")}
        Ok(Self{helper:path})
    }
    fn call(&self,action:&str,payload:Option<&[u8]>)->Result<Vec<u8>,&'static str>{
        // Fixed helper path, fixed allowed commands, no raw payload in arguments/env or logs.
        if !matches!(action,"--status"|"--read"|"--compare-write"|"--compare-remove"){return Err("invalid_action")}
        let timeout=if action=="--status"{"3s"}else{"20s"};
        let mut c=Command::new("/usr/bin/timeout").args(["-k","1s",timeout]).arg(&self.helper).arg(action)
            .stdin(if payload.is_some(){Stdio::piped()}else{Stdio::null()}).stdout(Stdio::piped()).stderr(Stdio::null()).spawn().map_err(|_|"helper_unavailable")?;
        if let Some(data)=payload{
            let ok=c.stdin.take().is_some_and(|mut f|f.write_all(data).is_ok());
            if !ok{let _=c.kill();let _=c.wait();return Err("wallet_unavailable")}
        }
        let mut output=Vec::new();
        let ok=c.stdout.take().is_some_and(|r|r.take((MAX+2) as u64).read_to_end(&mut output).is_ok());
        if !ok||output.len()>MAX+1{let _=c.kill();let _=c.wait();return Err("wallet_unavailable")}
        if !c.wait().is_ok_and(|s|s.success()){return Err("wallet_unavailable")}
        match output.first(){
            Some(b'L') if output.len()==1=>Err("wallet_locked_or_unavailable"),
            Some(b'C') if output.len()==1=>Err("wallet_changed"),
            Some(b'E') if output.len()==1=>Err("wallet_operation_failed"),
            _=>Ok(output)
        }
    }
    fn status(&self)->Result<bool,&'static str>{
        match self.call("--status",None){Ok(data)if data==b"O"=>Ok(true),Ok(_)=>Err("wallet_unavailable"),Err(e)=>Err(e)}
    }
}
fn frame(expected:Option<&[u8]>,replacement:Option<&[u8]>)->Result<Vec<u8>,&'static str>{
    if expected.is_some_and(|s|s.len()>MAX)||replacement.is_some_and(|s|s.is_empty()||s.len()>MAX){return Err("limit")}
    if expected.is_none()&&replacement.is_none(){return Err("invalid_action")}
    let mut out=Vec::new();
    match expected{Some(s)=>{out.extend((s.len()as u32).to_be_bytes());out.extend(s)},None=>out.extend(u32::MAX.to_be_bytes())}
    if let Some(s)=replacement{out.extend((s.len()as u32).to_be_bytes());out.extend(s)}
    Ok(out)
}
impl SecretStore for WalletStore{
    fn read(&mut self)->Result<Option<Vec<u8>>,&'static str>{
        let data=self.call("--read",None)?;
        match data.first(){Some(b'M')if data.len()==1=>Ok(None),Some(b'V')if data.len()>1=>Ok(Some(data[1..].to_vec())),_=>Err("wallet_operation_failed")}
    }
    fn replace(&mut self,expected:Option<&[u8]>,replacement:Option<&[u8]>)->Result<(),&'static str>{
        let mut data=frame(expected,replacement)?;
        let result=self.call(if replacement.is_some(){"--compare-write"}else{"--compare-remove"},Some(&data));
        data.fill(0);
        if result?==b"O"{Ok(())}else{Err("wallet_operation_failed")}
    }
}
fn load(store:&mut impl SecretStore)->Result<(Option<Vec<u8>>,Vec<String>),&'static str>{
    let raw=store.read()?;
    let rows=match raw.as_deref(){
        Some(b)=>decode(std::str::from_utf8(b).map_err(|_|"invalid_store")?)?,
        None=>vec![],
    };
    Ok((raw,rows))
}
fn list_with(store:&mut impl SecretStore)->Result<Vec<String>,&'static str>{load(store).map(|(_,rows)|rows)}
fn pin_with(store:&mut impl SecretStore,text:&str)->Result<Vec<String>,&'static str>{
    if !pin_permitted(text){return Err("protected_or_changed")}
    let (old,mut rows)=load(store)?;
    if rows.iter().any(|r|r==text){return Ok(rows)}
    if rows.len()>=MAX_ROWS{return Err("limit")}
    if rows.iter().any(|r|fingerprint(r)==fingerprint(text)){return Err("identifier_collision")}
    rows.insert(0,text.to_owned());
    let data=encode(&rows)?;
    store.replace(old.as_deref(),Some(data.as_bytes()))?;
    Ok(rows)
}
fn unpin_with(store:&mut impl SecretStore,id:&str)->Result<Vec<String>,&'static str>{
    if !token(id){return Err("invalid_id")}
    let (old,mut rows)=load(store)?;
    let prior=rows.len();rows.retain(|r|fingerprint(r)!=id);
    if prior==rows.len(){return Err("changed")}
    if rows.is_empty(){store.replace(old.as_deref(),None)?;}
    else{let data=encode(&rows)?;store.replace(old.as_deref(),Some(data.as_bytes()))?;}
    Ok(rows)
}
fn text_with(store:&mut impl SecretStore,id:&str)->Result<String,&'static str>{
    if !token(id){return Err("invalid_id")}
    list_with(store)?.into_iter().find(|r|fingerprint(r)==id&&pin_permitted(r)).ok_or("changed")
}
pub(crate) fn ready()->bool{WalletStore::new().and_then(|s|s.status()).unwrap_or(false)}
pub fn status()->String{
    match WalletStore::new().and_then(|s|s.status()){
        Ok(true)=>r#"{"ok":true,"open":true}"#.into(),
        Ok(false)=>r#"{"ok":false,"open":false,"reason":"wallet_locked_or_unavailable"}"#.into(),
        Err(e)=>format!(r#"{{"ok":false,"open":false,"reason":{}}}"#,json::string(e))
    }
}
pub fn list()->String{WalletStore::new().and_then(|mut s|list_with(&mut s)).map(response).unwrap_or_else(error)}
pub fn pin(text:&str)->String{
    if !pin_permitted(text){return error("protected_or_changed")}
    let result=(||{let _lock=lock()?;let mut s=WalletStore::new()?;pin_with(&mut s,text)})();
    result.map(response).unwrap_or_else(error)
}
pub fn unpin(id:&str)->String{
    if !token(id){return error("invalid_id")}
    let result=(||{let _lock=lock()?;let mut s=WalletStore::new()?;unpin_with(&mut s,id)})();
    result.map(response).unwrap_or_else(error)
}
pub fn text(id:&str)->String{
    WalletStore::new().and_then(|mut s|text_with(&mut s,id)).map(|r|format!(r#"{{"available":true,"text":{}}}"#,json::string(&r)))
      .unwrap_or_else(|e|format!(r#"{{"available":false,"reason":{}}}"#,json::string(e)))
}
#[cfg(test)]mod tests{
    use super::*;
    #[derive(Default)]struct Mock{open:bool,data:Option<Vec<u8>>,reads:usize,writes:usize,changed:bool}
    impl SecretStore for Mock{
        fn read(&mut self)->Result<Option<Vec<u8>>,&'static str>{self.reads+=1;if !self.open{return Err("wallet_locked_or_unavailable")}Ok(self.data.clone())}
        fn replace(&mut self,expected:Option<&[u8]>,replacement:Option<&[u8]>)->Result<(),&'static str>{
            if !self.open{return Err("wallet_locked_or_unavailable")}
            if self.changed||self.data.as_deref()!=expected{return Err("wallet_changed")}
            self.writes+=1;self.data=replacement.map(|v|v.to_vec());Ok(())
        }
    }
    #[test]fn explicit_mock_locked_and_no_fallback(){
        let mut s=Mock::default();
        assert!(pin_with(&mut s,"a safe fixture phrase").is_err());assert!(s.data.is_none());assert_eq!(s.writes,0);
        assert!(list_with(&mut s).is_err());assert!(text_with(&mut s,&fingerprint("a safe fixture phrase")).is_err());
        s.open=true;assert_eq!(list_with(&mut s).unwrap().len(),0);assert_eq!(s.writes,0);
        let rows=pin_with(&mut s,"a safe fixture phrase").unwrap();assert_eq!(rows.len(),1);assert_eq!(s.writes,1);
        assert_eq!(text_with(&mut s,&fingerprint(&rows[0])).unwrap(),rows[0]);assert_eq!(pin_with(&mut s,&rows[0]).unwrap().len(),1);assert_eq!(s.writes,1);
        s.open=false;assert!(list_with(&mut s).is_err());assert!(unpin_with(&mut s,&fingerprint(&rows[0])).is_err());assert_eq!(s.writes,1);
        s.open=true;s.changed=true;assert!(unpin_with(&mut s,&fingerprint(&rows[0])).is_err());assert_eq!(s.writes,1);
        s.changed=false;assert!(unpin_with(&mut s,&fingerprint(&rows[0])).unwrap().is_empty());assert!(s.data.is_none());assert_eq!(s.writes,2);
    }
    #[test]fn policy_capacity_and_protocol(){
        let mut s=Mock{open:true,..Mock::default()};
        for text in ["password=bad","123456","https://user:fixture@example.invalid","file:///tmp/fixture","▨ 100x200"]{
            assert!(pin_with(&mut s,text).is_err());
        }
        assert_eq!(s.reads,0);assert_eq!(s.writes,0);
        for i in 0..MAX_ROWS{let text=format!("synthetic item {}",i);assert!(pin_with(&mut s,&text).is_ok());}
        assert!(pin_with(&mut s,"additional synthetic item").is_err());assert_eq!(s.writes,MAX_ROWS);
        s.data=Some(vec![0;MAX+1]);assert!(list_with(&mut s).is_err());
        assert_eq!(frame(None,Some(b"abc")).unwrap(),[255,255,255,255,0,0,0,3,97,98,99]);
        assert_eq!(frame(Some(b"abc"),None).unwrap(),[0,0,0,3,97,98,99]);
        assert!(frame(None,None).is_err());assert!(frame(None,Some(&vec![1;MAX+1])).is_err());
    }
}
