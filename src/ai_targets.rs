// SPDX-License-Identifier: GPL-3.0-only
//! Explicit user-selected AI task navigation metadata. No transcript/DB/API scans or model invocation.
//! Only fixed navigation-only scheme and known system desktop application; no arbitrary commands.
use crate::{feeds::{parse,V},json};
use std::{collections::{BTreeMap,BTreeSet},fs::{self,OpenOptions},hash::{Hash,Hasher},io::{Read,Write},os::unix::fs::{MetadataExt,OpenOptionsExt,PermissionsExt},path::{Path,PathBuf,Component},process::{Command,Stdio},time::{SystemTime,UNIX_EPOCH}};
const MAX:usize=128*1024;
const MAX_ROWS:usize=64;
const NOFOLLOW:i32=0x20000;
const NONBLOCK:i32=0x800;
unsafe extern "C"{fn getuid()->u32;}
fn uid()->u32{unsafe{getuid()}}
fn now()->i64{SystemTime::now().duration_since(UNIX_EPOCH).map(|d|d.as_secs()as i64).unwrap_or(0)}
fn safe_path(path:&Path)->bool{
    if !path.is_absolute(){return false}
    let mut p=PathBuf::new();
    for c in path.components(){
        match c{Component::RootDir|Component::Normal(_)=>p.push(c),_=>return false}
        let Ok(m)=fs::symlink_metadata(&p)else{return false};
        if m.file_type().is_symlink(){return false}
        if p!=path&&!m.is_dir(){return false}
    }
    true
}
fn owner_file(meta:&fs::Metadata,owner:u32,limit:usize)->bool{
    meta.is_file()&&meta.uid()==owner&&meta.mode()&0o022==0&&meta.len()<=limit as u64
}
fn ident(m:&fs::Metadata)->(u64,u64,u64,i64,i64,i64,i64,u32,u32){
    (m.dev(),m.ino(),m.len(),m.mtime(),m.mtime_nsec(),m.ctime(),m.ctime_nsec(),m.uid(),m.mode())
}
fn read_checked(path:&Path,who:u32,limit:usize)->Option<(String,fs::Metadata)>{
    if !safe_path(path){return None}
    let mut f=OpenOptions::new().read(true).custom_flags(NOFOLLOW|NONBLOCK).open(path).ok()?;
    let m=f.metadata().ok()?;
    if !owner_file(&m,who,limit){return None}
    let mut bytes=Vec::new();(&mut f).take(limit as u64+1).read_to_end(&mut bytes).ok()?;
    if bytes.len()>limit||ident(&m)!=ident(&f.metadata().ok()?)||ident(&m)!=ident(&fs::symlink_metadata(path).ok()?){return None}
    Some((String::from_utf8(bytes).ok()?,m))
}
fn workspace_ok(path:&Path,who:u32)->bool{
    who!=0&&path.as_os_str().len()<=1024&&safe_path(path)&&fs::symlink_metadata(path).is_ok_and(|m|m.is_dir()&&m.uid()==who&&m.mode()&0o022==0)
}
fn allowed(v:&V,keys:&[&str])->bool{matches!(v,V::Obj(m)if m.keys().all(|k|keys.contains(&k.as_str())))}
fn field<'a>(v:&'a V,k:&str)->Option<&'a str>{v.get(k)?.str()}
fn uuid(s:&str)->bool{
    s.len()==36&&s.bytes().enumerate().all(|(i,b)|if [8,13,18,23].contains(&i){b==b'-'}else{b.is_ascii_hexdigit()})
}
fn safe_id(s:&str)->bool{
    (8..=96).contains(&s.len())&&s.bytes().all(|b|b.is_ascii_alphanumeric()||b==b'-'||b==b'_')&&!s.starts_with('-')&&!crate::secrets::looks_secret(s)
}
fn target_id(provider:&str,id:&str)->bool{
    safe_id(id)&&match provider{
     "opencode"=>id.starts_with("ses_")&&id.len()>=12,
     "t3"|"codex"|"claude"|"copilot"=>uuid(id),
     "gemini"|"antigravity"|"other"=>true,_=>false
    }
}
#[derive(Clone,Debug)]
struct Target{provider:String,id:String,environment:Option<String>,workspace:PathBuf,status:String}
struct Snapshot{observed:i64,rows:Vec<Target>,marker:u64}
fn parse_targets(data:&str,who:u32,at:i64)->Option<(i64,Vec<Target>)>{
    let v=parse(data)?;
    if !allowed(&v,&["schema","observed_at","rows"])||field(&v,"schema")!=Some("smooth-agent-targets-v1"){return None}
    let observed=v.get("observed_at")?.num()?;
    if observed.fract()!=0.0||observed<0.0||observed>at as f64+30.0{return None}
    let observed=observed as i64;
    let rows=v.get("rows")?.arr()?;
    if rows.len()>MAX_ROWS{return None}
    let mut found=Vec::new();let mut unique=BTreeSet::new();
    for row in rows{
        if !allowed(row,&["provider","task_id","environment_id","local_workspace","local","status"])||row.get("local")?.boolean()!=Some(true){return None}
        let provider=field(row,"provider")?;
        let id=field(row,"task_id").filter(|id|target_id(provider,id))?;
        let environment=match row.get("environment_id"){
            None|Some(V::Null)=>None,
            Some(v)=>Some(v.str()?.to_owned()),
        };
        // T3's local environment id is part of the navigation route, never an address or credential.
        if provider=="t3"{
            if !environment.as_deref().is_some_and(uuid){return None}
        }else if environment.is_some(){return None}
        let workspace=PathBuf::from(field(row,"local_workspace")?);
        if !workspace_ok(&workspace,who){return None}
        let status=field(row,"status").filter(|s|matches!(*s,"working"|"waiting"|"done"|"failed"|"idle"|"unknown"))?;
        if !unique.insert((provider.to_owned(),id.to_owned(),environment.clone())){return None}
        found.push(Target{provider:provider.into(),id:id.into(),environment,workspace,status:status.into()});
    }
    Some((observed,found))
}
fn load(path:&Path,who:u32,at:i64)->Option<Snapshot>{
    if who==0||path.extension()?.to_str()? != "json" {return None}
    let (data,meta)=read_checked(path,who,MAX)?;
    let (observed,rows)=parse_targets(&data,who,at)?;
    let mut h=std::collections::hash_map::DefaultHasher::new();
    path.hash(&mut h);ident(&meta).hash(&mut h);data.hash(&mut h);
    Some(Snapshot{observed,rows,marker:h.finish()})
}
fn token(snapshot:&Snapshot,index:usize)->String{
    let mut h=std::collections::hash_map::DefaultHasher::new();
    snapshot.marker.hash(&mut h);index.hash(&mut h);
    format!("{:016x}",h.finish())
}
fn fresh(snapshot:&Snapshot,at:i64)->bool{at>=snapshot.observed-30&&at-snapshot.observed<=86400}
fn uri(row:&Target)->Option<String>{
    // Only URI routes for already existing sessions; no query/prompt, resume, create or send.
    match row.provider.as_str(){
        "t3" if uuid(&row.id)=>Some(format!("t3code://threads/{}/{}",row.environment.as_deref().filter(|s|uuid(s))?,row.id)),
        "opencode" if target_id("opencode",&row.id)=>Some(format!("opencode://session/{}",row.id)),
        _=>None,
    }
}
fn spec(provider:&str)->Option<(&'static str,&'static [&'static str],&'static [&'static str])>{
    match provider{
        "t3"=>Some(("t3code",&["t3code.desktop","com.t3tools.T3Code.desktop"],&["t3code","T3 Code","t3code-desktop"])),
        "opencode"=>Some(("opencode",&["ai.opencode.desktop.desktop","opencode-desktop.desktop"],&["opencode-desktop","@opencode-aidesktop"])),
        _=>None
    }
}
fn trusted_binary(path:&Path)->bool{
    // Resolve package symlinks once, then inspect every canonical component.
    let Ok(real)=fs::canonicalize(path)else{return false};
    if ![Path::new("/usr/bin"),Path::new("/usr/local/bin"),Path::new("/opt")].iter().any(|r|real.starts_with(r)){return false}
    let mut cur=PathBuf::new();
    for c in real.components(){
        cur.push(c);
        let Ok(m)=fs::symlink_metadata(&cur)else{return false};
        if m.uid()!=0||m.mode()&0o022!=0||m.file_type().is_symlink(){return false}
        if cur==real{return m.is_file()&&m.mode()&0o111!=0}
        if !m.is_dir(){return false}
    }
    false
}
fn exec_spec(value:&str,names:&[&str])->Option<PathBuf>{
    let (program,rest)=if let Some(q)=value.strip_prefix('"'){q.split_once('"')?}else{value.split_once(char::is_whitespace)?};
    // An official scheme launcher needs exactly one URL placeholder. No shell, flags or parameters.
    if !matches!(rest.trim(),"%U"|"%u"){return None}
    if program.contains([';','|','&','<','>','`','$','\\']){return None}
    let p=Path::new(program);
    let name=p.file_name()?.to_str()?;
    if !names.contains(&name){return None}
    if p.is_absolute(){Some(p.to_owned())}else if p.parent().is_some_and(|p|p.as_os_str().is_empty()){Some(Path::new("/usr/bin").join(p))}else{None}
}
fn desktop_exec(text:&str,scheme:&str,names:&[&str])->Option<PathBuf>{
    let mut inside=false;let mut data=BTreeMap::new();
    for raw in text.lines(){
        let line=raw.trim();
        if line.starts_with('['){if inside{break}inside=line=="[Desktop Entry]";continue}
        if !inside||line.starts_with('#'){continue}
        let Some((k,v))=line.split_once('=')else{continue};
        if data.insert(k,v).is_some(){return None}
    }
    if data.get("Type")!=Some(&"Application")||data.get("Terminal")==Some(&"true")||data.get("Hidden")==Some(&"true"){return None}
    let wanted=format!("x-scheme-handler/{scheme}");
    if !data.get("MimeType")?.split(';').any(|v|v==wanted){return None}
    exec_spec(data.get("Exec")?,names)
}
fn launch_binary(provider:&str)->Option<PathBuf>{
    let (scheme,ids,names)=spec(provider)?;
    for id in ids{
        let path=Path::new("/usr/share/applications").join(id);
        let Some((s,_))=read_checked(&path,0,65536)else{continue};
        if let Some(p)=desktop_exec(&s,scheme,names).filter(|p|trusted_binary(p)){return fs::canonicalize(p).ok()}
    }
    None
}
fn selected<'a>(snapshot:&'a Snapshot,id:&str,at:i64)->Option<&'a Target>{
    if !fresh(snapshot,at)||id.len()!=16||!id.bytes().all(|b|b.is_ascii_hexdigit()){return None}
    let mut matching=snapshot.rows.iter().enumerate().filter(|(i,_)|token(snapshot,*i)==id);
    let (_,row)=matching.next()?;if matching.next().is_some(){return None}Some(row)
}
fn result(ok:bool,reason:&str)->String{format!(r#"{{"ok":{ok},"reason":{}}}"#,json::string(reason))}
fn path_token(hex:&str)->Option<PathBuf>{
    let value=crate::apps::unhex(hex)?;
    let p=PathBuf::from(&value);
    (p.is_absolute()&&!value.chars().any(|c|c.is_control())).then_some(p)
}
fn list_at(path:&Path,who:u32,at:i64,has_handler:impl Fn(&str)->bool,has_dolphin:bool)->String{
    let Some(s)=load(path,who,at)else{return r#"{"ok":false,"reason":"invalid_selected_export","items":[]}"#.into()};
    let fresh=fresh(&s,at);
    let rows=s.rows.iter().enumerate().map(|(i,r)|format!(r#"{{"ordinal":{},"token":{},"provider":{},"status":{},"can_open_task":{},"can_open_workspace":{}}}"#,
        i+1,json::string(&token(&s,i)),json::string(&r.provider),json::string(&r.status),fresh&&uri(r).is_some()&&has_handler(&r.provider),fresh&&has_dolphin&&workspace_ok(&r.workspace,who))).collect::<Vec<_>>();
    format!(r#"{{"ok":true,"observed_at":{},"stale":{},"items":[{}]}}"#,s.observed,!fresh,rows.join(","))
}
pub fn list(hex:&str)->String{
    let Some(p)=path_token(hex)else{return r#"{"ok":false,"reason":"invalid_selected_export","items":[]}"#.into()};
    // Exact known system launchers only, only for selected providers that have a navigation URI.
    let available=std::cell::RefCell::new(BTreeMap::<String,bool>::new());
    list_at(&p,uid(),now(),|name|*available.borrow_mut().entry(name.into()).or_insert_with(||launch_binary(name).is_some()),
        trusted_binary(Path::new("/usr/bin/dolphin")))
}
fn spawn_known(program:&Path,args:&[&str])->bool{
    // No shell or arbitrary command strings. Null stdio prevents logging task identifiers.
    Command::new(program).args(args).stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::null()).spawn().is_ok()
}
fn open_at(path:&Path,id:&str,action:&str,who:u32,at:i64,handler:impl Fn(&str)->Option<PathBuf>,file_manager:Option<&Path>,mut run:impl FnMut(&Path,&[&str])->bool)->String{
    let Some(s)=load(path,who,at)else{return result(false,"invalid_selected_export")};
    let Some(row)=selected(&s,id,at)else{return result(false,"changed_or_stale_export")};
    if !workspace_ok(&row.workspace,who){return result(false,"workspace_unavailable")}
    match action{
        "task"=>{
            let Some(link)=uri(row)else{return result(false,"provider_navigation_unsupported")};
            let Some(program)=handler(&row.provider)else{return result(false,"verified_native_launcher_unavailable")};
            if run(&program,&[&link]){result(true,"navigation_requested")}else{result(false,"navigation_failed")}
        }
        "workspace"=>{
            let Some(d)=file_manager else{return result(false,"verified_file_manager_unavailable")};
            let Some(path)=row.workspace.to_str()else{return result(false,"workspace_unavailable")};
            if run(d,&["--",path]){result(true,"workspace_requested")}else{result(false,"navigation_failed")}
        }
        _=>result(false,"unknown_action"),
    }
}
pub fn open(hex:&str,id:&str,action:&str)->String{
    let Some(p)=path_token(hex)else{return result(false,"invalid_selected_export")};
    let dolphin=Path::new("/usr/bin/dolphin");
    open_at(&p,id,action,uid(),now(),launch_binary,trusted_binary(dolphin).then_some(dolphin),spawn_known)
}
fn summary(snapshot:&Snapshot)->String{
    let mut counts=BTreeMap::new();
    for row in &snapshot.rows{*counts.entry((row.provider.as_str(),row.status.as_str())).or_insert(0usize)+=1;}
    let counts=counts.into_iter().map(|((p,s),n)|format!(r#"{{"provider":{},"status":{},"count":{n}}}"#,json::string(p),json::string(s))).collect::<Vec<_>>();
    format!(r#"{{"schema":"smooth-agent-counts-v1","observed_at":{},"counts":[{}]}}"#,snapshot.observed,counts.join(","))
}
fn save_summary(path:&Path,who:u32,data:&str)->Option<()>{
    if who==0||!path.is_absolute()||path.extension()?.to_str()? !="json"||!safe_path(path.parent()?){return None}
    let parent=fs::symlink_metadata(path.parent()?).ok()?;
    if !parent.is_dir()||parent.uid()!=who||parent.mode()&0o022!=0{return None}
    let mut f=OpenOptions::new().write(true).create_new(true).mode(0o600).custom_flags(NOFOLLOW).open(path).ok()?;
    if f.set_permissions(fs::Permissions::from_mode(0o600)).and_then(|_|f.write_all(data.as_bytes())).and_then(|_|f.sync_all()).is_err(){drop(f);let _=fs::remove_file(path);return None}
    Some(())
}
pub fn export(source:&str,dest:&str)->String{
    let who=uid();let Some(src)=path_token(source)else{return result(false,"invalid_selected_export")};
    let Some(dst)=path_token(dest)else{return result(false,"invalid_destination")};
    let Some(snapshot)=load(&src,who,now())else{return result(false,"invalid_selected_export")};
    if save_summary(&dst,who,&summary(&snapshot)).is_some(){result(true,"aggregate_saved")}else{result(false,"destination_unsafe_or_exists")}
}
#[cfg(test)]mod tests{
    use super::*;
    fn fixture(path:&Path,id:&str,provider:&str,extra:&str)->String{
        let env=if provider=="t3"{r#","environment_id":"01234567-89ab-cdef-0123-456789abcdef""#}else{""};
        format!(r#"{{"schema":"smooth-agent-targets-v1","observed_at":100,"rows":[{{"provider":"{provider}","task_id":"{id}","local_workspace":{},"local":true,"status":"waiting"{env}{extra}}}]}}"#,json::string(path.to_str().unwrap()))
    }
    #[test]fn known_navigation_only(){
        let a=Target{provider:"t3".into(),id:"01234567-89ab-cdef-0123-456789abcdef".into(),environment:Some("ffffffff-89ab-cdef-0123-456789abcdef".into()),workspace:"/tmp/fixture".into(),status:"waiting".into()};
        assert_eq!(uri(&a).unwrap(),"t3code://threads/ffffffff-89ab-cdef-0123-456789abcdef/01234567-89ab-cdef-0123-456789abcdef");
        let bad=Target{id:"abc?prompt=run".into(),..a.clone()};assert!(uri(&bad).is_none());
        let op=Target{provider:"opencode".into(),id:"ses_abcdef012345".into(),environment:None,..a.clone()};assert_eq!(uri(&op).unwrap(),"opencode://session/ses_abcdef012345");
        let bad=Target{provider:"claude".into(),..a};assert!(uri(&bad).is_none());
        let d="[Desktop Entry]\nType=Application\nMimeType=x-scheme-handler/opencode;\nExec=opencode-desktop %U\n";
        assert_eq!(desktop_exec(d,"opencode",&["opencode-desktop"]),Some("/usr/bin/opencode-desktop".into()));
        assert!(desktop_exec(&d.replace("opencode-desktop %U","sh -c %U"),"opencode",&["opencode-desktop"]).is_none());
        assert!(desktop_exec(&d.replace("%U","--prompt %U"),"opencode",&["opencode-desktop"]).is_none());
    }
    #[test]fn fixture_privacy_stale_identity_and_export(){
        let who=uid();if who==0{return}
        use std::os::unix::fs::{DirBuilderExt,symlink};
        let base=std::env::temp_dir().join(format!("smooth-targets-{}-{}",std::process::id(),SystemTime::now().duration_since(UNIX_EPOCH).unwrap().as_nanos()));
        fs::DirBuilder::new().mode(0o700).create(&base).unwrap();
        let workspace=base.join("workspace-fixture");fs::DirBuilder::new().mode(0o700).create(&workspace).unwrap();
        let p=base.join("approved.json");let content=fixture(&workspace,"ses_abcdef012345","opencode","");
        fs::write(&p,&content).unwrap();fs::set_permissions(&p,fs::Permissions::from_mode(0o600)).unwrap();
        let s=load(&p,who,120).unwrap();let key=token(&s,0);assert!(selected(&s,&key,120).is_some());assert!(selected(&s,&key,90000).is_none());
        let output=list_at(&p,who,120,|_|true,true);assert!(output.contains(r#""can_open_task":true"#));assert!(!output.contains("ses_")&&!output.contains("workspace-fixture"));
        let disabled=list_at(&p,who,120,|_|false,false);assert!(disabled.contains(r#""can_open_task":false"#));
        let mut calls=Vec::new();
        let reply=open_at(&p,&key,"task",who,120,|provider|{assert_eq!(provider,"opencode");Some("/fixture/opencode-desktop".into())},None,|program,args|{
            calls.push((program.to_owned(),args.iter().map(|x|x.to_string()).collect::<Vec<_>>()));true
        });
        assert!(reply.contains(r#""ok":true"#));assert_eq!(calls,vec![(PathBuf::from("/fixture/opencode-desktop"),vec!["opencode://session/ses_abcdef012345".into()])]);
        let fail=open_at(&p,&key,"resume",who,120,|_|panic!("unknown action must not resolve handler"),None,|_,_|panic!("must not spawn"));
        assert!(fail.contains("unknown_action"));
        let fallback=open_at(&p,&key,"workspace",who,120,|_|panic!("workspace must not resolve provider"),Some(Path::new("/fixture/dolphin")),|program,args|{
            assert_eq!(program,Path::new("/fixture/dolphin"));assert_eq!(args,["--",workspace.to_str().unwrap()]);true
        });assert!(fallback.contains("workspace_requested"));
        let out=summary(&s);assert!(out.contains(r#""count":1"#));assert!(!out.contains("ses_")&&!out.contains("workspace-fixture")&&!out.contains(&key));
        let dest=base.join("counts.json");assert!(save_summary(&dest,who,&out).is_some());assert!(save_summary(&dest,who,&out).is_none());assert_eq!(fs::metadata(&dest).unwrap().mode()&0o777,0o600);
        fs::write(&p,content.replace("waiting","done")).unwrap();let changed=load(&p,who,120).unwrap();assert!(selected(&changed,&key,120).is_none());
        let stale=open_at(&p,&key,"task",who,120,|_|panic!("stale must not resolve"),None,|_,_|panic!("stale must not spawn"));
        assert!(stale.contains("changed_or_stale_export"));
        assert!(parse_targets(&fixture(&workspace,"ses_abcdef012345","opencode",r#","prompt":"bad""#),who,120).is_none());
        assert!(parse_targets(&fixture(&workspace,"ses_abcdef/?q=bad","opencode",""),who,120).is_none());
        let link=base.join("link.json");symlink(&p,&link).unwrap();assert!(load(&link,who,120).is_none());
        fs::remove_dir_all(base).unwrap()
    }
}
