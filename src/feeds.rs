// SPDX-License-Identifier: GPL-3.0-only
//! Opt-in feeds, adapted from Smooth 0.7.1 crates/core/src/feeds.rs
//! and crates/shell/src/jobs.rs (GPL-3.0). Linux implementation uses
//! only std, fixed HTTPS endpoints and a bounded JSON parser.
use crate::json;
use std::{collections::{BTreeMap,BTreeSet}, fs::File,io::Read,path::Path,process::{Command,Stdio}};
const LIMIT:usize=1024*1024;
#[derive(Clone,Debug)]
pub(crate) enum V { Null,Bool(bool),Num(f64),Str(String),Arr(Vec<V>),Obj(BTreeMap<String,V>) }
impl V {
 pub(crate) fn get(&self,k:&str)->Option<&V>{if let V::Obj(m)=self{m.get(k)}else{None}}
 pub(crate) fn str(&self)->Option<&str>{if let V::Str(s)=self{Some(s)}else{None}}
 pub(crate) fn num(&self)->Option<f64>{if let V::Num(n)=self{Some(*n)}else{None}}
 pub(crate) fn boolean(&self)->Option<bool>{if let V::Bool(b)=self{Some(*b)}else{None}}
 pub(crate) fn arr(&self)->Option<&[V]>{if let V::Arr(a)=self{Some(a)}else{None}}
}
struct Parser<'a>{s:&'a [u8],i:usize,n:usize}
impl<'a> Parser<'a>{
 fn ws(&mut self){while self.s.get(self.i).is_some_and(|b|b.is_ascii_whitespace()){self.i+=1;}}
 fn eat(&mut self,c:u8)->bool{self.ws();if self.s.get(self.i)==Some(&c){self.i+=1;true}else{false}}
 fn literal(&mut self,x:&[u8])->Option<()> {if self.s.get(self.i..self.i+x.len())?==x{self.i+=x.len();Some(())}else{None}}
 fn hex4(&mut self)->Option<u16>{let x=std::str::from_utf8(self.s.get(self.i..self.i+4)?).ok()?;if !x.bytes().all(|b|b.is_ascii_hexdigit()){return None}self.i+=4;u16::from_str_radix(x,16).ok()}
 fn string(&mut self)->Option<String>{
  if !self.eat(b'"'){return None}let mut b=Vec::new();
  while let Some(&c)=self.s.get(self.i){self.i+=1;match c{
   b'"'=>return String::from_utf8(b).ok(),0..=31=>return None,
   b'\\'=>{let esc=*self.s.get(self.i)?;self.i+=1;match esc{
    b'"'|b'\\'|b'/'=>b.push(esc),b'b'=>b.push(8),b'f'=>b.push(12),b'n'=>b.push(10),b'r'=>b.push(13),b't'=>b.push(9),
    b'u'=>{let a=self.hex4()?;let u=if (0xd800..=0xdbff).contains(&a){self.literal(b"\\u")?;let z=self.hex4()?;if !(0xdc00..=0xdfff).contains(&z){return None}0x10000+((a as u32-0xd800)<<10)+(z as u32-0xdc00)}else{a as u32};let mut buf=[0;4];b.extend_from_slice(char::from_u32(u)?.encode_utf8(&mut buf).as_bytes());},_=>return None}},
   _=>b.push(c)}}
  None
 }
 fn number(&mut self)->Option<V>{let st=self.i;if self.s.get(self.i)==Some(&b'-'){self.i+=1;}
  if self.s.get(self.i)==Some(&b'0'){self.i+=1;}else{if !matches!(self.s.get(self.i),Some(b'1'..=b'9')){return None}self.digits()?;}
  if self.s.get(self.i)==Some(&b'.'){self.i+=1;self.digits()?;}
  if matches!(self.s.get(self.i),Some(b'e'|b'E')){self.i+=1;if matches!(self.s.get(self.i),Some(b'+'|b'-')){self.i+=1;}self.digits()?;}
  let x=std::str::from_utf8(&self.s[st..self.i]).ok()?.parse::<f64>().ok()?;x.is_finite().then_some(V::Num(x))
 }
 fn digits(&mut self)->Option<()> {let st=self.i;while self.s.get(self.i).is_some_and(|b|b.is_ascii_digit()){self.i+=1;} (self.i>st).then_some(())}
 fn val(&mut self,d:usize)->Option<V>{self.ws();self.n+=1;if d>32||self.n>50000{return None}match *self.s.get(self.i)?{
  b'"'=>Some(V::Str(self.string()?)),b't'=>{self.literal(b"true")?;Some(V::Bool(true))},b'f'=>{self.literal(b"false")?;Some(V::Bool(false))},b'n'=>{self.literal(b"null")?;Some(V::Null)},
  b'['=>{self.i+=1;let mut a=Vec::new();if self.eat(b']'){return Some(V::Arr(a))}loop{a.push(self.val(d+1)?);if self.eat(b']'){return Some(V::Arr(a))}if !self.eat(b','){return None}}},
  b'{'=>{self.i+=1;let mut m=BTreeMap::new();if self.eat(b'}'){return Some(V::Obj(m))}loop{let k=self.string()?;if !self.eat(b':'){return None}if m.insert(k,self.val(d+1)?).is_some(){return None}if self.eat(b'}'){return Some(V::Obj(m))}if !self.eat(b','){return None}}},
  b'-'|b'0'..=b'9'=>self.number(),_=>None
 }}
}
pub(crate) fn parse(text:&str)->Option<V>{if text.len()>LIMIT{return None}let mut p=Parser{s:text.as_bytes(),i:0,n:0};let v=p.val(0)?;p.ws();(p.i==p.s.len()).then_some(v)}
pub(crate) fn read_json(path:&Path)->Option<V>{
 let md=std::fs::symlink_metadata(path).ok()?;
 if !md.is_file()||md.len()>LIMIT as u64{return None}
 let f=File::open(path).ok()?;if !f.metadata().ok()?.is_file(){return None}
 let mut b=String::new();f.take((LIMIT+1) as u64).read_to_string(&mut b).ok()?;parse(&b)
}
pub(crate) fn no(reason:&str)->String{format!(r#"{{"available":false,"reason":{}}}"#,json::string(reason))}
fn enabled(v:&V)->bool{v.get("enabled").and_then(V::boolean)==Some(true)}
fn n(v:Option<&V>)->String{v.and_then(V::num).map(|x|format!("{x:.2}")).unwrap_or("null".into())}
fn s(v:Option<&V>)->String{v.and_then(V::str).filter(|x|x.len()<=256).map(json::string).unwrap_or("null".into())}
fn sky(c:i64)->&'static str{match c {0|1=>"clear",2=>"partly",45|48=>"fog",51..=67|80..=82=>"rain",71..=77|85|86=>"snow",95.. =>"storm",_=>"cloudy"}}
fn indexed<'a>(v:&'a V,k:&str,i:usize)->Option<&'a V>{v.get(k)?.arr()?.get(i)}
fn row_sky(v:Option<&V>)->String{v.and_then(V::num).map(|x|json::string(sky(x as i64))).unwrap_or("null".into())}
fn weather_json(v:&V,town:&str)->Option<String>{
 let c=v.get("current")?;let h=v.get("hourly")?;let d=v.get("daily")?;c.get("temperature_2m")?.num()?;c.get("time")?.str()?;
 let mut hours=Vec::new();for(i,t)in h.get("time")?.arr()?.iter().take(168).enumerate(){if indexed(h,"temperature_2m",i).and_then(V::num).is_none(){continue}hours.push(format!(r#"{{"time":{},"temperature":{},"code":{},"sky":{},"rain":{},"is_day":{}}}"#,s(Some(t)),n(indexed(h,"temperature_2m",i)),n(indexed(h,"weather_code",i)),row_sky(indexed(h,"weather_code",i)),n(indexed(h,"precipitation_probability",i)),n(indexed(h,"is_day",i))));}
 let mut days=Vec::new();for(i,t)in d.get("time")?.arr()?.iter().take(7).enumerate(){days.push(format!(r#"{{"date":{},"low":{},"high":{},"code":{},"sky":{},"rain":{},"uv":{},"sunrise":{},"sunset":{}}}"#,s(Some(t)),n(indexed(d,"temperature_2m_min",i)),n(indexed(d,"temperature_2m_max",i)),n(indexed(d,"weather_code",i)),row_sky(indexed(d,"weather_code",i)),n(indexed(d,"precipitation_probability_max",i)),n(indexed(d,"uv_index_max",i)),s(indexed(d,"sunrise",i)),s(indexed(d,"sunset",i))));}
 Some(format!(r#"{{"available":true,"source":"Open-Meteo","town":{},"units":"C","time":{},"temperature":{},"feels":{},"wind":{},"humidity":{},"code":{},"sky":{},"is_day":{},"hourly":[{}],"daily":[{}]}}"#,json::string(town),s(c.get("time")),n(c.get("temperature_2m")),n(c.get("apparent_temperature")),n(c.get("wind_speed_10m")),n(c.get("relative_humidity_2m")),n(c.get("weather_code")),row_sky(c.get("weather_code")),n(c.get("is_day")),hours.join(","),days.join(",")))
}
fn curl(url:&str,accept:&str)->Option<V>{
 // No redirects, curlrc, netrc, proxy inheritance, secrets, or shell. URLs are built internally.
 let mut child=Command::new("/usr/bin/curl").env_clear().args(["--disable","--silent","--show-error","--fail","--proto","=https","--noproxy","*","--connect-timeout","3","--max-time","8","--max-filesize","1048576","--user-agent","Smooth-KDE/0.2","--header",accept,"--url",url]).stdin(Stdio::null()).stdout(Stdio::piped()).stderr(Stdio::null()).spawn().ok()?;
 let mut data=Vec::new();let ok=child.stdout.take()?.take((LIMIT+1)as u64).read_to_end(&mut data).is_ok();
 if !ok||data.len()>LIMIT{let _=child.kill();let _=child.wait();return None}
 if !child.wait().ok()?.success(){return None}parse(std::str::from_utf8(&data).ok()?)
}
/// Config (explicit dedicated file): {"enabled":true,"latitude":50,"longitude":20,"town":"...","air":false}.
/// Temperature Celsius (display may convert). Absent/invalid config never requests network.
pub fn weather(config:&Path)->String{
 let Some(v)=read_json(config)else{return no("not_configured")};if !enabled(&v){return no("disabled")}
 let Some(lat)=v.get("latitude").and_then(V::num).filter(|x|(-90.0..=90.0).contains(x))else{return no("invalid_coordinates")};
 let Some(lon)=v.get("longitude").and_then(V::num).filter(|x|(-180.0..=180.0).contains(x))else{return no("invalid_coordinates")};
 let town=v.get("town").and_then(V::str).filter(|x|x.len()<=160).unwrap_or("");
 let url=format!("https://api.open-meteo.com/v1/forecast?latitude={lat:.3}&longitude={lon:.3}&current=temperature_2m,apparent_temperature,relative_humidity_2m,wind_speed_10m,weather_code,is_day&hourly=temperature_2m,weather_code,precipitation_probability,is_day&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max,uv_index_max,sunrise,sunset&timezone=auto&forecast_days=7");
 let Some(mut out)=curl(&url,"Accept: application/json").and_then(|v|weather_json(&v,town))else{return no("network_or_data_unavailable")};
 if v.get("air").and_then(V::boolean)==Some(true){let url=format!("https://air-quality-api.open-meteo.com/v1/air-quality?latitude={lat:.3}&longitude={lon:.3}&current=european_aqi,us_aqi");let air=curl(&url,"Accept: application/json").and_then(|a|Some(format!(r#"{{"european":{},"us":{}}}"#,n(a.get("current")?.get("european_aqi")),n(a.get("current")?.get("us_aqi"))))).unwrap_or("null".into());out.pop();out.push_str(&format!(r#","air":{air}}}"#));}
 out
}
fn encode(s:&str)->String{let mut o=String::new();for b in s.bytes(){if b.is_ascii_alphanumeric()||b"-._~".contains(&b){o.push(b as char)}else{o.push_str(&format!("%{b:02X}"))}}o}
fn towns(v:&V)->Option<String>{
 let mut out=Vec::new();for r in v.get("results")?.arr()?.iter().take(50){
  let Some(lat)=r.get("latitude").and_then(V::num).filter(|x|(-90.0..=90.0).contains(x))else{continue};
  let Some(lon)=r.get("longitude").and_then(V::num).filter(|x|(-180.0..=180.0).contains(x))else{continue};
  let Some(name)=r.get("name").and_then(V::str).filter(|s|s.len()<=160)else{continue};
  let region=[r.get("admin1"),r.get("country")].into_iter().flatten().filter_map(V::str).filter(|s|s.len()<=100).collect::<Vec<_>>().join(", ");
  out.push(format!(r#"{{"name":{},"region":{},"latitude":{lat:.4},"longitude":{lon:.4}}}"#,json::string(name),json::string(&region)));
 }
 Some(format!(r#"{{"available":true,"source":"Open-Meteo","towns":[{}]}}"#,out.join(",")))
}
/// Explicit opt-in town search; query is encoded, no location is auto-detected.
pub fn geocode(config:&Path, query:&str)->String{
 let Some(v)=read_json(config)else{return no("not_configured")};if !enabled(&v){return no("disabled")}
 let q=query.trim();if q.is_empty()||q.len()>160||q.chars().any(|c|c.is_control()){return no("invalid_query")}
 let language=v.get("language").and_then(V::str).filter(|s|s.len()==2&&s.bytes().all(|b|b.is_ascii_lowercase())).unwrap_or("en");
 curl(&format!("https://geocoding-api.open-meteo.com/v1/search?count=50&language={language}&name={}",encode(q)),"Accept: application/json").and_then(|v|towns(&v)).unwrap_or_else(||no("network_or_data_unavailable"))
}
fn username(s:&str)->bool{!s.is_empty()&&s.len()<=39&&s.bytes().all(|b|b.is_ascii_alphanumeric()||b==b'-')&&!s.starts_with('-')&&!s.ends_with('-')&&!s.contains("--")}
fn date(s:&str)->Option<&str>{let d=s.get(..10)?;if d.as_bytes()[4]!=b'-'||d.as_bytes()[7]!=b'-'||!d.bytes().enumerate().all(|(i,b)|i==4||i==7||b.is_ascii_digit()){return None}Some(d)}
fn activity(v:&V,user:&str)->Option<String>{
 let a=v.arr()?;let mut days:BTreeMap<&str,usize>=BTreeMap::new();let mut kinds:BTreeMap<&str,usize>=BTreeMap::new();let mut seen=BTreeSet::new();
 for r in a.iter().take(100){let Some(d)=r.get("created_at").and_then(V::str).and_then(date)else{continue};let Some(id)=r.get("id").and_then(V::str)else{continue};if !seen.insert(id){continue}*days.entry(d).or_default()+=1;if let Some(k)=r.get("type").and_then(V::str).filter(|k|k.len()<=40&&k.bytes().all(|b|b.is_ascii_alphanumeric())){*kinds.entry(k).or_default()+=1}}
 let rows=days.iter().rev().take(7).map(|(d,n)|format!(r#"{{"date":{},"events":{}}}"#,json::string(d),n)).collect::<Vec<_>>().join(",");
 let types=kinds.iter().map(|(k,n)|format!("{}:{}",json::string(k),n)).collect::<Vec<_>>().join(",");
 Some(format!(r#"{{"available":true,"source":"GitHub public events API","user":{},"complete":false,"limit":100,"count":{},"days":[{}],"types":{{{}}}}}"#,json::string(user),seen.len(),rows,types))
}
/// Config: {"enabled":true,"username":"octocat"}. Public recent events, not private or exact contributions.
pub fn github(config:&Path)->String{
 let Some(v)=read_json(config)else{return no("not_configured")};if !enabled(&v){return no("disabled")}
 let Some(user)=v.get("username").and_then(V::str).filter(|s|username(s))else{return no("invalid_username")};
 curl(&format!("https://api.github.com/users/{user}/events/public?per_page=100"),"Accept: application/vnd.github+json").and_then(|v|activity(&v,user)).unwrap_or_else(||no("network_or_data_unavailable"))
}
#[cfg(test)]mod tests{use super::*;
 #[test]fn parses_strict(){assert_eq!(parse(r#"{"x":"\uD83D\uDE00","n":-1.6e2}"#).unwrap().get("x").unwrap().str(),Some("😀"));for x in ["01","1e","NaN","[1,]","{\"x\":1,\"x\":2}","\"\\ud800\"","{}junk"]{assert!(parse(x).is_none(),"{x}");}}
 #[test]fn weather_negative_and_missing(){let v=parse(r#"{"current":{"time":"2026-12-24T11:15","temperature_2m":-2,"weather_code":71},"hourly":{"time":["x","y"],"temperature_2m":[-3,null]},"daily":{"time":["2026-12-24"],"temperature_2m_min":[-5]}}"#).unwrap();let out=parse(&weather_json(&v,"A").unwrap()).unwrap();assert_eq!(out.get("temperature").unwrap().num(),Some(-2.0));assert_eq!(out.get("hourly").unwrap().arr().unwrap().len(),1);}
 #[test]fn activity_dedup(){let v=parse(r#"[{"id":"x","type":"PushEvent","created_at":"2026-12-24T12:00:00Z"},{"id":"x","type":"PushEvent","created_at":"2026-12-24T12:00:00Z"}]"#).unwrap();assert_eq!(parse(&activity(&v,"ada").unwrap()).unwrap().get("count").unwrap().num(),Some(1.0));assert!(!username("x/../../a"));assert!(!username("x?token=secret"));assert!(username("ada-123"));}
 #[test]fn geocode_synthetic(){let v=parse(r#"{"results":[{"name":"Kraków","latitude":50.1,"longitude":20,"country":"Poland"}]}"#).unwrap();assert_eq!(parse(&towns(&v).unwrap()).unwrap().get("towns").unwrap().arr().unwrap().len(),1);assert_eq!(encode("г &x"),"%D0%B3%20%26x");assert!(geocode(Path::new("/nonexistent/smooth-disabled-fixture"),"A").contains("not_configured"));}
 #[test]fn default_disabled(){assert!(weather(Path::new("/nonexistent/smooth-disabled-fixture")).contains("not_configured"));assert!(github(Path::new("/nonexistent/smooth-disabled-fixture")).contains("not_configured"));}
}
