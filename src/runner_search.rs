// SPDX-License-Identifier: GPL-3.0-only
//! Explicit user-selected single-runner handoff. No command execution or indexing.
use std::process::{Command,Stdio};
fn runner(scope:&str)->Option<&'static str>{match scope{"settings"=>Some("krunner_systemsettings"),"files"=>Some("baloosearch"),_=>None}}
fn arguments(scope:&str,query:&str)->Option<Vec<String>>{
 let runner=runner(scope)?;
 if query.trim()!=query || !(3..=200).contains(&query.chars().count()) || query.chars().any(|c|c.is_control()) {return None}
 Some(["--user","--timeout=3s","--","call","org.kde.krunner","/App","org.kde.krunner.App","querySingleRunner","ss",runner,query].into_iter().map(str::to_owned).collect())
}
pub fn handoff(scope:&str,query:&str)->bool{
 let Some(args)=arguments(scope,query)else{return false};
 Command::new("busctl").args(args).stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::null()).status().map(|s|s.success()).unwrap_or(false)
}
#[cfg(test)]mod tests{use super::*;
 #[test]fn scope_literal_query(){
  let q="--test ; $(ignored) ' quotes";
  let a=arguments("files",q).unwrap();assert_eq!(a[2],"--");assert_eq!(a[9],"baloosearch");assert_eq!(a[10],q);assert_eq!(a.len(),11);
  assert_eq!(arguments("settings","display").unwrap()[9],"krunner_systemsettings");
  assert!(arguments("krunner_shell","echo test").is_none());assert!(arguments("files","ab").is_none());assert!(arguments("files","a\nb").is_none());assert!(arguments("files",&"a".repeat(201)).is_none());
 }
}
