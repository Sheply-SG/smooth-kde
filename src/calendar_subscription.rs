// SPDX-License-Identifier: GPL-3.0-only
//! Explicit read-only HTTPS iCalendar subscriptions. No account discovery or CalDAV writes.
//! Upstream Smooth 0.7.1 calendars job fetches ICS URLs; Linux keeps no persistent copy here.
use crate::{calendar_io, date::Date, feeds::{parse,V}, ics, json};
use std::{fs::OpenOptions,io::{Read,Write},os::unix::fs::{OpenOptionsExt,MetadataExt},path::Path,process::{Command,Stdio}};
const CONFIG_MAX:usize=65536;
const ICS_MAX:usize=4*1024*1024;
const MAX_SUBS:usize=3;
const MAX_RESULTS:usize=500;
fn st<'a>(v:&'a V,k:&str)->Option<&'a str>{v.get(k)?.str()}
fn path<'a>(v:&'a V,k:&str)->Option<&'a Path>{st(v,k).filter(|s|s.len()<=4096).map(Path::new).filter(|p|p.is_absolute())}
fn read(path:&Path,cap:usize,secret:bool)->Option<Vec<u8>>{
 if !path.is_absolute()||!std::fs::symlink_metadata(path).ok()?.is_file(){return None}
 let f=OpenOptions::new().read(true).custom_flags(0x20000|0x800).open(path).ok()?;
 let m=f.metadata().ok()?;if !m.is_file()||m.len()>cap as u64||secret&&m.mode()&0o077!=0{return None}
 let mut b=Vec::new();f.take((cap+1)as u64).read_to_end(&mut b).ok()?;(b.len()<=cap).then_some(b)
}
fn strip_newline(mut b:Vec<u8>)->Vec<u8>{if b.ends_with(b"\r\n"){b.truncate(b.len()-2)}else if b.ends_with(b"\n"){b.pop();}b}
fn label(s:&str)->bool{!s.is_empty()&&s.chars().count()<=64&&s.chars().all(|c|c.is_alphanumeric()||matches!(c,' '|'-'|'_'|'.'|'(' | ')'))}
fn iso(s:&str)->Option<Date>{let d=Date::parse(s)?;(s==d.key()&&(1900..=2200).contains(&d.y)).then_some(d)}
fn bounds(from:&str,to:&str)->Option<(Date,Date)>{let a=iso(from)?;let b=iso(to)?;(b>a&&b.days()-a.days()<=93).then_some((a,b))}
fn url_valid(s:&str,private:bool)->bool{
 if s.len()>4096||!s.is_ascii()||s.bytes().any(|b|b<=32||b>=127||matches!(b,b'"'|b'\\'|b'#'|b'<'|b'>')){return false}
 let Some(rest)=s.strip_prefix("https://")else{return false};
 let (authority,tail)=rest.split_once('/').unwrap_or((rest,""));
 if authority.is_empty()||authority.contains('@')||authority.contains('?')||authority.contains('%')||authority.contains('[')||authority.contains(']'){return false}
 let (host,port)=match authority.split_once(':'){Some((h,p))=>(h,Some(p)),None=>(authority,None)};
 if port.is_some_and(|p|p.is_empty()||p.len()>5||!p.bytes().all(|x|x.is_ascii_digit())||p.parse::<u16>().ok().filter(|n|*n>0).is_none()){return false}
 if host.len()>253||!host.split('.').all(|p|!p.is_empty()&&p.len()<=63&&!p.starts_with('-')&&!p.ends_with('-')&&p.bytes().all(|b|b.is_ascii_alphanumeric()||b==b'-')){return false}
 if !private&&tail.contains('?'){return false}
 // Valid percent encoding is needed by legitimate ICS providers (e.g. Google holidays).
 // Never decode URL into curl config; raw CR/LF/quotes/backslashes already rejected.
 let b=tail.as_bytes();let mut i=0;
 while i<b.len(){if b[i]==b'%' {if i+2>=b.len()||!b[i+1].is_ascii_hexdigit()||!b[i+2].is_ascii_hexdigit(){return false}i+=3}else{i+=1}}
 true
}
fn bearer_valid(b:&[u8])->bool{!b.is_empty()&&b.len()<=512&&b.iter().all(|c|c.is_ascii_alphanumeric()||b"._~+/-=".contains(c))}
struct Subscription{label:String,url:String,bearer:Option<Vec<u8>>}
impl Drop for Subscription{
 fn drop(&mut self){if let Some(b)=self.bearer.as_mut(){b.fill(0)}
 // Private URL may contain a secret path/query; wipe its owned string bytes on drop.
 unsafe{self.url.as_bytes_mut().fill(0)}}
}
fn subscription(v:&V)->Option<Subscription>{
 let name=st(v,"label").filter(|s|label(s))?.to_owned();
 let url=match (v.get("url"),v.get("url_file")){
  (Some(x),None)=>{let s=x.str()?;if !url_valid(s,false){return None}s.to_owned()},
  (None,Some(_))=>{let b=strip_newline(read(path(v,"url_file")?,4096,true)?);let s=String::from_utf8(b).ok()?;if !url_valid(&s,true){return None}s},
  _=>return None};
 let bearer=if v.get("bearer_file").is_some(){let mut b=strip_newline(read(path(v,"bearer_file")?,514,true)?);if !bearer_valid(&b){b.fill(0);return None}Some(b)}else{None};
 Some(Subscription{label:name,url,bearer})
}
fn curl_args()->Vec<&'static str>{
 vec!["--kill-after=1s","12s","/usr/bin/curl","--disable","--silent","--show-error","--fail","--proto","=https","--proto-redir","=https","--max-redirs","0","--noproxy","*","--connect-timeout","4","--max-time","9","--max-filesize","4194304","--user-agent","Smooth-KDE/iCalendar","--header","Accept: text/calendar","--header","Accept-Encoding: identity","--write-out","\n%{http_code}","--config","-"]
}
fn fetch(s:&Subscription)->Option<Vec<u8>>{
 // curl config is sent via stdin, including URL and optional Bearer; neither argv nor env/logs.
 // Validation rejects config syntax injection; no redirects, no credentials inherited.
 let mut child=Command::new("/usr/bin/timeout").args(curl_args()).env_clear().env("PATH","/usr/bin:/bin").env("LC_ALL","C").stdin(Stdio::piped()).stdout(Stdio::piped()).stderr(Stdio::null()).spawn().ok()?;
 let ok=child.stdin.take().map(|mut w|{
  w.write_all(b"url = \"").and_then(|_|w.write_all(s.url.as_bytes())).and_then(|_|w.write_all(b"\"\n")).and_then(|_|{
   if let Some(b)=&s.bearer{w.write_all(b"header = \"Authorization: Bearer ")?;w.write_all(b)?;w.write_all(b"\"\n")?}Ok(())
  }).is_ok()
 }).unwrap_or(false);
 if !ok{let _=child.kill();let _=child.wait();return None}
 let mut b=Vec::new();let ok=child.stdout.take()?.take((ICS_MAX+5)as u64).read_to_end(&mut b).is_ok();
 if !ok||b.len()>ICS_MAX+4{let _=child.kill();let _=child.wait();return None}
 if !child.wait().ok()?.success()||!b.ends_with(b"\n200"){return None}
 b.truncate(b.len()-4);Some(b)
}
fn decode_calendar(body:&[u8])->Option<&str>{
 if body.is_empty()||body.len()>ICS_MAX{return None}
 let body=body.strip_prefix(&[0xef,0xbb,0xbf]).unwrap_or(body);
 let text=std::str::from_utf8(body).ok()?;
 // Reject incomplete/HTML/JSON bodies, using upstream whole() check and exact first marker.
 if !text.lines().find(|l|!l.trim().is_empty())?.trim().eq_ignore_ascii_case("BEGIN:VCALENDAR")||!ics::whole(text){return None}
 Some(text)
}
fn unavailable(reason:&str)->String{format!(r#"{{"available":false,"reason":{},"partial":false,"total":0,"events":[],"sources":[]}}"#,json::string(reason))}
fn sample_with(config:&Path,from:&str,to:&str,get:impl Fn(&Subscription)->Option<Vec<u8>>)->String{
 let Some((from,to))=bounds(from,to)else{return unavailable("invalid_date_range")};
 let Some(v)=read(config,CONFIG_MAX,false).and_then(|b|parse(std::str::from_utf8(&b).ok()?))else{return unavailable("not_configured")};
 if v.get("enabled").and_then(V::boolean)!=Some(true){return unavailable("disabled")}
 let Some(rows)=v.get("subscriptions").and_then(V::arr).filter(|r|!r.is_empty()&&r.len()<=MAX_SUBS)else{return unavailable("invalid_subscriptions")};
 let mut names=std::collections::BTreeSet::new();
 // Validate all explicit feed configs before a network request. No partial config guessing.
 let mut subs=Vec::new();for r in rows{
  let Some(s)=subscription(r)else{return unavailable("invalid_subscription_config")};
  if !names.insert(s.label.clone()){return unavailable("duplicate_subscription_label")}subs.push(s);
 }
 let mut statuses=Vec::new();let mut events=Vec::<(String,ics::Event)>::new();let mut good=0;
 for s in &subs{
  let loaded=get(s);
  let parsed=loaded.as_ref().and_then(|b|decode_calendar(b)).map(|text|calendar_io::parse_events(text,from,to));
  let available=parsed.is_some();let count=parsed.as_ref().map(Vec::len).unwrap_or(0);
  if let Some(v)=parsed{good+=1;events.extend(v.into_iter().map(|e|(s.label.clone(),e)))}
  statuses.push(format!(r#"{{"label":{},"available":{},"count":{}}}"#,json::string(&s.label),available,if available{count.to_string()}else{"null".into()}));
 }
 events.sort_by(|(a,x),(b,y)|(x.start,x.end,&x.title,a).cmp(&(y.start,y.end,&y.title,b)));
 let total=events.len();let data=events.iter().take(MAX_RESULTS).map(|(name,ev)|calendar_io::event_json(ev,Some(name))).collect::<Vec<_>>().join(",");
 format!(r#"{{"available":{},"partial":{},"total":{},"truncated":{},"events":[{}],"sources":[{}]}}"#,good>0,good>0&&good<subs.len(),total,total>MAX_RESULTS,data,statuses.join(","))
}
/// Config disabled/absent => no fetch. Explicit HTTPS subscriptions only.
pub fn sample(config:&Path,from:&str,to:&str)->String{sample_with(config,from,to,fetch)}
#[cfg(test)]mod tests{use super::*;
 const CAL:&str="BEGIN:VCALENDAR\r\nVERSION:2.0\r\nBEGIN:VEVENT\r\nUID:fixture\r\nDTSTART:20270101T120000\r\nDTEND:20270101T123000\r\nSUMMARY:Synthetic event\r\nRRULE:FREQ=DAILY;COUNT=3\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n";
 #[test]fn url_policy(){
  assert!(url_valid("https://calendar.example/public/en%23holiday%40group/basic.ics",false));
  assert!(url_valid("https://calendar.example/private/feed.ics?secret=synthetic",true));
  for x in ["http://calendar.example/feed","https://user:pass@calendar.example/feed","https://calendar.example/feed?x=1","https://calendar.example/feed#x","https://calendar.example/feed%zz","https://calendar.example/feed\"\nurl = \"https://evil","https://calendar.example:0/feed"]{assert!(!url_valid(x,false),"{x}")}
  assert!(!bearer_valid(b"secret\nheader = x"));assert!(bearer_valid(b"synthetic-token._123"));
 }
 #[test]fn parser_whole_and_range(){assert!(decode_calendar(CAL.as_bytes()).is_some());assert!(decode_calendar(b"BEGIN:VCALENDAR\nBEGIN:VEVENT").is_none());assert!(decode_calendar(b"<html>not a calendar</html>").is_none());assert!(decode_calendar(b"END:VCALENDAR").is_none());assert!(decode_calendar(&vec![b'x';ICS_MAX+1]).is_none());assert!(bounds("2027-01-01","2027-04-04").is_some());assert!(bounds("2027-01-01","2027-04-05").is_none());assert!(bounds("2027-01-01junk","2027-01-03").is_none());}
 #[test]fn fixed_transport_no_secret_args(){let a=curl_args();assert!(a.windows(2).any(|x|x==["--config","-"]));assert!(a.windows(2).any(|x|x==["--max-redirs","0"]));assert!(a.contains(&"--disable"));assert!(!a.contains(&"--location"));assert!(!a.iter().any(|x|x.contains("Authorization")||x.contains("https://")));}
 #[test]fn synthetic_partial_and_disabled(){
  use std::{fs,time::{SystemTime,UNIX_EPOCH}};
  let dir=std::env::temp_dir().join(format!("smooth-ics-sub-test-{}-{}",std::process::id(),SystemTime::now().duration_since(UNIX_EPOCH).unwrap().as_nanos()));fs::create_dir(&dir).unwrap();
  let config=dir.join("config.json");
  let c=|on|format!(r#"{{"enabled":{on},"subscriptions":[{{"label":"Work","url":"https://calendar.example/work.ics"}},{{"label":"Other","url":"https://calendar.example/other.ics"}}]}}"#);
  fs::write(&config,c(false)).unwrap();assert!(sample_with(&config,"2027-01-01","2027-01-05",|_|panic!("disabled fetch")).contains("disabled"));
  fs::write(&config,c(true)).unwrap();let result=sample_with(&config,"2027-01-01","2027-01-05",|s|if s.label=="Work"{Some(CAL.as_bytes().to_vec())}else{None});
  let v=parse(&result).unwrap();assert_eq!(v.get("available").unwrap().boolean(),Some(true));assert_eq!(v.get("partial").unwrap().boolean(),Some(true));assert_eq!(v.get("total").unwrap().num(),Some(3.0));assert!(result.contains(r#""source":"Work""#));assert!(!result.contains("calendar.example"));fs::remove_dir_all(dir).unwrap();
 }
 #[test]fn private_files_and_no_url_leak(){
  use std::{fs,os::unix::fs::PermissionsExt,time::{SystemTime,UNIX_EPOCH}};
  let dir=std::env::temp_dir().join(format!("smooth-ics-secret-test-{}-{}",std::process::id(),SystemTime::now().duration_since(UNIX_EPOCH).unwrap().as_nanos()));fs::create_dir(&dir).unwrap();
  let config=dir.join("config.json");let url=dir.join("url");let bearer=dir.join("bearer");let link=dir.join("link");
  fs::write(&url,"https://calendar.example/private.ics?token=synthetic_secret\n").unwrap();fs::write(&bearer,"synthetic_bearer\n").unwrap();
  fs::set_permissions(&url,fs::Permissions::from_mode(0o644)).unwrap();fs::set_permissions(&bearer,fs::Permissions::from_mode(0o600)).unwrap();
  let cfg=|p:&Path|format!(r#"{{"enabled":true,"subscriptions":[{{"label":"Private","url_file":{},"bearer_file":{}}}]}}"#,json::string(p.to_str().unwrap()),json::string(bearer.to_str().unwrap()));
  fs::write(&config,cfg(&url)).unwrap();assert!(sample_with(&config,"2027-01-01","2027-01-05",|_|panic!("insecure file fetch")).contains("invalid_subscription_config"));
  fs::set_permissions(&url,fs::Permissions::from_mode(0o600)).unwrap();
  let result=sample_with(&config,"2027-01-01","2027-01-05",|s|{assert!(s.url.contains("synthetic_secret"));assert_eq!(s.bearer.as_deref(),Some(b"synthetic_bearer".as_slice()));Some(CAL.as_bytes().to_vec())});
  assert!(result.contains(r#""available":true"#));assert!(!result.contains("synthetic_secret"));assert!(!result.contains("synthetic_bearer"));assert!(!result.contains(dir.to_str().unwrap()));
  std::os::unix::fs::symlink(&url,&link).unwrap();fs::write(&config,cfg(&link)).unwrap();assert!(sample_with(&config,"2027-01-01","2027-01-05",|_|panic!("symlink fetch")).contains("invalid_subscription_config"));fs::remove_dir_all(dir).unwrap();
 }
}
