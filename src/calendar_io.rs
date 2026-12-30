// SPDX-License-Identifier: GPL-3.0-only
// Adapter only: explicitly selected local file; never retrieves URLs.
use crate::{apps,date::{Date,DAY},ics,json};
use std::path::Path;
use std::fs;
use std::ffi::{c_int,c_long,c_char};
#[repr(C)] struct Tm {sec:c_int,min:c_int,hour:c_int,mday:c_int,mon:c_int,year:c_int,wday:c_int,yday:c_int,isdst:c_int,gmtoff:c_long,zone:*const c_char}
extern "C" { fn localtime_r(t:*const c_long, result:*mut Tm)->*mut Tm; }
fn local_seconds(t:i64)->i64 {
    // Linux x86_64 glibc/musl time_t is a long. localtime_r applies system DST.
    let value=t as c_long; if value as i64 != t {return t}
    let mut result=std::mem::MaybeUninit::<Tm>::uninit();
    let ptr=unsafe{localtime_r(&value,result.as_mut_ptr())};
    if ptr.is_null(){return t}
    t.saturating_add(unsafe{result.assume_init()}.gmtoff as i64)
}
fn local_selection(path:&Path)->bool{
    path.is_absolute()&&path.extension().and_then(|v|v.to_str()).is_some_and(|s|s.eq_ignore_ascii_case("ics"))
        &&fs::symlink_metadata(path).is_ok_and(|md|md.is_file()&&md.len()>0&&md.len()<=8*1024*1024)
}
fn stamp(value:i64)->String{
    let day=Date::of(value);let mins=date_minutes(value);
    format!("{}T{:02}:{:02}:{:02}",day.key(),mins/60,mins%60,value.rem_euclid(60))
}
fn date_minutes(t:i64)->i64{t.rem_euclid(DAY)/60}
pub(crate) fn parse_events(text:&str,from:Date,to:Date)->Vec<ics::Event>{ics::events(text,from,to,&local_seconds)}
pub(crate) fn event_json(ev:&ics::Event,source:Option<&str>)->String{
 let extra=source.map(|s|format!(r#","source":{}"#,json::string(s))).unwrap_or_default();
 format!(r#"{{"title":{},"place":{},"start":{},"end":{},"all_day":{},"link":{},"identity":{}{}}}"#,json::string(&ev.title),json::string(&ev.place),json::string(&stamp(ev.start)),json::string(&stamp(ev.end)),ev.all_day,ev.link.as_deref().map(json::string).unwrap_or("null".into()),json::string(&ev.identity),extra)
}
pub fn list(token:&str,from:&str,to:&str)->String{
    let unavailable=r#"{"available":false,"events":[]}"#.to_owned();
    let Some(s)=apps::unhex(token)else{return unavailable};
    let Some(from)=Date::parse(from).filter(|x|(1900..=2200).contains(&x.y))else{return unavailable};
    let Some(to)=Date::parse(to).filter(|x|(1900..=2200).contains(&x.y))else{return unavailable};
    if to.days()-from.days()>93||to<=from||!local_selection(Path::new(&s)){return unavailable;}
    let Some(file)=ics::read_file(Path::new(&s),8*1024*1024)else{return unavailable};
    if !file.lines().any(|l|l.trim().eq_ignore_ascii_case("BEGIN:VCALENDAR")){return unavailable}
    let events=parse_events(&file,from,to);
    let total=events.len();
    let data=events.iter().take(500).map(|ev|event_json(ev,None)).collect::<Vec<_>>().join(",");
    format!(r#"{{"available":true,"total":{total},"events":[{data}]}}"#)
}
#[cfg(test)]mod tests{
 use super::*;
 #[test]fn local_date_format(){assert_eq!(stamp(Date::new(2026,12,30).at(930)),"2026-12-30T15:30:00");}
 #[test]fn unsafe_inputs(){assert!(!local_selection(Path::new("x.ics")));assert!(!local_selection(Path::new("/etc/passwd")));assert!(list("","2026-12-30","2027-12-31").contains("false"));}
}
