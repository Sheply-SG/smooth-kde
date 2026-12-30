// SPDX-License-Identifier: GPL-3.0-only
//! GitHub contribution calendar, not recent Events. Explicit local export or
//! opt-in official GraphQL request. No token discovery; credentials only in stdin.
use crate::{date::Date,feeds::{parse,V,no},json};
use std::{collections::{BTreeMap,BTreeSet},fs::OpenOptions,io::{Read,Write},os::unix::fs::{OpenOptionsExt,MetadataExt},path::Path,process::{Command,Stdio}};
const MAX:usize=1024*1024;
const TOKEN_MAX:usize=512;
const API:&str="https://api.github.com/graphql";
fn st<'a>(v:&'a V,k:&str)->Option<&'a str>{v.get(k)?.str()}
fn username(s:&str)->bool{!s.is_empty()&&s.len()<=39&&s.bytes().all(|b|b.is_ascii_alphanumeric()||b==b'-')&&!s.starts_with('-')&&!s.ends_with('-')&&!s.contains("--")}
fn date(s:&str)->Option<Date>{let d=Date::parse(s)?;(s==d.key()&&(1970..=9999).contains(&d.y)).then_some(d)}
fn moment_day(s:&str)->Option<Date>{
 if s.len()<20||s.get(10..11)?!="T"{return None}
 let d=date(s.get(..10)?)?;let h=s.get(11..13)?.parse::<u8>().ok()?;let m=s.get(14..16)?.parse::<u8>().ok()?;let sec=s.get(17..19)?.parse::<u8>().ok()?;
 if s.get(13..14)?!=":"||s.get(16..17)?!=":"||h>=24||m>=60||sec>=60{return None}
 let t=s.get(19..)?;if t!="Z"&&!t.strip_prefix('.').and_then(|x|x.strip_suffix('Z')).is_some_and(|x|!x.is_empty()&&x.bytes().all(|b|b.is_ascii_digit())){return None}Some(d)
}
fn uint(v:Option<&V>)->Option<u64>{let n=v?.num()?;((0.0..=2147483647.0).contains(&n)&&n.fract()==0.0).then_some(n as u64)}
fn level(v:&V)->Option<u8>{Some(match v.str()?{"NONE"=>0,"FIRST_QUARTILE"=>1,"SECOND_QUARTILE"=>2,"THIRD_QUARTILE"=>3,"FOURTH_QUARTILE"=>4,_=>return None})}
fn weekday(d:Date)->usize{(d.weekday()+1)%7} // GitHub Sunday=0
fn sunday(d:Date)->Date{d.add(-(weekday(d) as i64))}
fn read_file(path:&Path,cap:usize,secret:bool)->Option<Vec<u8>>{
 if !path.is_absolute()||path.as_os_str().len()>4096||!std::fs::symlink_metadata(path).ok()?.is_file(){return None}
 let f=OpenOptions::new().read(true).custom_flags(0x20000|0x800).open(path).ok()?;let m=f.metadata().ok()?;
 if !m.is_file()||m.len()>cap as u64||secret&&m.mode()&0o077!=0{return None}
 let mut b=Vec::new();f.take((cap+1)as u64).read_to_end(&mut b).ok()?;(b.len()<=cap).then_some(b)
}
fn read_json(path:&Path)->Option<V>{parse(std::str::from_utf8(&read_file(path,MAX,false)?).ok()?)}
fn token(path:&Path)->Option<Vec<u8>>{
 let mut b=read_file(path,TOKEN_MAX,true)?;
 if b.ends_with(b"\r\n"){b.truncate(b.len()-2)}else if b.ends_with(b"\n"){b.pop();}
 if b.len()<20||b.len()>255||!b.iter().all(|x|x.is_ascii_alphanumeric()||*x==b'_'){b.fill(0);return None}
 Some(b)
}
#[derive(Clone,Copy)]struct Day{date:Date,count:u64,level:u8}
type Range=Option<(Date,Date)>;
fn calendar(v:&V,user:&str,requested:Range,source:&str)->Option<String>{
 if !username(user){return None}
 if let Some(e)=v.get("errors"){if !e.arr().is_some_and(|a|a.is_empty()){return None}}
 let u=v.get("data")?.get("user")?;
 let login=st(u,"login").filter(|s|username(s)&&s.eq_ignore_ascii_case(user))?;
 let coll=u.get("contributionsCollection")?;
 let cal=coll.get("contributionCalendar")?;let total=uint(cal.get("totalContributions"))?;
 let reported=match (st(coll,"startedAt"),st(coll,"endedAt")){
  (Some(a),Some(b))=>{let a=moment_day(a)?;let b=moment_day(b)?;if a>b||b.days()-a.days()>366{return None}Some((a,b))},
  (None,None)=>None,_=>return None};
 if let(Some((a,b)),Some((c,d)))=(requested,reported){if a!=c||b!=d{return None}}
 let raw=cal.get("weeks")?.arr()?;if raw.is_empty()||raw.len()>54{return None}
 let mut seen=BTreeSet::new();let mut weeks=BTreeMap::<Date,Vec<Day>>::new();let mut prev=None;
 for week in raw{
  let days=week.get("contributionDays")?.arr()?;if days.is_empty()||days.len()>7{return None}
  let mut start=None;
  for row in days{
   let d=date(st(row,"date")?)?;let count=uint(row.get("contributionCount"))?;let l=level(row.get("contributionLevel")?)?;
   if (count==0)!=(l==0)||!seen.insert(d)||prev.is_some_and(|p|d<=p){return None}
   if let Some(w)=row.get("weekday"){if uint(Some(w))? as usize!=weekday(d){return None}}
   let s=sunday(d);if start.is_some_and(|x|x!=s){return None}start=Some(s);
   if let Some((a,b))=reported.or(requested){if d<a||d>b{return None}}
   weeks.entry(s).or_default().push(Day{date:d,count,level:l});prev=Some(d);
  }
  // Reject a week split across duplicate records instead of silently merging it.
  let s=start?;if weeks.get(&s)?.len()!=days.len(){return None}
 }
 if seen.len()>367{return None}
 let first=*seen.first()?;let last=*seen.last()?;if last.days()-first.days()>366{return None}
 let (grid_first,grid_last)=reported.or(requested).unwrap_or((first,last));
 let first_week=sunday(grid_first);let week_count=(sunday(grid_last).days()-first_week.days())/7+1;
 if !(1..=54).contains(&week_count){return None}
 let observed_total=weeks.values().flatten().map(|d|d.count).sum::<u64>();
 // A calendar claims a total across its own days. Never silently fabricate missing counts.
 if observed_total!=total{return None}
 let complete=reported.is_some()&&first==grid_first&&last==grid_last&&seen.len() as i64==grid_last.days()-grid_first.days()+1;
 let rows=weeks.iter().map(|(start,days)|{
  let i=(start.days()-first_week.days())/7;
  let cells=days.iter().map(|d|format!(r#"{{"date":{},"count":{},"level":{},"weekday":{}}}"#,json::string(&d.date.key()),d.count,d.level,weekday(d.date))).collect::<Vec<_>>().join(",");
  format!(r#"{{"index":{i},"days":[{cells}]}}"#)
 }).collect::<Vec<_>>().join(",");
 Some(format!(r#"{{"available":true,"mode":"contribution_calendar","source":{},"user":{},"total":{},"observed_days":{},"complete":{},"first":{},"last":{},"period_from":{},"period_to":{},"week_count":{},"weeks":[{}]}}"#,json::string(source),json::string(login),total,seen.len(),complete,json::string(&first.key()),json::string(&last.key()),json::string(&grid_first.key()),json::string(&grid_last.key()),week_count,rows))
}
fn range(v:&V)->Option<Range>{
 match (v.get("from"),v.get("to")){
  (None,None)=>Some(None),
  (Some(a),Some(b))=>{let a=date(a.str()?)?;let b=date(b.str()?)?;if a>b||b.days()-a.days()>366{return None}Some(Some((a,b)))},
  _=>None,
 }
}
fn request_body(user:&str,range:Range)->String{
 // GraphQL variables, no account name interpolated in the query.
 let q="query($login:String!,$from:DateTime,$to:DateTime){user(login:$login){login contributionsCollection(from:$from,to:$to){startedAt endedAt contributionCalendar{totalContributions weeks{contributionDays{date contributionCount contributionLevel weekday}}}}}}";
 let (a,b)=range.map(|(a,b)|(json::string(&format!("{}T00:00:00Z",a.key())),json::string(&format!("{}T23:59:59Z",b.key())))).unwrap_or(("null".into(),"null".into()));
 format!(r#"{{"query":{},"variables":{{"login":{},"from":{},"to":{}}}}}"#,json::string(q),json::string(user),a,b)
}
fn curl_args(body:&str)->Vec<&str>{
 vec!["--kill-after=1s","15s","/usr/bin/curl","--disable","--silent","--show-error","--fail","--proto","=https","--proto-redir","=https","--max-redirs","0","--noproxy","*","--connect-timeout","4","--max-time","12","--max-filesize","1048576","--header","@-","--header","Content-Type: application/json","--header","Accept: application/json","--user-agent","Smooth-KDE/contributions","--data-binary",body,"--write-out","\n%{http_code}","--url",API]
}
fn graphql(user:&str,r:Range,secret:&mut [u8])->Option<V>{
 let body=request_body(user,r);
 // curl reads Authorization header from stdin, not argv, env, config or a log file.
 // No redirect; only HTTPS on fixed official host; require HTTP 200 after transfer.
 let mut child=Command::new("/usr/bin/timeout").args(curl_args(&body))
 .env_clear().env("PATH","/usr/bin:/bin").env("LC_ALL","C").stdin(Stdio::piped()).stdout(Stdio::piped()).stderr(Stdio::null()).spawn().ok()?;
 let ok=child.stdin.take().map(|mut w|w.write_all(b"Authorization: Bearer ").and_then(|_|w.write_all(secret)).and_then(|_|w.write_all(b"\n")).is_ok()).unwrap_or(false);
 secret.fill(0);
 if !ok{let _=child.kill();let _=child.wait();return None}
 let mut b=Vec::new();let ok=child.stdout.take()?.take((MAX+5)as u64).read_to_end(&mut b).is_ok();
 if !ok||b.len()>MAX+4{let _=child.kill();let _=child.wait();return None}
 if !child.wait().ok()?.success()||!b.ends_with(b"\n200"){return None}
 b.truncate(b.len()-4);parse(std::str::from_utf8(&b).ok()?)
}
fn path<'a>(v:&'a V,k:&str)->Option<&'a Path>{st(v,k).filter(|s|s.len()<=4096).map(Path::new).filter(|p|p.is_absolute())}
/// Separate opt-in config, not the public events config. No public-feed request here.
pub fn sample(config:&Path)->String{
 let Some(v)=read_json(config)else{return no("not_configured")};
 if v.get("enabled").and_then(V::boolean)!=Some(true){return no("disabled")}
 let Some(user)=st(&v,"username").filter(|s|username(s))else{return no("invalid_username")};
 let Some(r)=range(&v)else{return no("invalid_range")};
 match st(&v,"mode"){
  Some("local_export")=>{
   let Some(loaded)=path(&v,"export_path").and_then(read_json)else{return no("export_unavailable")};
   calendar(&loaded,user,r,"local_graphql_export").unwrap_or_else(||no("invalid_calendar_data"))
  },
  Some("graphql")=>{
   let Some(mut t)=path(&v,"token_file").and_then(token)else{return no("token_file_unavailable_or_insecure")};
   let got=graphql(user,r,&mut t);t.fill(0);
   got.as_ref().and_then(|x|calendar(x,user,r,"github_graphql")).unwrap_or_else(||no("network_or_calendar_unavailable"))
  },
  _=>no("unsupported_mode")
 }
}
#[cfg(test)]mod tests{use super::*;
 fn fixture()->V{parse(r#"{"data":{"user":{"login":"Example","contributionsCollection":{"startedAt":"2026-01-01T00:00:00Z","endedAt":"2026-01-04T23:59:59Z","contributionCalendar":{"totalContributions":5,"weeks":[{"contributionDays":[{"date":"2026-01-01","contributionCount":0,"contributionLevel":"NONE","weekday":4},{"date":"2026-01-02","contributionCount":2,"contributionLevel":"SECOND_QUARTILE","weekday":5},{"date":"2026-01-03","contributionCount":1,"contributionLevel":"FIRST_QUARTILE","weekday":6}]},{"contributionDays":[{"date":"2026-01-04","contributionCount":2,"contributionLevel":"THIRD_QUARTILE","weekday":0}]}]}}}}}"#).unwrap()}
 #[test]fn exact_counts_levels_weekdays(){let j=calendar(&fixture(),"example",None,"fixture").unwrap();let v=parse(&j).unwrap();assert_eq!(v.get("total").unwrap().num(),Some(5.0));assert_eq!(v.get("complete").unwrap().boolean(),Some(true));assert_eq!(v.get("week_count").unwrap().num(),Some(2.0));assert!(j.contains(r#""date":"2026-01-01","count":0,"level":0,"weekday":4"#));}
 fn mutate(f:impl FnOnce(&mut V))->V{let mut v=fixture();f(&mut v);v}
 fn cal_mut(v:&mut V)->&mut BTreeMap<String,V>{let V::Obj(a)=v else{panic!()};let V::Obj(b)=a.get_mut("data").unwrap()else{panic!()};let V::Obj(c)=b.get_mut("user").unwrap()else{panic!()};let V::Obj(d)=c.get_mut("contributionsCollection").unwrap()else{panic!()};let V::Obj(e)=d.get_mut("contributionCalendar").unwrap()else{panic!()};e}
 #[test]fn rejects_unknown_invalid_and_mismatches(){
  let v=mutate(|v|{cal_mut(v).insert("totalContributions".into(),V::Num(9.0));});assert!(calendar(&v,"Example",None,"x").is_none());
  assert!(calendar(&fixture(),"other",None,"x").is_none());
  let v=mutate(|v|{if let V::Obj(m)=v{m.insert("errors".into(),V::Arr(vec![V::Obj(BTreeMap::new())]));}});assert!(calendar(&v,"Example",None,"x").is_none());
  let v=mutate(|v|{let V::Arr(w)=cal_mut(v).get_mut("weeks").unwrap()else{panic!()};let V::Obj(w)=&mut w[0]else{panic!()};let V::Arr(d)=w.get_mut("contributionDays").unwrap()else{panic!()};let V::Obj(d)=&mut d[0]else{panic!()};d.insert("contributionLevel".into(),V::Str("UNKNOWN".into()));});assert!(calendar(&v,"Example",None,"x").is_none());
  assert!(date("2026-02-29").is_none());assert!(date("2026-01-01junk").is_none());
 }
 #[test]fn rejects_duplicate_bad_count_and_range(){
  let change=|k:&str,value:V|mutate(|v|{let V::Arr(w)=cal_mut(v).get_mut("weeks").unwrap()else{panic!()};let V::Obj(w)=&mut w[0]else{panic!()};let V::Arr(d)=w.get_mut("contributionDays").unwrap()else{panic!()};let V::Obj(d)=&mut d[1]else{panic!()};d.insert(k.into(),value);});
  for (k,v) in [("date",V::Str("2026-01-01".into())),("contributionCount",V::Num(-1.0)),("contributionCount",V::Num(1.5)),("contributionCount",V::Num(0.0)),("weekday",V::Num(2.0))]{assert!(calendar(&change(k,v),"Example",None,"x").is_none());}
  assert!(calendar(&fixture(),"Example",Some((Date::new(2026,1,2),Date::new(2026,1,4))),"x").is_none());
 }
 #[test]fn transport_arguments_only_fixed_host_no_secret(){
  let b=request_body("Example",None);let a=curl_args(&b);
  assert_eq!(a.last(),Some(&API));assert!(a.windows(2).any(|x|x==["--header","@-"]));
  assert!(a.windows(2).any(|x|x==["--max-redirs","0"]));assert!(!a.contains(&"--location"));assert!(a.contains(&"--disable"));assert!(!a.iter().any(|x|x.contains("Authorization")));
 }
 #[test]fn missing_day_not_fabricated(){
  let v=mutate(|v|{let V::Arr(w)=cal_mut(v).get_mut("weeks").unwrap()else{panic!()};let V::Obj(w)=&mut w[0]else{panic!()};let V::Arr(d)=w.get_mut("contributionDays").unwrap()else{panic!()};d.remove(0);});
  let j=calendar(&v,"Example",None,"x").unwrap();assert!(j.contains(r#""complete":false"#));assert!(!j.contains(r#""date":"2026-01-01""#));assert!(j.contains(r#""observed_days":3"#));
 }
 #[test]fn request_ranges_are_explicit(){let r=range(&parse(r#"{"from":"2026-01-01","to":"2026-01-04"}"#).unwrap()).unwrap();let b=request_body("Example",r);assert!(b.contains("2026-01-01T00:00:00Z"));assert!(b.contains("2026-01-04T23:59:59Z"));assert!(range(&parse(r#"{"from":"2026-01-01","to":"2027-01-03"}"#).unwrap()).is_none());assert!(range(&parse(r#"{"from":"2026-01-01"}"#).unwrap()).is_none());}
 #[test]fn local_export_and_token_file_constraints(){
  use std::{fs,os::unix::fs::PermissionsExt,time::{SystemTime,UNIX_EPOCH}};
  let dir=std::env::temp_dir().join(format!("smooth-github-calendar-test-{}-{}",std::process::id(),SystemTime::now().duration_since(UNIX_EPOCH).unwrap().as_nanos()));fs::create_dir(&dir).unwrap();
  let config=dir.join("config.json");let export=dir.join("export.json");let key=dir.join("token");let link=dir.join("link");
  fs::write(&export,r#"{"data":{"user":{"login":"Example","contributionsCollection":{"contributionCalendar":{"totalContributions":0,"weeks":[{"contributionDays":[{"date":"2026-01-01","contributionCount":0,"contributionLevel":"NONE"}]}]}}}}}"#).unwrap();
  fs::write(&config,format!(r#"{{"enabled":true,"mode":"local_export","username":"Example","export_path":{}}}"#,json::string(export.to_str().unwrap()))).unwrap();
  let got=sample(&config);assert!(got.contains(r#""available":true"#));assert!(got.contains(r#""total":0"#));assert!(!got.contains(dir.to_str().unwrap()));
  fs::write(&key,"synthetic_test_token_1234567890\n").unwrap();fs::set_permissions(&key,fs::Permissions::from_mode(0o644)).unwrap();assert!(token(&key).is_none());
  fs::set_permissions(&key,fs::Permissions::from_mode(0o600)).unwrap();assert!(token(&key).is_some());
  std::os::unix::fs::symlink(&key,&link).unwrap();assert!(token(&link).is_none());fs::write(&key,"token\nHeader: inject").unwrap();assert!(token(&key).is_none());
  fs::remove_dir_all(dir).unwrap();
 }
}
