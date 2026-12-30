// SPDX-License-Identifier: GPL-3.0-only
// Output-monitor visualizer only. No microphone fallback, no files, no audio returned.
use crate::json;
use std::process::{Command,Stdio};
fn monitor(sink:&str, sources:&str)->Option<String>{
 let sink=sink.trim();if sink.is_empty()||sink.len()>256||!sink.bytes().all(|c|c.is_ascii_alphanumeric()||b"._-".contains(&c))||sink.ends_with(".monitor"){return None}
 let name=format!("{sink}.monitor");
 sources.lines().any(|line|line.split_whitespace().nth(1)==Some(name.as_str())).then_some(name)
}
fn command(program:&str,args:&[&str])->Option<String>{
 let out=Command::new("timeout").args(["0.7s",program]).args(args).stdin(Stdio::null()).stderr(Stdio::null()).output().ok()?;
 (out.status.success()&&out.stdout.len()<128*1024).then(||String::from_utf8_lossy(&out.stdout).into_owned())
}
fn spectrum(samples:&[i16])->Vec<f64>{
 if samples.len()<64{return vec![0.0;8]}
 let n=samples.len().min(2048);
 [80.0f64,130.,220.,440.,700.,1100.,1750.,2800.].iter().map(|f|{
  let w=2.0*std::f64::consts::PI*f/8000.0;
  let coef=2.0*w.cos();
  let(mut p,mut q)=(0.0,0.0);
  for(i,s)in samples.iter().take(n).enumerate(){
    let x=f64::from(*s)/32768.0*(0.5-0.5*(2.0*std::f64::consts::PI*i as f64/(n-1)as f64).cos());
    let z=x+coef*p-q;q=p;p=z;
  }
  let amp=((p*p+q*q-coef*p*q).max(0.0)).sqrt()*4.0/n as f64;
  (amp.sqrt()*130.0).clamp(0.0,100.0)
 }).collect()
}
pub fn sample()->String{
 let unavailable=r#"{"available":false,"bands":[]}"#.to_owned();
 let Some(sink)=command("pactl",&["get-default-sink"])else{return unavailable};
 let Some(src)=command("pactl",&["list","sources","short"])else{return unavailable};
 let Some(device)=monitor(&sink,&src)else{return unavailable};
 let Ok(out)=Command::new("timeout").args(["--kill-after=0.1s","0.20s","parec","--raw","--format=s16le","--rate=8000","--channels=1","--latency-msec=20","--device"]).arg(device).stdin(Stdio::null()).stderr(Stdio::null()).output()else{return unavailable};
 if out.stdout.len()<128||out.stdout.len()>32768{return unavailable}
 let samples:Vec<_>=out.stdout.chunks_exact(2).map(|p|i16::from_le_bytes([p[0],p[1]])).collect();
 let bands=spectrum(&samples);
 format!(r#"{{"available":true,"bands":[{}]}}"#,bands.into_iter().map(|v|json::percent(Some(v))).collect::<Vec<_>>().join(","))
}
#[cfg(test)]mod tests{
 use super::*;
 #[test]fn never_mic(){assert_eq!(monitor("sink","1 sink.monitor driver\n2 mic driver").as_deref(),Some("sink.monitor"));assert!(monitor("sink","1 mic driver").is_none());assert!(monitor("sink.monitor","1 sink.monitor driver").is_none());assert!(monitor("a;rm","").is_none());}
 #[test]fn synthetic_signal(){let samples=(0..1600).map(|i|(12000.0*(2.0*std::f64::consts::PI*440.0*i as f64/8000.0).sin())as i16).collect::<Vec<_>>();let bands=spectrum(&samples);assert_eq!(bands.len(),8);assert_eq!(bands.iter().enumerate().max_by(|a,b|a.1.total_cmp(b.1)).unwrap().0,3);assert!(spectrum(&vec![0;100]).iter().all(|v|*v==0.0))}
}
