// SPDX-License-Identifier: GPL-3.0-only
//! Explicit user interaction only. No clipboard polling, persistence, network, or raw diagnostics.
use crate::{feeds::{parse,V},json,qr,secrets,apps};
use std::{process::{Command,Stdio},io::Read,fs,path::{Path,PathBuf},env,time::UNIX_EPOCH};

fn run(program:&str,args:&[&str],limit:usize,seconds:&str)->Option<String>{
    // GNU timeout bounds the entire helper; no shell, output is never logged.
    let mut child=Command::new("/usr/bin/timeout").arg("-k").arg("1s").arg(seconds).arg(program).args(args)
        .stdin(Stdio::null()).stdout(Stdio::piped()).stderr(Stdio::null()).spawn().ok()?;
    let mut data=Vec::new();let ok=child.stdout.take()?.take((limit+1) as u64).read_to_end(&mut data).is_ok();
    if !ok||data.len()>limit{let _=child.kill();let _=child.wait();return None;}
    if !child.wait().ok()?.success(){return None;}
    String::from_utf8(data).ok()
}
fn bus(service:&str,path:&str,interface:&str,method:&str)->Option<V>{
    let out=run("/usr/bin/busctl",&["--user","--json=short","--timeout=2s","call",service,path,interface,method],256*1024,"3s")?;
    parse(&out)
}
fn history_values(v:&V)->Option<Vec<String>>{
    if v.get("type")?.str()? != "as" {return None;}
    let data=v.get("data")?.arr()?;
    let rows=if data.len()==1{data.first()?.arr().unwrap_or(data)}else{data};
    Some(rows.iter().take(100).map(|v|v.str().unwrap_or("").to_owned()).collect())
}
fn history()->Option<Vec<String>>{
    history_values(&bus("org.kde.klipper","/klipper","org.kde.klipper.klipper","getClipboardHistoryMenu")?)
}
fn permitted(s:&str)->bool{
    let t=s.trim();if t.is_empty()||t.len()>4096||secrets::looks_secret(t)||t.chars().any(|c|c=='\u{0}'){return false}
    let lower=t.to_ascii_lowercase();
    // Also leave out auth-bearing URLs and short standalone verification codes.
    if ["password=","passwd=","token=","access_token=","api_key=","signature=","secret=","authorization:","private key","otp=","pin="].iter().any(|p|lower.contains(p)){return false}
    if (4..=12).contains(&t.len())&&t.bytes().all(|b|b.is_ascii_digit()){return false}
    // Unknown bare password/key-like strings are not previewed.
    if t.len()>=12&&!t.chars().any(char::is_whitespace)&&!t.contains("://")&&t.bytes().all(|b|b.is_ascii_alphanumeric()||b"!@#$%^&*_+-=".contains(&b))&&t.bytes().any(|b|b.is_ascii_digit())&&t.bytes().any(|b|b.is_ascii_alphabetic()){return false}
    true
}
pub(crate) fn fingerprint(s:&str)->String{
    // Change detection only; not a cryptographic capability or persistent identifier.
    let mut v=0xcbf29ce484222325u64;for b in s.bytes(){v^=u64::from(b);v=v.wrapping_mul(0x100000001b3);}
    format!("{v:016x}")
}
#[derive(Debug,PartialEq,Eq)]
enum ClipKind { Text, Link, Color(String), NativeFiles, NativeImage(Option<(u32,u32)>) }
fn clip_kind(s:&str)->ClipKind{
    let t=s.trim();
    // KDE Plasma 6.3 HistoryModel::data(DisplayRole) formats image items as a marker + dimensions.
    // This is metadata only; never fetch the image, its private path or MIME payload.
    if let Some(size)=t.strip_prefix('▨'){
        let d=size.trim().split_once(['x','×']).and_then(|(w,h)|Some((w.trim().parse::<u32>().ok()?,h.trim().parse::<u32>().ok()?)))
           .filter(|(w,h)|*w>0&&*h>0&&*w<=65535&&*h<=65535);
        return ClipKind::NativeImage(d)
    }
    let file_uri=|word:&str|["file:","smb:","sftp:","ftp:","fish:","trash:","mtp:"].iter().any(|prefix|word.to_ascii_lowercase().starts_with(prefix));
    if t.split_whitespace().any(file_uri){return ClipKind::NativeFiles}
    if let Some(hex)=t.strip_prefix('#').filter(|v|matches!(v.len(),3|6) && v.bytes().all(|c|c.is_ascii_hexdigit())){
        let hex=if hex.len()==3 {hex.chars().flat_map(|c|[c,c]).collect::<String>()}else{hex.to_owned()};
        return ClipKind::Color(format!("#{hex}"))
    }
    if (t.starts_with("https://")||t.starts_with("http://"))&&!t.chars().any(char::is_whitespace){
       return ClipKind::Link
    }
    ClipKind::Text
}
fn has_url_credentials(s:&str)->bool{
    s.split_whitespace().any(|word|{
        word.split_once("://").is_some_and(|(_,tail)| {
            let authority=tail.split(['/', '?', '#']).next().unwrap_or("");
            authority.contains('@')||authority.to_ascii_lowercase().contains("%40")
        })
    })
}
fn safe_clip(s:&str)->bool{permitted(s)&&!has_url_credentials(s)}
fn native_only(k:&ClipKind)->bool{matches!(k,ClipKind::NativeFiles|ClipKind::NativeImage(_))}
fn previews(rows:&[String])->String{
    let mut found=Vec::new();
    for(i,s)in rows.iter().enumerate(){if !safe_clip(s){continue;}
        let kind=clip_kind(s);
        let item=match kind {
            ClipKind::NativeImage(size)=>{
                let dims=size.map(|(w,h)|format!("{w} × {h}")).unwrap_or_default();
                format!(r#"{{"index":{i},"kind":"image","native":true,"preview":{}}}"#,json::string(&dims))
            },
            ClipKind::NativeFiles=>format!(r#"{{"index":{i},"kind":"files","native":true,"preview":""}}"#),
            _=>{
                let (kind,color)=match kind{ClipKind::Color(c)=>("color",json::string(&c)),ClipKind::Link=>("link","null".into()),_=>("text","null".into())};
                let preview=s.split_whitespace().collect::<Vec<_>>().join(" ").chars().take(180).collect::<String>();
                format!(r#"{{"index":{i},"fingerprint":{},"preview":{},"kind":"{kind}","swatch":{color},"native":false,"can_pin":{}}}"#,json::string(&fingerprint(s)),json::string(&preview),pin_permitted(s))
            }
        };
        found.push(item);
        if found.len()>=25{break;}
    }
    format!(r#"{{"available":true,"items":[{}]}}"#,found.join(","))
}
pub fn clipboard()->String{history().map(|r|previews(&r)).unwrap_or_else(||r#"{"available":false,"items":[]}"#.into())}
fn selected(rows:&[String],index:&str,fp:&str)->Option<String>{
    let row=rows.get(index.parse::<usize>().ok()?.min(1000))?;
    (safe_clip(row)&&!native_only(&clip_kind(row))&&fingerprint(row)==fp).then(||row.to_owned())
}
pub fn clipboard_text(index:&str,fp:&str)->String{
    let value=history().and_then(|r|selected(&r,index,fp));
    value.map(|s|format!(r#"{{"available":true,"text":{}}}"#,json::string(&s))).unwrap_or_else(||r#"{"available":false}"#.into())
}
pub(crate) fn pin_permitted(s:&str)->bool{
    if !safe_clip(s)||native_only(&clip_kind(s))||s.len()>4096{return false}
    let t=s.trim();let lower=t.to_lowercase();
    // Pinning persists beyond the history lifetime, so stricter than ephemeral preview.
    if ["password","passwd","passphrase","token","secret","credential","authorization","bearer","api key","api_key","private key","otp","pin code","verification code","парол","секрет","токен","код подтверждения","ключ доступа","одноразов"].iter().any(|key|lower.contains(key)){return false}
    if t.split(|c:char|!c.is_ascii_digit()).any(|x|(4..=12).contains(&x.len())){return false}
    match clip_kind(s) {
        ClipKind::Color(_)=>true,
        // Plain links only: disallow query, fragment, credentials and percent-encoding.
        ClipKind::Link=>!t.contains(['?','#','@','%']) && t.len()<=512 &&
            !t.split('/').any(|part|part.len()>=24 && part.bytes().all(|b|b.is_ascii_alphanumeric()||b"-_".contains(&b))),
        ClipKind::Text=>!t.contains([ '=', '@', '<', '>', '{', '}', '\\', '|' ])&&!t.contains("://") &&
            t.split_whitespace().filter(|w|w.chars().any(char::is_alphabetic)).take(2).count()>=2 &&
            !t.split_whitespace().any(|word|word.len()>=20&&!word.chars().any(|c|!c.is_ascii_alphanumeric()&&c!='_'&&c!='-')&&word.bytes().any(|b|b.is_ascii_digit())),
        _=>false
    }
}
// New full preview and selection QR are deliberately more conservative than
// the ephemeral history label. No persistence, clipboard mutation or image read.
fn preview_permitted(s:&str)->bool{
    let t=s.trim();let lower=t.to_lowercase();
    let plain_word=matches!(clip_kind(s),ClipKind::Text)&&t.chars().count()<=24&&t.chars().all(char::is_alphabetic)&&
        !["pass","secret","token","credential","otp","pin","key","парол","секрет","токен","ключ","код"].iter().any(|k|lower.contains(k));
    s.len()<=4096&&safe_clip(s)&&!native_only(&clip_kind(s))&&
        !s.chars().any(|c|c.is_control()&&!matches!(c,'\n'|'\r'|'\t'))&&(pin_permitted(s)||plain_word)
}
fn qr_permitted(s:&str)->bool{
    preview_permitted(s)&&pin_permitted(s)&&s.len()<=600&&matches!(clip_kind(s),ClipKind::Text|ClipKind::Link)
}
fn selected_preview(rows:&[String],index:&str,fp:&str)->String{
    let Some(s)=selected(rows,index,fp).filter(|s|preview_permitted(s))else{return r#"{"available":false}"#.into()};
    let (kind,swatch)=match clip_kind(&s){ClipKind::Color(c)=>("color",json::string(&c)),ClipKind::Link=>("link","null".into()),_=>("text","null".into())};
    format!(r#"{{"available":true,"text":{},"kind":"{kind}","swatch":{},"can_qr":{}}}"#,json::string(&s),swatch,qr_permitted(&s))
}
fn selected_qr(rows:&[String],index:&str,fp:&str)->String{
    selected(rows,index,fp).filter(|s|qr_permitted(s)).map(|s|qr_text(&s)).unwrap_or_else(||"null".into())
}
pub fn clipboard_preview(index:&str,fp:&str)->String{
    history().map(|rows|selected_preview(&rows,index,fp)).unwrap_or_else(||r#"{"available":false}"#.into())
}
pub fn clipboard_qr(index:&str,fp:&str)->String{
    history().map(|rows|selected_qr(&rows,index,fp)).unwrap_or_else(||"null".into())
}
pub fn clipboard_pins()->String{crate::clip_pins::list()}
pub fn clipboard_pin(index:&str,fp:&str,consent:&str)->String{
    if consent!="acknowledged-local" {return r#"{"ok":false,"reason":"consent"}"#.into()}
    let Some(s)=history().and_then(|rows|selected(&rows,index,fp)).filter(|s|pin_permitted(s))else{return r#"{"ok":false,"reason":"protected_or_changed"}"#.into()};
    crate::clip_pins::pin(&s)
}
pub fn clipboard_unpin(id:&str)->String{crate::clip_pins::unpin(id)}
pub fn clipboard_pinned_text(id:&str)->String{crate::clip_pins::text(id)}
pub fn clipboard_wallet_status()->String{crate::wallet_pins::status()}
pub fn clipboard_wallet_pins(consent:&str)->String{if consent=="acknowledged-wallet"{crate::wallet_pins::list()}else{r#"{"ok":false,"reason":"consent"}"#.into()}}
pub fn clipboard_wallet_pin(index:&str,fp:&str,consent:&str)->String{
    if consent!="acknowledged-wallet"{return r#"{"ok":false,"reason":"consent"}"#.into()}
    if !crate::wallet_pins::ready(){return r#"{"ok":false,"reason":"wallet_locked_or_unavailable"}"#.into()}
    let Some(s)=history().and_then(|rows|selected(&rows,index,fp)).filter(|s|pin_permitted(s))else{return r#"{"ok":false,"reason":"protected_or_changed"}"#.into()};
    crate::wallet_pins::pin(&s)
}
pub fn clipboard_wallet_unpin(id:&str,consent:&str)->String{if consent=="acknowledged-wallet"{crate::wallet_pins::unpin(id)}else{r#"{"ok":false,"reason":"consent"}"#.into()}}
pub fn clipboard_wallet_text(id:&str,consent:&str)->String{if consent=="acknowledged-wallet"{crate::wallet_pins::text(id)}else{r#"{"available":false,"reason":"consent"}"#.into()}}

pub fn qr_code(token:&str)->String{
    let Some(s)=apps::unhex(token)else{return "null".into()};
    qr_text(&s)
}
fn qr_text(s:&str)->String{
    if s.trim().is_empty(){return "null".into();}
    let Some(q)=qr::code(s)else{return "null".into()};
    let rows=(0..q.size).map(|y|json::string(&(0..q.size).map(|x|if q.dark(x,y){'1'}else{'0'}).collect::<String>())).collect::<Vec<_>>();
    format!(r#"{{"size":{},"rows":[{}]}}"#,q.size,rows.join(","))
}
fn valid_image(path:&Path)->bool{
    path.is_absolute()&&matches!(path.extension().and_then(|s|s.to_str()).map(str::to_ascii_lowercase).as_deref(),Some("png"|"jpg"|"jpeg"|"bmp"|"tif"|"tiff"|"webp"))&&
    fs::symlink_metadata(path).map(|m|m.is_file()&&m.len()>0&&m.len()<=20*1024*1024).unwrap_or(false)
}
pub fn ocr(token:&str)->String{
    let Some(s)=apps::unhex(token)else{return r#"{"available":false}"#.into()};
    if !valid_image(Path::new(&s)){return r#"{"available":false,"reason":"invalid_image"}"#.into();}
    let out=run("tesseract",&[&s,"stdout","-l","rus+eng"],128*1024,"10s").or_else(||run("tesseract",&[&s,"stdout","-l","eng"],128*1024,"10s"));
    out.map(|s|format!(r#"{{"available":true,"text":{}}}"#,json::string(&s))).unwrap_or_else(||r#"{"available":false,"reason":"ocr_unavailable"}"#.into())
}
fn local_url(s:&str)->String{
    let mut out="file://".to_owned();for b in s.bytes(){if b.is_ascii_alphanumeric()||b"/-._~".contains(&b){out.push(b as char)}else{out.push_str(&format!("%{b:02X}"))}}out
}
fn is_executable(md:&fs::Metadata)->bool{use std::os::unix::fs::PermissionsExt;md.permissions().mode()&0o111!=0}
fn download_dir()->Option<PathBuf>{
    run("xdg-user-dir",&["DOWNLOAD"],4096,"2s").map(|s|PathBuf::from(s.trim())).filter(|p|p.is_absolute())
        .or_else(||env::var_os("HOME").map(|h|PathBuf::from(h).join("Downloads")))
}
pub fn downloads()->String{
    let Some(dir)=download_dir()else{return r#"{"available":false,"items":[]}"#.into()};
    let Ok(items)=fs::read_dir(dir)else{return r#"{"available":false,"items":[]}"#.into()};
    let mut rows=Vec::new();
    for row in items.flatten().take(2500){let p=row.path();let Ok(md)=fs::symlink_metadata(&p)else{continue};if !md.is_file(){continue;}
       let Some(name)=p.file_name().and_then(|n|n.to_str())else{continue};
       if [".part",".crdownload",".tmp",".download",".partial",".opdownload",".!ut",".!qb"].iter().any(|x|name.to_ascii_lowercase().ends_with(x))||name.starts_with('.') {continue}
       let time=md.modified().ok().and_then(|t|t.duration_since(UNIX_EPOCH).ok()).map(|d|d.as_secs()).unwrap_or(0);
       if let Some(path)=p.to_str(){rows.push((time,name.to_owned(),local_url(path),md.len(),!crate::downloads::starts_something(name)&&!is_executable(&md)));}
    }
    rows.sort_by(|a,b|b.0.cmp(&a.0));
    let out=rows.into_iter().take(10).map(|(t,n,p,b,safe)|format!(r#"{{"name":{},"url":{},"modified":{t},"bytes":{b},"safe":{safe}}}"#,json::string(&n),json::string(&p))).collect::<Vec<_>>();
    format!(r#"{{"available":true,"items":[{}]}}"#,out.join(","))
}
fn screenshot_rows(dir:&Path)->Option<Vec<(u64,String,String,u64)>>{
 let items=fs::read_dir(dir).ok()?;let mut rows=Vec::new();
 for row in items.flatten().take(1500){
  let p=row.path();if !valid_image(&p){continue}let Ok(md)=fs::symlink_metadata(&p)else{continue};if is_executable(&md){continue}
  let Some(name)=p.file_name().and_then(|n|n.to_str()).filter(|n|!n.starts_with('.'))else{continue};
  let Some(path)=p.to_str()else{continue};let t=md.modified().ok().and_then(|t|t.duration_since(UNIX_EPOCH).ok()).map(|d|d.as_secs()).unwrap_or(0);
  rows.push((t,name.to_owned(),local_url(path),md.len()));
 }
 rows.sort_by(|a,b|b.0.cmp(&a.0));rows.truncate(12);Some(rows)
}
pub fn screenshots(token:&str)->String{
 let unavailable=r#"{"available":false,"items":[]}"#;
 let folder=apps::unhex(token).filter(|s|s.len()<=4096&&!s.chars().any(|c|c.is_control())).map(PathBuf::from).filter(|p|p.is_absolute()&&p!=Path::new("/"));
 let Some(dir)=folder else{return unavailable.into()};
 // A user-selected directory only; never resolve a default or walk subdirectories.
 if fs::symlink_metadata(&dir).map(|m|!m.is_dir()||m.file_type().is_symlink()).unwrap_or(true){return unavailable.into()};
 let Some(rows)=screenshot_rows(&dir)else{return unavailable.into()};
 let out=rows.into_iter().map(|(t,n,p,b)|format!(r#"{{"name":{},"url":{},"modified":{t},"bytes":{b},"safe":true}}"#,json::string(&n),json::string(&p))).collect::<Vec<_>>();
 format!(r#"{{"available":true,"items":[{}]}}"#,out.join(","))
}
pub fn idle()->String{
    let n=bus("org.freedesktop.ScreenSaver","/ScreenSaver","org.freedesktop.ScreenSaver","GetSessionIdleTime").and_then(|v|v.get("data")?.arr()?.first()?.num());
    format!(r#"{{"idle_seconds":{}}}"#,json::number(n))
}
#[cfg(test)]mod tests{use super::*;
 #[test]fn clipboard_preview_privacy(){let fake=vec!["hello world".into(),"123456".into(),"password=Summer2026!".into(),"https://example.com?access_token=hidden".into(),"second line\nmore".into()];let p=previews(&fake);assert!(p.contains("hello world"));assert!(p.contains("second line more"));assert!(!p.contains("123456"));assert!(!p.contains("Summer2026"));assert!(!p.contains("access_token"));assert_eq!(selected(&fake,"0",&fingerprint(&fake[0])).as_deref(),Some("hello world"));assert!(selected(&fake,"1",&fingerprint(&fake[1])).is_none());assert!(selected(&fake,"0","deadbeef").is_none());}
 #[test]fn clipboard_native_metadata_and_types(){
    let fake=vec!["plain words".into(),"https://example.invalid/path".into(),"#e4f".into(),"file:///tmp/private-name.txt file:///tmp/other.png".into(),"▨ 1200x720".into(),"https://demo:fake-pass@example.invalid".into(),"https://example.invalid/?access_token=hidden".into(),"123456".into()];
    let data=previews(&fake);let value=parse(&data).unwrap();let items=value.get("items").unwrap().arr().unwrap();assert_eq!(items.len(),5);
    assert_eq!(items.iter().map(|x|x.get("kind").unwrap().str().unwrap()).collect::<Vec<_>>(),["text","link","color","files","image"]);
    assert_eq!(items[2].get("swatch").unwrap().str().unwrap(),"#ee44ff");
    assert_eq!(items[4].get("preview").unwrap().str().unwrap(),"1200 × 720");
    assert!(!data.contains("private-name")&&!data.contains("fake-pass")&&!data.contains("access_token")&&!data.contains("123456"));
    assert!(items[3].get("fingerprint").is_none());assert!(items[4].get("fingerprint").is_none());
    for idx in 3..fake.len(){assert!(selected(&fake,&idx.to_string(),&fingerprint(&fake[idx])).is_none());}
    assert_eq!(selected(&fake,"2",&fingerprint(&fake[2])).as_deref(),Some("#e4f"));
 }
 #[test]fn clipboard_explicit_preview_and_qr_synthetic(){
    let rows:Vec<String>=["plain words","hello","https://example.invalid/page","#e4f","file:///tmp/private-name.png","▨ 1200x720","123456","Your verification code is 123456","https://example.invalid/?access_token=hidden","secret phrase example","https://user:password@example.invalid","https://example.invalid/?code=abcdef","line one\nline two"].into_iter().map(str::to_string).collect();
    for i in [0,1,2,3,12]{let v=parse(&selected_preview(&rows,&i.to_string(),&fingerprint(&rows[i]))).unwrap();assert_eq!(v.get("available").unwrap().boolean(),Some(true));assert_eq!(v.get("text").unwrap().str(),Some(rows[i].as_str()));}
    for i in [4,5,6,7,8,9,10,11]{let v=selected_preview(&rows,&i.to_string(),&fingerprint(&rows[i]));assert_eq!(v,r#"{"available":false}"#);assert_eq!(selected_qr(&rows,&i.to_string(),&fingerprint(&rows[i])),"null");}
    assert_eq!(selected_preview(&rows,"0",&fingerprint(&rows[1])),r#"{"available":false}"#);
    assert_eq!(selected_qr(&rows,"0",&fingerprint(&rows[1])),"null");
    assert_ne!(selected_qr(&rows,"2",&fingerprint(&rows[2])),"null");
    assert_eq!(selected_qr(&rows,"3",&fingerprint(&rows[3])),"null");
 }
 #[test]fn dbus_json_forms(){let v=parse(r#"{"type":"as","data":[["one","two"]]}"#).unwrap();assert_eq!(history_values(&v).unwrap(),["one","two"]);let v=parse(r#"{"type":"as","data":["one","two"]}"#).unwrap();assert_eq!(history_values(&v).unwrap(),["one","two"]);}
 #[test]fn qr_matrix(){let v=parse(&qr_code("68656c6c6f")).unwrap();let n=v.get("size").unwrap().num().unwrap()as usize;assert!(n>=21);assert_eq!(v.get("rows").unwrap().arr().unwrap().len(),n);assert_eq!(qr_code("bad"),"null");}
 #[test]fn screenshot_list_metadata_only(){let d=std::env::temp_dir().join(format!("smooth-screens-{}",std::process::id()));fs::create_dir_all(&d).unwrap();fs::write(d.join("shot.png"),b"metadata-only").unwrap();fs::write(d.join("unrelated.txt"),b"not image").unwrap();fs::write(d.join(".hidden.png"),b"x").unwrap();let rows=screenshot_rows(&d).unwrap();assert_eq!(rows.len(),1);assert_eq!(rows[0].1,"shot.png");fs::remove_dir_all(d).unwrap();}
 #[test]fn screenshot_explicit_scope(){
  let d=std::env::temp_dir().join(format!("smooth-shot-scope-{}",std::process::id()));fs::create_dir_all(&d).unwrap();
  let selected=d.join("selected");fs::create_dir_all(&selected).unwrap();
  fs::write(selected.join("shot.png"),b"synthetic").unwrap();fs::create_dir_all(selected.join("other")).unwrap();
  fs::write(selected.join("other/hidden.png"),b"synthetic").unwrap();
  let link=d.join("link");std::os::unix::fs::symlink(&selected,&link).unwrap();
  let hex=|p:&Path|p.to_str().unwrap().bytes().map(|b|format!("{b:02x}")).collect::<String>();
  assert!(screenshots("default").contains("\"available\":false"));
  assert!(screenshots("2f").contains("\"available\":false"));
  assert!(screenshots(&hex(&link)).contains("\"available\":false"));
  let out=screenshots(&hex(&selected));assert!(out.contains("shot.png"));assert!(!out.contains("hidden.png"));
  fs::remove_dir_all(d).unwrap();
 }
 #[test]fn local_paths(){assert_eq!(local_url("/tmp/a b.png"),"file:///tmp/a%20b.png");assert!(!valid_image(Path::new("/etc/passwd")));assert!(!valid_image(Path::new("x.png")));}
}
