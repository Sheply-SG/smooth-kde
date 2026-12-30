// SPDX-License-Identifier: GPL-3.0-only
//! Explicit user-requested Window -> screen using the native KWin API.
//! KWin scripting reference: https://develop.kde.org/docs/plasma/kwin/api/
//! One-shot private script, no persistent service, no config writes or arbitrary code input.
use std::{fs::{self,DirBuilder,OpenOptions},io::{Read,Write},os::unix::fs::{DirBuilderExt,OpenOptionsExt},path::PathBuf,process::{Command,Stdio},time::{Duration,SystemTime,UNIX_EPOCH},thread};
use crate::{apps,json};
#[derive(Clone,Debug,PartialEq,Eq)]
struct Output {name:String,x:i64,y:i64,w:i64,h:i64}
#[derive(Clone,Debug)]
struct Window {pid:i64,x:i64,y:i64,w:i64,h:i64}
fn uuid(s:&str)->Option<String>{
    let s=s.strip_prefix('{').and_then(|v|v.strip_suffix('}')).unwrap_or(s);
    if s.len()!=36||!s.bytes().enumerate().all(|(i,b)|if [8,13,18,23].contains(&i){b==b'-'}else{b.is_ascii_hexdigit()}){return None}
    Some(format!("{{{}}}",s.to_ascii_lowercase()))
}
fn name(s:&str)->bool{!s.is_empty()&&s.len()<=64&&s.bytes().all(|b|b.is_ascii_alphanumeric()||b"._-".contains(&b))}
fn run(program:&str,args:&[&str],limit:usize)->Option<String>{
    let mut p=Command::new("/usr/bin/timeout").args(["-k","1s","3s",program]).args(args)
        .env("LC_ALL","C").stdin(Stdio::null()).stdout(Stdio::piped()).stderr(Stdio::null()).spawn().ok()?;
    let mut b=Vec::new();let ok=p.stdout.take()?.take((limit+1)as u64).read_to_end(&mut b).is_ok();
    if !ok||b.len()>limit{let _=p.kill();let _=p.wait();return None}
    if !p.wait().ok()?.success(){return None}String::from_utf8(b).ok()
}
fn bus(args:&[&str])->Option<String>{
    let tool=["/usr/bin/qdbus6","/usr/lib/qt6/bin/qdbus"].iter().find(|p|std::path::Path::new(p).is_file())?;
    run(tool,args,64*1024)
}
fn plain(s:&str)->String{
    let mut out=String::new();let mut iter=s.chars();
    while let Some(c)=iter.next(){if c=='\u{1b}'{if iter.next()==Some('['){for v in iter.by_ref(){if ('@'..='~').contains(&v){break}}}}else{out.push(c)}}out
}
fn pair(s:&str,sep:char)->Option<(i64,i64)>{let(a,b)=s.split_once(sep)?;Some((a.parse().ok()?,b.parse().ok()?))}
fn outputs(text:&str)->Vec<Output>{
    let mut found=Vec::new();let mut current=String::new();let(mut enabled,mut connected)=(false,false);
    for line in plain(text).lines().map(str::trim){
        if let Some(v)=line.strip_prefix("Output:"){
            current=v.split_whitespace().nth(1).filter(|s|name(s)).unwrap_or("").into();enabled=false;connected=false;
        }else if line=="enabled"{enabled=true}else if line=="connected"{connected=true}
        else if let Some(v)=line.strip_prefix("Geometry:"){
            if !enabled||!connected||current.is_empty(){continue}
            let mut fields=v.split_whitespace();let Some((x,y))=fields.next().and_then(|s|pair(s,','))else{continue};let Some((w,h))=fields.next().and_then(|s|pair(s,'x'))else{continue};
            if w<=0||h<=0||w>100000||h>100000||x.abs()>1_000_000||y.abs()>1_000_000{continue}
            found.push(Output{name:current.clone(),x,y,w,h});
        }
    }found
}
fn live_outputs()->Option<Vec<Output>>{Some(outputs(&run("/usr/bin/kscreen-doctor",&["-o"],128*1024)?))}
fn window(text:&str,id:&str)->Option<Window>{
    let get=|key:&str|text.lines().find_map(|l|{let(k,v)=l.split_once(':')?;(k.trim()==key).then_some(v.trim())});
    if uuid(get("uuid")?)?!=id{return None}
    let n=|k|get(k)?.parse::<i64>().ok();
    let w=Window{pid:n("pid")?,x:n("x")?,y:n("y")?,w:n("width")?,h:n("height")?};
    (w.pid>0&&w.w>0&&w.h>0&&w.w<100000&&w.h<100000&&w.x.abs()<1_000_000&&w.y.abs()<1_000_000).then_some(w)
}
fn info(id:&str)->Option<Window>{
    window(&bus(&["org.kde.KWin","/KWin","org.kde.KWin.getWindowInfo",id])?,id)
}
fn unique_at<'a>(w:&Window,outputs:&'a[Output])->Option<&'a str>{
    let(cx,cy)=(w.x*2+w.w,w.y*2+w.h);
    let mut it=outputs.iter().filter(|o|cx>=o.x*2&&cx<(o.x+o.w)*2&&cy>=o.y*2&&cy<(o.y+o.h)*2);
    let first=it.next()?;if it.next().is_some(){None}else{Some(&first.name)}
}
fn script(id:&str,pid:i64,target:&str)->String{
    // Inputs already strictly validated. Exact native identity, no title matching.
    format!(r#"const id={};
const w=workspace.windowList().find(c=>String(c.internalId).toLowerCase()===id && c.pid==={});
const out=workspace.screens.filter(o=>o.name==={});
if(w && out.length===1 && !w.specialWindow && !w.deleted && w.moveableAcrossScreens && w.output!==out[0]) workspace.sendClientToScreen(w,out[0]);
"#,json::string(id),pid,json::string(target))
}
struct Cleanup {dir:PathBuf,name:String,loaded:bool}
impl Drop for Cleanup {fn drop(&mut self){
    if self.loaded{let _=bus(&["org.kde.KWin","/Scripting","org.kde.kwin.Scripting.unloadScript",&self.name]);}
    let _=fs::remove_file(self.dir.join("move.js"));let _=fs::remove_dir(&self.dir);
}}
fn private_script(id:&str,pid:i64,target:&str)->Option<Cleanup>{
    let stamp=SystemTime::now().duration_since(UNIX_EPOCH).ok()?.as_nanos();
    let key=format!("smooth-output-{}-{stamp}",std::process::id());
    let dir=std::env::temp_dir().join(&key);
    DirBuilder::new().mode(0o700).create(&dir).ok()?;
    let c=Cleanup{dir,name:key,loaded:false};
    let mut f=OpenOptions::new().write(true).create_new(true).mode(0o600).open(c.dir.join("move.js")).ok()?;
    f.write_all(script(id,pid,target).as_bytes()).ok()?;Some(c)
}
fn move_inner(id:&str,pid:i64,target:&str)->Result<&'static str,&'static str>{
    let before=live_outputs().ok_or("screens_unavailable")?;
    if before.iter().filter(|o|o.name==target).count()!=1{return Err("output_unavailable")}
    let w=info(id).ok_or("window_unavailable")?;
    if w.pid!=pid{return Err("window_changed")}
    if unique_at(&w,&before)==Some(target){return Ok("already_on_output")}
    // Reject overlapping/mirrored/fuzzy placement before invoking a native move.
    if unique_at(&w,&before).is_none(){return Err("source_uncertain")}
    let mut c=private_script(id,pid,target).ok_or("script_unavailable")?;
    let p=c.dir.join("move.js");let p=p.to_str().ok_or("script_unavailable")?;
    c.loaded=true; // unique name, also attempt cleanup after an ambiguous timeout
    let loaded=bus(&["org.kde.KWin","/Scripting","org.kde.kwin.Scripting.loadScript",p,&c.name]).ok_or("kwin_unavailable")?;
    let n=loaded.trim().parse::<i64>().ok().filter(|n|*n>=0).ok_or("script_rejected")?;
    let path=format!("/Scripting/Script{n}");
    bus(&["org.kde.KWin",&path,"org.kde.kwin.Script.run"]).ok_or("script_rejected")?;
    for _ in 0..5{
        thread::sleep(Duration::from_millis(100));
        let post=info(id).ok_or("window_unavailable")?;
        if post.pid!=pid{return Err("window_changed")}
        let screens=live_outputs().ok_or("screens_unavailable")?;
        if unique_at(&post,&screens)==Some(target){return Ok("moved")}
    }
    Err("move_unconfirmed")
}
pub fn move_window(uuid_hex:&str,pid:&str,output_hex:&str)->String{
    let result=(||{
        let id=apps::unhex(uuid_hex).and_then(|s|uuid(&s)).ok_or("invalid_uuid")?;
        let target=apps::unhex(output_hex).filter(|s|name(s)).ok_or("invalid_output")?;
        let pid=pid.parse::<i64>().ok().filter(|x|*x>0&&*x<=i32::MAX as i64).ok_or("invalid_pid")?;
        move_inner(&id,pid,&target)
    })();
    match result {Ok(status)=>format!(r#"{{"ok":true,"status":{}}}"#,json::string(status)),Err(reason)=>format!(r#"{{"ok":false,"reason":{}}}"#,json::string(reason))}
}
#[cfg(test)]mod tests{
    use super::*;
    #[test]fn safe_input(){assert_eq!(uuid("AABBCCDD-1234-5678-90ab-123456789012").as_deref(),Some("{aabbccdd-1234-5678-90ab-123456789012}"));assert!(uuid("bad\n").is_none());assert!(!name("eDP-1;script"));assert!(name("DP-1"));assert!(move_window("bad","1","00").contains("invalid_uuid"));}
    #[test]fn geometry(){let s="\x1b[32mOutput: \x1b[0m1 Virtual-1 uid\n enabled\n connected\n Geometry: 800,0 800x600\nOutput: 2 Virtual-0 uid\n enabled\n connected\n Geometry: -800,0 1600x600\nOutput: 3 offline uid\n disabled\n disconnected\n Geometry: 1600,0 800x600";let o=outputs(s);assert_eq!(o.len(),2);let w=Window{pid:1,x:800,y:52,w:800,h:496};assert_eq!(unique_at(&w,&o),Some("Virtual-1"));assert_eq!(unique_at(&w,&[o[0].clone(),Output{name:"mirror".into(),..o[0].clone()}]),None);}
}
