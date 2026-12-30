// SPDX-License-Identifier: GPL-3.0-only
//! Explicit provider-neutral balance summary; never reads any path or provider.
use crate::{feeds::V,json};
pub fn render(v:&V)->Option<String>{
 let b=v.get("balance")?;
 let (amount,unit)=match b{
  V::Obj(_)=>(b.get("amount")?,b.get("currency")?.str()?),
  _=>(b,v.get("currency")?.str()?),
 };
 let amount=amount.num().or_else(||amount.str().filter(|s|s.len()<=24&&s.bytes().all(|c|c.is_ascii_digit()||matches!(c,b'.'|b'-'|b'+')))?.parse().ok()).filter(|x|x.is_finite()&&x.abs()<1e10)?;
 let currency=if unit.len()==3&&unit.bytes().all(|b|b.is_ascii_alphabetic()){unit.to_ascii_uppercase()}else if matches!(unit,"credits"|"tokens"){unit.to_owned()}else{return None};
 Some(format!(r#"{{"amount":{amount:.8},"currency":{}}}"#,json::string(&currency)))
}
#[cfg(test)]mod tests{use super::*;use crate::feeds::parse;
 #[test]fn explicit_balance_only(){
  for (input,expected) in [
   (r#"{"balance":"12.40","currency":"usd","secret":"DO_NOT_RETURN"}"#,Some("12.40000000")),
   (r#"{"balance":{"amount":-3,"currency":"EUR"}}"#,Some("-3.00000000")),
   (r#"{"balance":0,"currency":"credits"}"#,Some("0.00000000")),
   (r#"{"balance":"NaN","currency":"USD"}"#,None),
   (r#"{"balance":1e300,"currency":"USD"}"#,None),
   (r#"{"balance":1,"currency":"private token abc"}"#,None),
   (r#"{"balance":{"currency":"USD"}}"#,None)]{
    let got=render(&parse(input).unwrap());assert_eq!(got.is_some(),expected.is_some());
    if let Some(e)=expected{assert!(got.as_ref().unwrap().contains(e));assert!(!got.unwrap().contains("DO_NOT_RETURN"))}
  }
 }
 #[test]fn selected_export_paths_only(){
  use std::{fs,time::{SystemTime,UNIX_EPOCH}};
  let dir=std::env::temp_dir().join(format!("smooth-quota-balance-{}-{}",std::process::id(),SystemTime::now().duration_since(UNIX_EPOCH).unwrap().as_nanos()));fs::create_dir(&dir).unwrap();
  let export=dir.join("summary.json");let cfg=dir.join("config.json");
  fs::write(&export,r#"{"schema":"smooth-ai-limits-v1","balance":{"amount":"12.40","currency":"USD"},"secret":"DO_NOT_RETURN"}"#).unwrap();
  let path=json::string(export.to_str().unwrap());
  fs::write(&cfg,format!(r#"{{"enabled":true,"accounts":[{{"provider":"other","account_label":"Fixture","limits_format":"smooth_summary_v1","limits_export":{path}}}]}}"#)).unwrap();
  let out=crate::ai_status::sample(&cfg);assert!(out.contains(r#""limits_available":true"#));assert!(out.contains("12.40000000"));assert!(!out.contains("DO_NOT_RETURN")&&!out.contains(export.to_str().unwrap()));
  fs::write(&cfg,format!(r#"{{"enabled":true,"providers":[{{"provider":"other","summary":{path}}}]}}"#)).unwrap();
  let out=crate::quotas::sample(&cfg);assert!(out.contains("12.40000000"));assert!(!out.contains("DO_NOT_RETURN"));
  fs::write(&cfg,format!(r#"{{"enabled":false,"providers":[{{"provider":"other","summary":{path}}}]}}"#)).unwrap();assert!(!crate::quotas::sample(&cfg).contains("12.40000000"));
  fs::remove_dir_all(dir).unwrap();
 }

}
