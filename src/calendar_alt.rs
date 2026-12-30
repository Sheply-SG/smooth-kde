// SPDX-License-Identifier: GPL-3.0-only
// KDE Linux alternative calendar adapter. Uses system ICU dynamically (like the Windows
// platform upstream), with no compulsory dependency and a clear unavailable result.
use crate::{calendars,date::Date,json};
use std::ffi::{c_void,c_char,c_int,CString};
#[derive(Clone,Copy,Debug,PartialEq,Eq)]
pub enum Calendar {Off,Gregorian,Persian,Islamic,Hebrew,Chinese,Vietnamese,Korean}
impl Calendar {fn parse(s:&str)->Option<Self>{Some(match s{"off"=>Self::Off,"gregorian"=>Self::Gregorian,"persian"=>Self::Persian,"islamic"=>Self::Islamic,"hebrew"=>Self::Hebrew,"chinese"=>Self::Chinese,"vietnamese"=>Self::Vietnamese,"korean"=>Self::Korean,_=>return None})}}
type Open=unsafe extern "C" fn(c_int,c_int,*const c_char,*const u16,c_int,*const u16,c_int,*mut c_int)->*mut c_void;
type Format=unsafe extern "C" fn(*const c_void,f64,*mut u16,c_int,*mut c_void,*mut c_int)->c_int;
type Close=unsafe extern "C" fn(*mut c_void);
extern "C"{fn dlopen(filename:*const c_char,flags:c_int)->*mut c_void;fn dlsym(handle:*mut c_void,symbol:*const c_char)->*mut c_void;fn dlclose(handle:*mut c_void)->c_int;}
struct Icu{handle:*mut c_void,open:Open,format:Format,close:Close}
impl Icu{
 fn load()->Option<Self>{
  for major in (60..=99).rev(){
   let name=CString::new(format!("libicui18n.so.{major}")).ok()?;
   let handle=unsafe{dlopen(name.as_ptr(),1)};if handle.is_null(){continue}
   let symbol=|name:&str|unsafe{dlsym(handle,CString::new(format!("{name}_{major}")).unwrap().as_ptr())};
   let a=symbol("udat_open");let b=symbol("udat_format");let c=symbol("udat_close");
   if a.is_null()||b.is_null()||c.is_null(){unsafe{dlclose(handle)};continue}
   // ICU C ABI: resolved above by versioned symbol, types match udat.h.
   return Some(Self{handle,open:unsafe{std::mem::transmute::<*mut c_void,Open>(a)},format:unsafe{std::mem::transmute::<*mut c_void,Format>(b)},close:unsafe{std::mem::transmute::<*mut c_void,Close>(c)}})
  }None
 }
 fn formatter(&self,which:Calendar)->Option<Formatter<'_>>{
  let locale=CString::new(calendars::locale(which,crate::i18n::tag())?).ok()?;
  let tz:Vec<u16>="UTC".encode_utf16().collect();
  let pattern:Vec<u16>=calendars::Day::pattern("d MMMM","d/M/y").encode_utf16().collect();
  let mut err=0;let fmt=unsafe{(self.open)(-2,-2,locale.as_ptr(),tz.as_ptr(),tz.len() as i32,pattern.as_ptr(),pattern.len() as i32,&mut err)};
  if err>0||fmt.is_null(){if !fmt.is_null(){unsafe{(self.close)(fmt)}};return None}
  Some(Formatter{icu:self,fmt})
 }
}
impl Drop for Icu{fn drop(&mut self){unsafe{dlclose(self.handle)};}}
struct Formatter<'a>{icu:&'a Icu,fmt:*mut c_void}
impl Formatter<'_>{
 fn day(&self,d:Date)->Option<calendars::Day>{
  let mut buf=[0u16;256];let mut err=0;
  let n=unsafe{(self.icu.format)(self.fmt,d.at(720) as f64*1000.0,buf.as_mut_ptr(),buf.len() as i32,std::ptr::null_mut(),&mut err)};
  if err>0||n<=0||n as usize>=buf.len(){return None}
  calendars::Day::read(&String::from_utf16(&buf[..n as usize]).ok()?)
 }
}
impl Drop for Formatter<'_>{fn drop(&mut self){unsafe{(self.icu.close)(self.fmt)}}}
fn week_arg(s:&str)->Option<usize>{match s{"0"=>Some(0),"1"=>Some(1),"2"=>Some(2),"3"=>Some(3),"4"=>Some(4),"5"=>Some(5),"6"=>Some(6),_=>None}}
pub fn grid(which:&str,day:&str)->String{grid_with_week(which,day,"0")}
pub fn grid_with_week(which:&str,day:&str,week:&str)->String{
 let unavailable=r#"{"available":false,"days":{}}"#.to_owned();
 let Some(week)=week_arg(week)else{return unavailable};
 let Some(which)=Calendar::parse(which)else{return unavailable};
 if which==Calendar::Off{return unavailable}
 let Some(day)=Date::parse(day).filter(|x|(1900..=2200).contains(&x.y))else{return unavailable};
 let lib=if which==Calendar::Vietnamese{None}else{Icu::load()};
 let fmt=lib.as_ref().and_then(|i|i.formatter(which));
 if which!=Calendar::Vietnamese&&fmt.is_none(){return unavailable}
 let first=Date::new(day.y,day.m,1).week_start(week);
 let rows=(0..42).filter_map(|n|{let d=first.add(n);let v=if which==Calendar::Vietnamese{calendars::vietnamese(d)}else{fmt.as_ref()?.day(d)?};Some(format!(r#"{}:{{"number":{},"full":{},"marked":{}}}"#,json::string(&d.key()),json::string(&v.number),json::string(&v.full),v.marked(which))) }).collect::<Vec<_>>();
 format!(r#"{{"available":{},"days":{{{}}}}}"#,!rows.is_empty(),rows.join(","))
}
#[cfg(test)]mod tests{
 use super::*;
 #[test]fn vietnamese_day(){let s=grid("vietnamese","2026-02-01");assert!(s.contains(r#""2026-02-17":{"number":"1","full":"1/1""#))}
 #[test]fn icu_known_if_available(){if let Some(i)=Icu::load(){let f=i.formatter(Calendar::Gregorian).unwrap();assert_eq!(f.day(Date::new(2026,12,30)).unwrap().number,"30");let f=i.formatter(Calendar::Persian).unwrap();assert_eq!(f.day(Date::new(2026,3,21)).unwrap().year,"1405")}}
}

// Primary month view: Gregorian Date remains the authoritative event/click key.
fn supported(d:Date)->bool{(1900..=2200).contains(&d.y)}
fn primary_json(which:Calendar,anchor:Date,delta:i64,week:usize,day:impl Fn(Date)->Option<calendars::Day>)->Option<String>{
 if week>6{return None}
 let number=|d:Date|day(d)?.number.parse::<i64>().ok().filter(|n|(1..=31).contains(n));
 // calendars::further preserves the selected alternative day when possible.
 let anchor=calendars::further(anchor,delta,&number)?;
 if !supported(anchor){return None}
 let(first,len)=calendars::month(anchor,&number)?;
 let end=first.add(len);
 let title_day=day(first)?;
 if title_day.title.is_empty()||title_day.year.is_empty(){return None}
 let title=format!("{} {}",title_day.title,title_day.year);
 // Neighbour month anchors are first days, allowing reversible month navigation.
 // Return null when navigation would run outside the permitted anchor range.
 let prev=calendars::month(first.add(-1),&number)?.0;
 let next=end;
 let nav=|d:Date|if supported(d){json::string(&d.key())}else{"null".into()};
 let grid_start=first.week_start(week);
 let mut rows=Vec::with_capacity(42);
 for i in 0..42{
  let d=grid_start.add(i);
  let v=day(d)?;
  let n=v.number.parse::<u8>().ok().filter(|n|(1..=31).contains(n))?;
  let current=d>=first&&d<end;
  if current&&i64::from(n)!=d.days()-first.days()+1{return None}
  rows.push(format!(r#"{{"date":{},"number":{},"full":{},"month":{},"year":{},"in_month":{},"marked":{},"selected":{}}}"#,
   json::string(&d.key()),json::string(&v.number),json::string(&v.full),json::string(&v.month),json::string(&v.year),current,v.marked(which),d==anchor));
 }
 Some(format!(r#"{{"available":true,"title":{},"anchor":{},"first":{},"last":{},"prev":{},"next":{},"grid_start":{},"month_length":{},"week_start":{week},"days":[{}]}}"#,
   json::string(&title),json::string(&anchor.key()),json::string(&first.key()),json::string(&end.add(-1).key()),nav(prev),nav(next),json::string(&grid_start.key()),len,rows.join(",")))
}
/// Supported primary calendars use ICU's civil-date conversion at UTC noon.
/// delta is exactly -1, 0 or 1. No geographic/religious observation claim is made.
pub fn primary(which:&str,anchor:&str,delta:&str)->String{primary_with_week(which,anchor,delta,"0")}
pub fn primary_with_week(which:&str,anchor:&str,delta:&str,week:&str)->String{
 let unavailable=|reason:&str|format!(r#"{{"available":false,"reason":{},"days":[]}}"#,json::string(reason));
 let Some(week)=week_arg(week)else{return unavailable("invalid_week_start")};
 let Some(which)=Calendar::parse(which).filter(|x|matches!(x,Calendar::Persian|Calendar::Islamic|Calendar::Hebrew))else{return unavailable("unsupported_calendar")};
 let Some(date)=Date::parse(anchor).filter(|d|supported(*d)&&d.key()==anchor)else{return unavailable("invalid_anchor")};
 let delta=match delta{"-1"=>-1,"0"=>0,"1"=>1,_=>return unavailable("invalid_delta")};
 let Some(lib)=Icu::load()else{return unavailable("icu_unavailable")};
 let Some(fmt)=lib.formatter(which)else{return unavailable("calendar_unavailable")};
 primary_json(which,date,delta,week,|d|fmt.day(d)).unwrap_or_else(||unavailable("date_out_of_range_or_conversion_failed"))
}
#[cfg(test)]mod primary_tests{
 use super::*;
 use crate::feeds::{parse,V};
 fn test_day(d:Date)->Option<calendars::Day>{
  let day=(d.days()-Date::new(2026,1,1).days()).rem_euclid(30)+1;
  let month=(d.days()-Date::new(2026,1,1).days()).div_euclid(30);
  Some(calendars::Day{number:day.to_string(),month:format!("Month {month}"),title:format!("Month {month}"),year:"999".into(),full:format!("{day} Month {month}"),digits:day.to_string()})
 }
 fn field<'a>(v:&'a V,k:&str)->&'a str{v.get(k).unwrap().str().unwrap()}
 fn check_grid(s:&str)->V{
  let v=parse(s).unwrap();assert_eq!(v.get("available").unwrap().boolean(),Some(true));
  let rows=v.get("days").unwrap().arr().unwrap();assert_eq!(rows.len(),42);
  let start=Date::parse(field(&v,"grid_start")).unwrap();assert_eq!(start.weekday(),v.get("week_start").unwrap().num().unwrap() as usize);
  let first=Date::parse(field(&v,"first")).unwrap();let last=Date::parse(field(&v,"last")).unwrap();
  for (i,r) in rows.iter().enumerate(){let d=start.add(i as i64);assert_eq!(field(r,"date"),d.key());assert_eq!(r.get("in_month").unwrap().boolean(),Some((first..=last).contains(&d)));}
  assert_eq!(rows.iter().filter(|r|r.get("selected").unwrap().boolean()==Some(true)).count(),1);
  assert_eq!(rows.iter().filter(|r|r.get("in_month").unwrap().boolean()==Some(true)).count() as f64,v.get("month_length").unwrap().num().unwrap());
  v
 }
 #[test]fn week_layouts_and_legacy(){
  let anchor=Date::new(2026,1,1);
  for week in 0..=6{
   let v=check_grid(&primary_json(Calendar::Persian,anchor,0,week,test_day).unwrap());
   assert_eq!(field(&v,"first"),"2026-01-01");assert_eq!(field(&v,"grid_start"),Date::new(2026,1,1).week_start(week).key());
   assert_eq!(field(&v,"anchor"),"2026-01-01");
   let prev=check_grid(&primary_json(Calendar::Persian,anchor,-1,week,test_day).unwrap());
   assert_eq!(field(&prev,"first"),"2025-12-02");
   let secondary=parse(&grid_with_week("vietnamese","2026-01-01",&week.to_string())).unwrap();
   let day=Date::new(2026,1,1).week_start(week);
   let V::Obj(days)=secondary.get("days").unwrap()else{panic!("days")};
   assert_eq!(days.len(),42);assert!(days.contains_key(&day.key()));assert!(days.contains_key(&day.add(41).key()));
  }
  assert_eq!(grid("vietnamese","2026-01-01"),grid_with_week("vietnamese","2026-01-01","0"));
  assert_eq!(primary("persian","2026-03-21","0"),primary_with_week("persian","2026-03-21","0","0"));
  for bad in ["-1","7","06","auto","NaN",""]{assert!(grid_with_week("vietnamese","2026-01-01",bad).contains(r#""available":false"#));assert!(primary_with_week("persian","2026-03-21","0",bad).contains("invalid_week_start"));}
 }
 #[test]fn synthetic_grid_navigation(){
  let a=Date::new(2026,1,30);
  let v=check_grid(&primary_json(Calendar::Persian,a,1,0,test_day).unwrap());
  assert_eq!(field(&v,"first"),"2026-01-31");assert_eq!(field(&v,"anchor"),"2026-03-01");
  assert_eq!(field(&v,"prev"),"2026-01-01");assert_eq!(field(&v,"next"),"2026-03-02");
  let v=check_grid(&primary_json(Calendar::Persian,a,-1,0,test_day).unwrap());assert_eq!(field(&v,"first"),"2025-12-02");
 }
 #[test]fn clamps_short_month_and_bounds(){
  let epoch=Date::new(2026,1,1);
  let varied=|d:Date|{let x=(d.days()-epoch.days()).rem_euclid(59);let n=if x<30{x+1}else{x-29};Some(calendars::Day{number:n.to_string(),month:"M".into(),title:"M".into(),year:"Y".into(),full:n.to_string(),digits:n.to_string()})};
  let v=check_grid(&primary_json(Calendar::Hebrew,epoch.add(29),1,0,varied).unwrap());
  assert_eq!(field(&v,"anchor"),epoch.add(58).key());
  assert_eq!(v.get("month_length").unwrap().num(),Some(29.0));
  assert!(primary_json(Calendar::Hebrew,Date::new(1900,1,1),-1,0,varied).is_none());
  assert!(primary_json(Calendar::Hebrew,Date::new(2200,12,31),1,0,varied).is_none());
 }
 #[test]fn strict_input(){for (c,d,n) in [("off","2026-01-01","0"),("persian","2026-02-30","0"),("persian","2026-02-01junk","0"),("hebrew","1899-01-01","0"),("islamic","2026-01-01","2")]{assert!(primary(c,d,n).contains(r#""available":false"#));}}
 #[test]fn icu_primary_if_available(){
  if Icu::load().is_none(){eprintln!("ICU unavailable: skipped real calendar conversion");return}
  for (which,anchor) in [("persian","2026-03-21"),("islamic","2024-04-10"),("hebrew","2024-03-11")]{
   let v=check_grid(&primary(which,anchor,"0"));
   let first=field(&v,"first").to_owned();let next=field(&v,"next").to_owned();
   let w=check_grid(&primary(which,&next,"0"));assert_eq!(field(&w,"first"),next);
   assert_eq!(field(&w,"prev"),first);
   let z=check_grid(&primary(which,&first,"1"));assert_eq!(field(&z,"first"),next);
   let back=check_grid(&primary(which,&next,"-1"));assert_eq!(field(&back,"first"),first);
  }
  for (which,anchor) in [("persian","2026-03-21"),("islamic","2024-04-10"),("hebrew","2024-03-11")]{
   let base=check_grid(&primary(which,anchor,"0"));
   for week in ["5","6"]{
    let v=check_grid(&primary_with_week(which,anchor,"0",week));
    for fieldname in ["first","last","anchor","title","prev","next"]{assert_eq!(field(&v,fieldname),field(&base,fieldname))}
   }
  }
  let p=check_grid(&primary("persian","2026-03-21","0"));assert_eq!(field(&p,"first"),"2026-03-21");assert!(field(&p,"title").contains("1405"));
  let h=check_grid(&primary("hebrew","2024-03-11","0"));assert_eq!(field(&h,"first"),"2024-03-11");assert_eq!(field(&h,"prev"),"2024-02-10");
 }
}
