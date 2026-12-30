// SPDX-License-Identifier: GPL-3.0-or-later
//! Native Linux task manager; no command lines, environment reads or shell commands.
use crate::json;
use std::{collections::{BTreeMap,BTreeSet}, fs, path::{Path,PathBuf}, thread,time::{Duration,Instant},process::Command};

#[derive(Clone,Debug)]
struct Proc { pid:u32, ppid:u32, start:u64, ticks:u64, name:String, uid:u32, rss:Option<u64>, scope:Option<String>, trusted:bool }

fn parse_stat(s:&str)->Option<(u32,String,u32,u64,u64)> {
    let (p, tail)=s.split_once(" (")?;
    let (n, fields)=tail.rsplit_once(") ")?;
    let v:Vec<_>=fields.split_whitespace().collect();
    Some((p.parse().ok()?,n.into(),v.get(1)?.parse().ok()?,
        v.get(19)?.parse().ok()?,v.get(11)?.parse::<u64>().ok()?.checked_add(v.get(12)?.parse().ok()?)?))
}
fn status(s:&str)->Option<(u32,Option<u64>)> {
    let uid=s.lines().find_map(|s|s.strip_prefix("Uid:"))?;
    let ids:Vec<u32>=uid.split_whitespace().map(str::parse).collect::<Result<_,_>>().ok()?;
    if ids.len()!=4 || !ids.iter().all(|i|*i==ids[0]) {return None}
    let rss=s.lines().find_map(|s|s.strip_prefix("VmRSS:")).and_then(|s|s.split_whitespace().next()?.parse().ok());
    Some((ids[0],rss))
}
fn app_scope(s:&str,uid:u32)->Option<String> {
    let prefix=format!("user-{}.slice",uid);
    let service=format!("user@{}.service",uid);
    for line in s.lines() {
        let path=line.splitn(3,':').nth(2)?;
        let parts:Vec<_>=path.split('/').filter(|v|!v.is_empty()).collect();
        if parts.contains(&prefix.as_str()) && parts.contains(&service.as_str()) &&
            parts.contains(&"app.slice") {
            if let Some(scope)=parts.iter().find(|p|p.starts_with("app-")&&p.ends_with(".scope")&&p.len()<=256) {
                return Some((*scope).into())
            }
        }
    }
    None
}
fn protected(name:&str)->bool {
    let l=name.to_ascii_lowercase();
    ["kwin","plasma","chatgpt","codex","smooth","systemd","dbus","wireplumber","pipewire","xwayland","xorg","xvfb","lightdm","sddm","kdeinit","klauncher","kded","ksmserver","kglobalaccel","kactivitymanager","kaccess","ksecretd","kwallet","kscreen","ssh","sudo","polkit","xdg-","xrdp","gpg-agent","gnome-shell","gnome-session","xfce","dot-agent","agent","terminal","konsole","bash","zsh","fish","sh","tmux","screen","sshd","portal","kio","powerdevil","networkmanager","packagekit","bluetoothd","ibus","fcitx","docker","podman","sing-box","xray","qemu","libvirtd"].iter().any(|x| l==*x || (x.len()>3 && l.contains(x)))
}
fn readproc(root:&Path,pid:u32,uid:u32)->Option<Proc>{
    let d=root.join(pid.to_string());
    let first=fs::read_to_string(d.join("stat")).ok()?;
    let (id,name,ppid,start,ticks)=parse_stat(&first)?;
    if id!=pid{return None}
    let (owner,rss)=status(&fs::read_to_string(d.join("status")).ok()?)?;
    if owner!=uid{return None}
    let scope=fs::read_to_string(d.join("cgroup")).ok().and_then(|s|app_scope(&s,uid));
    let exe=fs::read_link(d.join("exe")).ok().and_then(|p|p.file_name().map(|n|n.to_string_lossy().into_owned()));
    let trusted=scope.as_ref().is_some_and(|s|!protected(s))&&exe.as_ref().is_some_and(|s|!protected(s))&&!protected(&name);
    let second=fs::read_to_string(d.join("stat")).ok()?;
    if parse_stat(&second).is_none_or(|(p,n,par,st,_)|p!=pid||n!=name||par!=ppid||st!=start){return None}
    Some(Proc{pid,ppid,start,ticks,name,uid:owner,rss,scope,trusted})
}
fn snapshot(root:&Path,uid:u32)->BTreeMap<u32,Proc>{
    fs::read_dir(root).into_iter().flatten().flatten().filter_map(|e|{
        let p=e.file_name().to_str()?.parse().ok()?;
        readproc(root,p,uid).map(|p|(p.pid,p))
    }).collect()
}
fn ancestors(map:&BTreeMap<u32,Proc>,pid:u32)->BTreeSet<u32>{
    let mut ids=BTreeSet::new();let mut cur=pid;
    while cur>0 && ids.insert(cur) && ids.len()<256{
        cur=match map.get(&cur){Some(p)=>p.ppid,None=>break};
    }
    ids
}
fn permitted(p:&Proc,map:&BTreeMap<u32,Proc>,self_id:u32,uid:u32)->bool{
    if uid==0 || p.uid!=uid || p.pid<=1 || !p.trusted || ancestors(map,self_id).contains(&p.pid){return false}
    // Prevent touching any helper of a protected application even if named differently.
    !ancestors(map,p.pid).into_iter().filter(|id|*id!=p.pid).filter_map(|id|map.get(&id))
        .any(|a| protected(&a.name) && a.scope.is_some())
}
fn group_root(p:&Proc,map:&BTreeMap<u32,Proc>)->u32 {
    let Some(scope)=&p.scope else {return p.pid};
    let mut cur=p.pid;let mut visited=BTreeSet::new();
    while visited.insert(cur) && visited.len()<128 {
        let Some(parent)=map.get(&map[&cur].ppid) else {break};
        if parent.scope.as_ref()!=Some(scope){break}
        cur=parent.pid;
    }
    cur
}
fn total_cpu(root:&Path)->Option<u64>{
    fs::read_to_string(root.join("stat")).ok()?.lines().next()?.split_whitespace().skip(1).take(8)
        .map(str::parse::<u64>).collect::<Result<Vec<_>,_>>().ok()?.into_iter().try_fold(0u64,u64::checked_add)
}
#[cfg(target_os="linux")]
unsafe extern "C" {fn getuid()->u32; fn syscall(n:isize,...)->isize;}
fn user()->u32 {unsafe{getuid()}}
fn resource_samples(root:&Path,map:&BTreeMap<u32,Proc>,uid:u32)->BTreeMap<u32,crate::task_resources::Sample>{
    if uid==0{return BTreeMap::new()}
    let mut budget=4096;let deadline=Instant::now()+Duration::from_millis(100);
    map.values().take(128).filter_map(|p|{
        if Instant::now()>=deadline{return None}
        let dir=root.join(p.pid.to_string());
        let same_identity=||->Option<()> {
            let (id,_,_,start,_)=parse_stat(&fs::read_to_string(dir.join("stat")).ok()?)?;
            let (owner,_)=status(&fs::read_to_string(dir.join("status")).ok()?)?;
            (id==p.pid&&start==p.start&&owner==uid&&p.uid==uid).then_some(())
        };
        same_identity()?;
        let data=crate::task_resources::sample(&dir,&mut budget,deadline);
        same_identity()?;Some((p.pid,data))
    }).collect()
}
fn row(p:&Proc,prev:&BTreeMap<u32,Proc>,delta:Option<u64>,map:&BTreeMap<u32,Proc>,uid:u32,resource:(Option<f64>,Option<f64>,Option<f64>))->String{
    let cpu=prev.get(&p.pid).filter(|a|a.start==p.start).and_then(|a|p.ticks.checked_sub(a.ticks))
        .zip(delta).filter(|(_,t)|*t>0).map(|(d,t)|100.0*d as f64/t as f64);
    format!(r#"{{"pid":{},"start":"{}","name":{},"ppid":{},"cpu":{},"rss_kib":{},"read_bytes_sec":{},"write_bytes_sec":{},"gpu_peak":{},"can_terminate":{}}}"#,
        p.pid,p.start,json::string(&p.name),p.ppid,json::percent(cpu),
        p.rss.map(|r|r.to_string()).unwrap_or("null".into()),num(resource.0),num(resource.1),json::percent(resource.2),permitted(p,map,std::process::id(),uid))
}
fn num(v:Option<f64>)->String{v.filter(|n|n.is_finite()&&*n>=0.).map(|n|format!("{n:.1}")).unwrap_or("null".into())}
pub fn list(extra:bool)->String {
    let root=Path::new("/proc");let uid=user();let a=snapshot(root,uid);let c1=total_cpu(root);let first=if extra{resource_samples(root,&a,uid)}else{BTreeMap::new()};
    thread::sleep(Duration::from_millis(220));
    let c2=total_cpu(root);let b=snapshot(root,uid);let second=if extra{resource_samples(root,&b,uid)}else{BTreeMap::new()};
    let resources=crate::task_resources::rates(&first,&second);
    let get=|p:&Proc| if a.get(&p.pid).is_some_and(|q|q.start==p.start){resources.get(&p.pid).copied().unwrap_or_default()}else{(None,None,None)};
    let delta=c1.zip(c2).and_then(|(a,b)|b.checked_sub(a));
    let mut groups:BTreeMap<u32,Vec<&Proc>>=BTreeMap::new();
    for p in b.values() {groups.entry(group_root(p,&b)).or_default().push(p)}
    let mut parts=Vec::new();
    for (pid,children) in groups {
        let top=&b[&pid];
        let mut rows=Vec::new();rows.push(row(top,&a,delta,&b,uid,get(top)));
        rows.extend(children.into_iter().filter(|p|p.pid!=pid).map(|p|row(p,&a,delta,&b,uid,get(p))));
        parts.push(format!(r#"{{"key":"{}:{}","name":{},"processes":[{}]}}"#,pid,top.start,json::string(&top.name),rows.join(",")));
    }
    format!(r#"{{"groups":[{}],"ok":true}}"#,parts.join(","))
}
fn error(message:&str)->String{format!(r#"{{"ok":false,"message":{}}}"#,json::string(message))}
pub fn terminate(pid:&str,start:&str)->String {
    let (Ok(pid),Ok(start))=(pid.parse::<u32>(),start.parse::<u64>()) else{return error("Invalid process identity")};
    let root=Path::new("/proc");let uid=user();
    let map=snapshot(root,uid);
    let Some(p)=map.get(&pid) else{return error("Process unavailable")};
    if start!=p.start || !permitted(p,&map,std::process::id(),uid){return error("Protected or changed process; nothing sent")}
    #[cfg(any(target_arch="x86_64",target_arch="aarch64",target_arch="riscv64"))]
    {
        use std::os::fd::{FromRawFd,OwnedFd,AsRawFd};
        // pidfd pins the Linux process identity; no PID-only signal fallback.
        let fd=unsafe{syscall(434,pid,0u32)};
        if fd<0{return error("Cannot safely open process handle")}
        let fd=unsafe{OwnedFd::from_raw_fd(fd as i32)};
        let current=snapshot(root,uid);
        let Some(q)=current.get(&pid) else{return error("Process disappeared")};
        if q.start!=start || q.uid!=p.uid || q.scope!=p.scope || q.name!=p.name ||
            !permitted(q,&current,std::process::id(),uid){return error("Process identity changed; nothing sent")}
        let res=unsafe{syscall(424,fd.as_raw_fd(),15i32,std::ptr::null::<u8>(),0u32)};
        if res==0 {return r#"{"ok":true,"message":"SIGTERM requested"}"#.into()}
        error("SIGTERM was not sent")
    }
    #[cfg(not(any(target_arch="x86_64",target_arch="aarch64",target_arch="riscv64")))]
    error("Safe pidfd operation unavailable")
}
// User-only XDG desktop entries. Do not expose Exec, arguments or full paths.
use std::{io::{Read,Write},hash::{Hash,Hasher},os::unix::fs::{MetadataExt,OpenOptionsExt,PermissionsExt},os::fd::AsRawFd};
const NOFOLLOW:i32=0x20000;
const DIRECTORY:i32=0x10000;
fn safe_name(n:&str)->bool {
    n.len()<=240 && n.ends_with(".desktop") && n.len()>8 && !n.starts_with('.') &&
        !n.contains('/') && !n.contains('\\') && !n.chars().any(|c|c.is_control())
}
fn user_config()->Option<PathBuf>{
    std::env::var_os("XDG_CONFIG_HOME").map(PathBuf::from).filter(|p|p.is_absolute())
        .or_else(||std::env::var_os("HOME").map(PathBuf::from).filter(|p|p.is_absolute()).map(|p|p.join(".config")))
}
fn open_user_dir(dir:&Path,uid:u32)->Option<fs::File>{
    if uid==0 || !dir.is_absolute(){return None}
    // Reject symlinks throughout the directory chain and anchor operations to the opened fd.
    let mut path=PathBuf::new();
    for c in dir.components(){
        match c{std::path::Component::RootDir|std::path::Component::Normal(_)=>path.push(c),_=>return None}
        let m=fs::symlink_metadata(&path).ok()?;
        if !m.is_dir() || m.file_type().is_symlink(){return None}
    }
    let f=fs::OpenOptions::new().read(true).custom_flags(DIRECTORY|NOFOLLOW).open(dir).ok()?;
    let m=f.metadata().ok()?;
    (m.uid()==uid && m.mode()&0o022==0).then_some(f)
}
fn anchored(dir:&fs::File)->PathBuf{PathBuf::from(format!("/proc/self/fd/{}",dir.as_raw_fd()))}
#[derive(Clone,Debug)]
struct DesktopEntry{filename:String,name:String,hidden:bool,token:Option<String>}
fn desktop_fields(s:&str)->Option<(Option<String>,bool)> {
    let mut inside=false;let mut section_count=0;let mut name=None;let mut hidden=None;
    for raw in s.lines(){
        let l=raw.trim_end_matches('\r');
        if l.starts_with('[') {inside=l=="[Desktop Entry]";if inside{section_count+=1;}continue}
        if !inside{continue}
        if let Some(v)=l.strip_prefix("Name="){name=Some(v.trim().to_owned())}
        if let Some(v)=l.strip_prefix("Hidden="){
            if hidden.is_some(){return None}
            hidden=Some(match v.trim(){ "true"=>true,"false"=>false,_=>return None });
        }
    }
    if section_count!=1{return None}
    Some((name,hidden.unwrap_or(false)))
}
fn open_entry(path:&Path)->Option<(fs::File,fs::Metadata,String)>{
    let mut f=fs::OpenOptions::new().read(true).custom_flags(NOFOLLOW|0x800).open(path).ok()?; // O_NONBLOCK avoids FIFO hangs.
    let m=f.metadata().ok()?;
    if !m.is_file() || m.len()>65536{return None}
    let mut bytes=Vec::new();
    (&mut f).take(65537).read_to_end(&mut bytes).ok()?;
    let after=f.metadata().ok()?;
    if bytes.len()>65536 || identity(&m)!=identity(&after) {return None}
    Some((f,m,String::from_utf8(bytes).ok()?))
}
fn identity(m:&fs::Metadata)->(u64,u64,u32,u64,i64,i64,i64,i64,u32,u64) {
    (m.dev(),m.ino(),m.uid(),m.len(),m.mtime(),m.mtime_nsec(),m.ctime(),m.ctime_nsec(),m.mode(),m.nlink())
}
fn desktop_token(name:&str,m:&fs::Metadata,contents:&str,uid:u32)->Option<String>{
    if !safe_name(name) || uid==0 || m.uid()!=uid || m.nlink()!=1 || m.mode()&0o022!=0{return None}
    let mut h=std::collections::hash_map::DefaultHasher::new();
    name.hash(&mut h);identity(m).hash(&mut h);contents.hash(&mut h);
    Some(format!("{:016x}",h.finish()))
}
fn desktop_entries(dir:&Path,uid:Option<u32>)->Vec<DesktopEntry>{
    fs::read_dir(dir).into_iter().flatten().flatten().filter_map(|e|{
        let filename=e.file_name().to_str()?.to_owned();
        if !safe_name(&filename)||!e.file_type().ok()?.is_file(){return None}
        let (_,m,text)=open_entry(&e.path())?;
        let (name,hidden)=desktop_fields(&text)?;
        Some(DesktopEntry{filename:filename.clone(),name:name.unwrap_or(filename.clone()),hidden,
            token:uid.and_then(|u|desktop_token(&filename,&m,&text,u))})
    }).collect()
}
pub fn startups()->String{
    let uid=user();
    let mut items=BTreeMap::new();
    let mut dirs:Vec<PathBuf>=std::env::var_os("XDG_CONFIG_DIRS").map(|v|std::env::split_paths(&v).filter(|p|p.is_absolute()).collect()).unwrap_or_else(||vec!["/etc/xdg".into()]);
    dirs.reverse();
    for dir in dirs {for item in desktop_entries(&dir.join("autostart"),None){items.insert(item.filename.clone(),item);}}
    if let Some(dir)=user_config(){
        let dir=dir.join("autostart");
        if let Some(f)=open_user_dir(&dir,uid){
            for item in desktop_entries(&anchored(&f),Some(uid)){items.insert(item.filename.clone(),item);}
        } else {
            for item in desktop_entries(&dir,None){items.insert(item.filename.clone(),item);}
        }
    }
    let rows=items.into_values().map(|item|format!(r#"{{"name":{},"hidden":{},"custom":{},"token":{}}}"#,
            json::string(&item.name),item.hidden,item.token.is_some(),item.token.as_deref().map(json::string).unwrap_or("null".into()))).collect::<Vec<_>>();
    format!(r#"{{"items":[{}]}}"#,rows.join(","))
}
fn rewrite_hidden(old:&str,want:bool)->Option<String>{
    let (_,hidden)=desktop_fields(old)?;
    if hidden==want{return None}
    let mut out=String::new();let mut inside=false;let mut written=false;
    let newline=if old.contains("\r\n"){"\r\n"}else{"\n"};
    let field=if want{"Hidden=true"}else{"Hidden=false"};
    for line in old.split_inclusive('\n') {
        let stripped=line.trim_end_matches(['\r','\n']);
        if stripped.starts_with('['){
            if inside&&!written {if !out.ends_with('\n'){out.push_str(newline)}out.push_str(field);out.push_str(newline);written=true}
            inside=stripped=="[Desktop Entry]";
        }
        if inside && stripped.starts_with("Hidden=") {
            out.push_str(field);
            if line.ends_with("\r\n"){out.push_str("\r\n")}else if line.ends_with('\n'){out.push('\n')}
            written=true;
        }else{out.push_str(line);}
    }
    if inside&&!written{if !out.ends_with('\n'){out.push_str(newline)}out.push_str(field);out.push_str(newline);written=true}
    written.then_some(out)
}
fn write_new(path:&Path,text:&str,mode:u32)->std::io::Result<()>{
    let mut f=fs::OpenOptions::new().write(true).create_new(true).mode(mode).custom_flags(NOFOLLOW).open(path)?;
    f.set_permissions(fs::Permissions::from_mode(mode))?;
    f.write_all(text.as_bytes())?;f.sync_all()
}
fn update_startup(dir:&Path,uid:u32,token:&str,want:bool)->Result<(),&'static str>{
    if token.len()!=16 || !token.bytes().all(|b|b.is_ascii_hexdigit()){return Err("Invalid entry token")}
    let f=open_user_dir(dir,uid).ok_or("User autostart directory unavailable")?;
    let anchored=anchored(&f);
    let matches:Vec<_>=desktop_entries(&anchored,Some(uid)).into_iter().filter(|e|e.token.as_deref()==Some(token)).collect();
    if matches.len()!=1{return Err("Entry changed or is not a user-owned regular file")}
    let entry=&matches[0];
    let path=anchored.join(&entry.filename);
    let (_,m,old)=open_entry(&path).ok_or("Entry unavailable")?;
    if desktop_token(&entry.filename,&m,&old,uid).as_deref()!=Some(token){return Err("Entry changed")}
    let new=rewrite_hidden(&old,want).ok_or("Already set or invalid desktop entry")?;
    let ts=std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map_err(|_|"Clock unavailable")?.as_nanos();
    let backup=anchored.join(format!(".smooth-autostart-{token}-{ts}.bak"));
    write_new(&backup,&old,0o600).map_err(|_|"Backup failed; nothing changed")?;
    let temp=anchored.join(format!(".smooth-autostart-{token}-{ts}.tmp"));
    if write_new(&temp,&new,m.mode()&0o777).is_err(){let _=fs::remove_file(&temp);return Err("Temporary write failed")}
    let same=open_entry(&path).is_some_and(|(_,n,t)|desktop_token(&entry.filename,&n,&t,uid).as_deref()==Some(token));
    if !same{let _=fs::remove_file(&temp);return Err("Entry changed; nothing replaced")}
    if fs::rename(&temp,&path).is_err(){let _=fs::remove_file(&temp);return Err("Atomic update failed")}
    if f.sync_all().is_err(){return Err("Entry updated but directory sync failed; backup retained")}
    Ok(())
}
pub fn startup_set(token:&str,state:&str)->String{
    let want=match state{"hidden"=>true,"allowed"=>false,_=>return error("Invalid startup state")};
    let Some(dir)=user_config() else{return error("User config unavailable")};
    match update_startup(&dir.join("autostart"),user(),token,want){
        Ok(())=>r#"{"ok":true,"message":"Saved; private backup retained"}"#.into(),Err(e)=>error(e)
    }
}
pub fn open_startups()->String{
    match Command::new("systemsettings").arg("kcm_autostart").spawn(){
        Ok(_)=>r#"{"ok":true}"#.into(),Err(_)=>error("KDE autostart settings unavailable")
    }
}
#[cfg(test)]
mod tests{
    use super::*;
    fn proc(pid:u32,ppid:u32,name:&str,trusted:bool,scope:Option<&str>)->Proc{
        Proc{pid,ppid,start:42,ticks:10,name:name.into(),uid:1000,rss:None,scope:scope.map(str::to_owned),trusted}
    }
    #[test]fn stat_handles_parens(){let s="123 (a ) b) S 9 0 0 0 0 0 0 0 0 0 20 30 0 0 0 0 0 0 12345";
        assert_eq!(parse_stat(s),Some((123,"a ) b".into(),9,12345,50)));}
    #[test]fn uid_must_be_identical(){assert_eq!(status("Uid: 1000 1000 1000 1000\nVmRSS: 512 kB"),Some((1000,Some(512))));assert!(status("Uid: 0 1000 1000 1000").is_none());}
    #[test]fn scope_and_protection(){assert!(app_scope("0::/user.slice/user-1000.slice/user@1000.service/app.slice/app-firefox.scope",1000).is_some());assert!(app_scope("0::/system.slice/app-firefox.scope",1000).is_none());assert!(protected("app-org.kde.plasmashell.scope"));assert!(protected("ChatGPT"));}
    #[test]fn grouping_and_safe_termination(){
        let scope=Some("app-example.scope");
        let p=proc(10,2,"example",true,scope);let q=proc(11,10,"helper",true,scope);
        let own=proc(12,11,"smooth",false,Some("app-smooth.scope"));
        let m=BTreeMap::from([(10,p.clone()),(11,q.clone()),(12,own)]);
        assert_eq!(group_root(&q,&m),10);assert!(!permitted(&p,&m,12,1000));assert!(permitted(&q,&m,90,1000));assert!(!permitted(&p,&m,90,0));
        let bad=proc(10,2,"ChatGPT",false,scope);let m=BTreeMap::from([(10,bad),(11,q.clone())]);assert!(!permitted(&q,&m,90,1000));
    }
    #[test]fn rewrite_only_hidden(){
        let old="[Desktop Entry]\r\nName=Demo\r\nExec=DO_NOT_OUTPUT\r\n[Other]\r\nHidden=false\r\n";
        let new=rewrite_hidden(old,true).unwrap();
        assert_eq!(new,"[Desktop Entry]\r\nName=Demo\r\nExec=DO_NOT_OUTPUT\r\nHidden=true\r\n[Other]\r\nHidden=false\r\n");
        assert!(rewrite_hidden("[Desktop Entry]\nHidden=true\nHidden=false\n",true).is_none());
        assert_eq!(rewrite_hidden("[Desktop Entry]\nHidden=true",false).unwrap(),"[Desktop Entry]\nHidden=false");
    }
    #[test]fn startup_fixture_atomic_backup_stale_and_symlink(){
        let uid=user();if uid==0{return}
        use std::os::unix::fs::symlink;
        let dir=std::env::temp_dir().join(format!("smooth-autostart-test-{}-{}",std::process::id(),std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).unwrap().as_nanos()));
        fs::create_dir(&dir).unwrap();fs::set_permissions(&dir,fs::Permissions::from_mode(0o700)).unwrap();
        let path=dir.join("fake.desktop");let old="[Desktop Entry]\nName=Demo\nExec=synthetic-not-executed\n";
        write_new(&path,old,0o600).unwrap();
        symlink(&path,dir.join("link.desktop")).unwrap();
        let f=open_user_dir(&dir,uid).unwrap();let entries=desktop_entries(&anchored(&f),Some(uid));
        assert_eq!(entries.len(),1);let token=entries[0].token.as_ref().unwrap();
        assert!(update_startup(&dir,uid,token,true).is_ok());
        let new=fs::read_to_string(&path).unwrap();assert_eq!(new,format!("{old}Hidden=true\n"));
        assert!(update_startup(&dir,uid,token,false).is_err());
        let backups:Vec<_>=fs::read_dir(&dir).unwrap().flatten().filter(|e|e.path().extension().is_some_and(|x|x=="bak")).collect();
        assert_eq!(backups.len(),1);assert_eq!(backups[0].metadata().unwrap().mode()&0o777,0o600);
        assert_eq!(fs::read_to_string(backups[0].path()).unwrap(),old);
        fs::remove_dir_all(&dir).unwrap();
    }
}
