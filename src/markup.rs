// SPDX-License-Identifier: GPL-3.0-only
//! Explicit image annotation export. Embedded image; no external SVG references.
//! New file only, mode 0600, no original changes.
use std::{fs::OpenOptions, io::{Read,Write}, path::Path, os::unix::fs::OpenOptionsExt};
const LIMIT:usize=20*1024*1024;
const COLORS:[&str;4]=["#ed343c","#ffe44a","#42a4ff","#ffffff"];
fn mime(b:&[u8])->Option<&'static str>{
    if b.starts_with(b"\x89PNG\r\n\x1a\n"){Some("image/png")}
    else if b.starts_with(b"\xff\xd8\xff"){Some("image/jpeg")}
    else if b.starts_with(b"RIFF")&&b.get(8..12)==Some(b"WEBP"){Some("image/webp")}
    else{None}
}
fn base64(b:&[u8])->String{
    const C:&[u8]=b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    let mut s=String::with_capacity((b.len()+2)/3*4);
    for a in b.chunks(3){
        let n=(u32::from(a[0])<<16)|(u32::from(*a.get(1).unwrap_or(&0))<<8)|u32::from(*a.get(2).unwrap_or(&0));
        s.push(C[(n>>18)as usize] as char);s.push(C[((n>>12)&63)as usize]as char);
        s.push(if a.len()>1{C[((n>>6)&63)as usize]as char}else{'='});
        s.push(if a.len()>2{C[(n&63)as usize]as char}else{'='});
    }s
}
fn decode(s:&str,limit:usize)->Option<String>{
    if s.len()>limit*2||s.len()%2!=0||!s.bytes().all(|b|b.is_ascii_hexdigit()){return None}
    String::from_utf8((0..s.len()).step_by(2).map(|i|u8::from_str_radix(&s[i..i+2],16)).collect::<Result<Vec<_>,_>>().ok()?).ok()
}
fn paths(marks:&str,w:u32,h:u32)->Option<String>{
    if marks.is_empty()||marks.len()>20000||w==0||h==0||w>16384||h>16384||u64::from(w)*u64::from(h)>80_000_000{return None}
    let mut out=String::new();
    for(i,s)in marks.split('|').enumerate(){
        if i>=24{return None}
        let (c,pts)=s.split_once(':')?;let color=COLORS.get(c.parse::<usize>().ok()?)?;
        let mut path=String::new();let mut count=0;
        for(j,p)in pts.split(';').enumerate(){
            if j>=60{return None}let(x,y)=p.split_once(',')?;
            let(x,y)=(x.parse::<u32>().ok()?,y.parse::<u32>().ok()?);if x>10000||y>10000{return None}
            path.push_str(&format!("{} {:.3} {:.3} ",if j==0{"M"}else{"L"},x as f64*w as f64/10000.,y as f64*h as f64/10000.));
            count+=1;
        }
        if count<2{return None}
        out.push_str(&format!("<path d=\"{path}\" fill=\"none\" stroke=\"{color}\" stroke-width=\"{}\" stroke-linecap=\"round\" stroke-linejoin=\"round\"/>",((w.min(h) as f64)*0.008).max(1.0)));
    }Some(out)
}
fn export(src:&Path,dst:&Path,w:u32,h:u32,marks:&str)->Option<()>{
    if !src.is_absolute()||!dst.is_absolute()||dst.extension()?.to_str()?.to_ascii_lowercase()!="svg"{return None}
    let shapes=paths(marks,w,h)?;
    let f=OpenOptions::new().read(true).custom_flags(0x20000|0x800).open(src).ok()?; // O_NOFOLLOW | O_NONBLOCK (Linux)
    let md=f.metadata().ok()?;if !md.is_file()||md.len()==0||md.len()>LIMIT as u64{return None}
    let mut b=Vec::new();f.take((LIMIT+1)as u64).read_to_end(&mut b).ok()?;if b.len()>LIMIT{return None}
    let kind=mime(&b)?;
    let mut file=OpenOptions::new().write(true).create_new(true).mode(0o600).open(dst).ok()?;
    // A write failure leaves only the newly created partial file; never removes/replaces another path.
    write!(file,"<svg xmlns=\"http://www.w3.org/2000/svg\" xmlns:xlink=\"http://www.w3.org/1999/xlink\" width=\"{w}\" height=\"{h}\" viewBox=\"0 0 {w} {h}\"><image width=\"{w}\" height=\"{h}\" xlink:href=\"data:{kind};base64,{}\"/>{shapes}</svg>",base64(&b)).ok()?;
    file.sync_all().ok()?;Some(())
}
pub fn save(src:&str,dst:&str,w:&str,h:&str,marks:&str)->String{
    let result=(||{let s=decode(src,4096)?;let d=decode(dst,4096)?;let m=decode(marks,20000)?;export(Path::new(&s),Path::new(&d),w.parse().ok()?,h.parse().ok()?,&m)})();
    if result.is_some(){r#"{"ok":true}"#.into()}else{r#"{"ok":false}"#.into()}
}
#[cfg(test)]mod tests{
    use super::*;
    #[test]fn no_injection(){assert!(paths("0:0,0;10000,10000",100,100).unwrap().contains("M 0.000 0.000 L 100.000 100.000"));assert!(paths("0:0,0;1,2<",100,100).is_none());assert!(paths("9:0,0;1,2",100,100).is_none());assert_eq!(base64(b"abc"),"YWJj");assert_eq!(base64(b"a"),"YQ==");}
    #[test]fn exclusive_copy(){let d=std::env::temp_dir().join(format!("smooth-markup-test-{}",std::process::id()));std::fs::create_dir(&d).unwrap();let src=d.join("a.png");let out=d.join("b.svg");let b=b"\x89PNG\r\n\x1a\nfixture";std::fs::write(&src,b).unwrap();assert!(export(&src,&out,100,100,"0:0,0;1,2").is_some());let saved=std::fs::read(&out).unwrap();assert!(export(&src,&out,100,100,"1:0,0;1,2").is_none());assert_eq!(std::fs::read(&src).unwrap(),b);assert_eq!(std::fs::read(&out).unwrap(),saved);let bad=d.join("bad.svg");std::fs::write(&src,b"<svg/>").unwrap();assert!(export(&src,&bad,100,100,"0:0,0;1,2").is_none());assert!(!bad.exists());std::fs::remove_dir_all(d).unwrap();}
}
