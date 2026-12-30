// SPDX-License-Identifier: GPL-3.0-or-later
//! Optional Linux process counters, sampled only while the task list is requested.
//! No descriptor paths, client labels, command lines or environment contents are read.
use std::{collections::{BTreeMap,BTreeSet}, fs,io::Read,os::unix::fs::{FileTypeExt,MetadataExt,OpenOptionsExt},path::Path,time::Instant};
#[derive(Clone,Debug,Eq,PartialEq,Ord,PartialOrd)]
struct ClientKey(String,String,u64);
#[derive(Clone,Debug)]
struct Engine{ns:u64,cap:u64}
#[derive(Clone,Debug)]
struct Client{engines:BTreeMap<String,Engine>}
#[derive(Clone,Debug)]
pub struct Sample{at:Instant,io:Option<(u64,u64)>,clients:BTreeMap<ClientKey,Client>}
fn read_small(path:&Path,max:u64)->Option<String>{
    let mut f=fs::OpenOptions::new().read(true).custom_flags(0x20000|0x800).open(path).ok()?;
    if !f.metadata().ok()?.is_file(){return None}let mut s=String::new();f.by_ref().take(max+1).read_to_string(&mut s).ok()?; (s.len() as u64<=max).then_some(s)
}
fn io_fields(s:&str)->Option<(u64,u64)>{
    fn one(s:&str,key:&str)->Option<u64>{let mut a=s.lines().filter_map(|l|l.strip_prefix(key));let v=a.next()?.trim().parse().ok()?;a.next().is_none().then_some(v)}
    Some((one(s,"read_bytes:")?,one(s,"write_bytes:")?))
}
fn token(s:&str)->bool{!s.is_empty()&&s.len()<=64&&s.bytes().all(|c|c.is_ascii_alphanumeric()||b"-_.:".contains(&c))}
fn drm(s:&str)->Option<(ClientKey,Client)>{
    let mut fields=BTreeMap::new();
    for (k,v) in s.lines().filter_map(|l|l.split_once(':')){
        if k=="drm-driver"||k=="drm-pdev"||k=="drm-client-id"||k.starts_with("drm-engine-"){
            if fields.insert(k,v.trim()).is_some(){return None}
        }
    }
    let driver=*fields.get("drm-driver")?;let dev=fields.get("drm-pdev").copied().unwrap_or("");
    if !token(driver)||(!dev.is_empty()&&!token(dev)){return None}
    let id=fields.get("drm-client-id")?.parse().ok()?;let mut engines=BTreeMap::new();
    for (&k,&v) in &fields{
        let Some(name)=k.strip_prefix("drm-engine-") else{continue};
        if name.starts_with("capacity-"){continue}
        if !token(name){return None}
        let mut words=v.split_whitespace();let ns=words.next()?.parse().ok()?;
        if words.next()!=Some("ns")||words.next().is_some(){return None}
        let cap=match fields.get(format!("drm-engine-capacity-{name}").as_str()){Some(c)=>c.parse::<u64>().ok().filter(|x|*x>0&&*x<=1024)?,None=>1};
        engines.insert(name.into(),Engine{ns,cap});
    }
    // Record ID even if engine counters are absent, allowing shared-client detection.
    Some((ClientKey(driver.into(),dev.into(),id),Client{engines}))
}
fn drm_device(meta:&fs::Metadata)->Option<(u64,u64,u64)>{
    // Linux DRM character-device major 226. Only metadata; never open a device or read a file symlink target.
    let r=meta.rdev();let major=(r>>8&0xfff)|(r>>32&0xfffff000);
    (meta.file_type().is_char_device()&&major==226).then_some((meta.dev(),meta.ino(),r))
}
fn clients(dir:&Path,budget:&mut usize,deadline:Instant)->BTreeMap<ClientKey,Client>{
    let mut out=BTreeMap::<ClientKey,Client>::new();let Ok(entries)=fs::read_dir(dir.join("fd")) else{return out};
    for (n,entry) in entries.enumerate(){
        if n>=512||*budget==0||Instant::now()>=deadline{return BTreeMap::new()}*budget-=1;
        let Ok(e)=entry else{return BTreeMap::new()};let name=e.file_name();
        if name.to_str().and_then(|s|s.parse::<u32>().ok()).is_none(){continue}
        let Some(before)=fs::metadata(e.path()).ok().and_then(|m|drm_device(&m)) else{continue};
        let Some(s)=read_small(&dir.join("fdinfo").join(name),65536) else{continue};
        if fs::metadata(e.path()).ok().and_then(|m|drm_device(&m))!=Some(before){continue}
        let Some((key,value))=drm(&s) else{continue};
        // Duplicate descriptors share the same kernel client; retain max observed counter, never add.
        if let Some(old)=out.get_mut(&key){for (k,v) in value.engines{let prior=old.engines.entry(k).or_insert(v.clone());if prior.cap==v.cap{prior.ns=prior.ns.max(v.ns)}else{prior.cap=0}}}else{out.insert(key,value);}
    }
    out
}
pub fn sample(dir:&Path,budget:&mut usize,deadline:Instant)->Sample{
    let io=read_small(&dir.join("io"),4096).as_deref().and_then(io_fields);
    let at=Instant::now();let clients=clients(dir,budget,deadline);Sample{at,io,clients}
}
fn shared(samples:&BTreeMap<u32,Sample>)->BTreeSet<ClientKey>{
    let mut seen=BTreeSet::new();let mut reused=BTreeSet::new();
    for sample in samples.values(){for key in sample.clients.keys(){if !seen.insert(key.clone()){reused.insert(key.clone());}}}reused
}
pub fn rates(a:&BTreeMap<u32,Sample>,b:&BTreeMap<u32,Sample>)->BTreeMap<u32,(Option<f64>,Option<f64>,Option<f64>)>{
    let mut excluded=shared(a);excluded.extend(shared(b));
    b.iter().map(|(pid,now)|{
        let Some(old)=a.get(pid) else{return (*pid,(None,None,None))};
        let elapsed=now.at.saturating_duration_since(old.at).as_secs_f64();
        if elapsed<=0.0{return (*pid,(None,None,None))}
        let delta=|x:u64,y:u64| y.checked_sub(x).map(|d|d as f64/elapsed);
        let (rd,wr)=old.io.zip(now.io).map(|((r1,w1),(r2,w2))|(delta(r1,r2),delta(w1,w2))).unwrap_or((None,None));
        let mut gpu:Option<f64>=None;
        for (key,current) in &now.clients{
            if excluded.contains(key){continue}let Some(previous)=old.clients.get(key) else{continue};
            for (engine,cur) in &current.engines{
                let Some(prev)=previous.engines.get(engine) else{continue};if cur.cap==0||cur.cap!=prev.cap{continue}
                let Some(rate)=delta(prev.ns,cur.ns) else{continue};let pct=rate/(cur.cap as f64*1e7);
                // Reject impossible samples instead of clamping a discontinuous/batched counter.
                if (0.0..=100.0).contains(&pct){gpu=Some(gpu.map_or(pct,|x|x.max(pct)));}
            }
        }
        (*pid,(rd,wr,gpu))
    }).collect()
}
#[cfg(test)]
mod tests{
    use super::*;use std::time::Duration;
    fn info(id:u64,ns:u64)->String{format!("drm-driver:\tfixture\ndrm-pdev:\t0000:01:00.0\ndrm-client-id:\t{id}\ndrm-engine-render:\t{ns} ns\ndrm-engine-capacity-render:\t2\nDRM-private: never exposed\n")}
    fn fixture(at:Instant,id:u64,ns:u64,io:(u64,u64))->Sample{let (k,v)=drm(&info(id,ns)).unwrap();Sample{at,io:Some(io),clients:BTreeMap::from([(k,v)])}}
    #[test]fn kernel_fields_only(){assert_eq!(io_fields("rchar: 2000\nread_bytes: 20\nwrite_bytes: 42\n"),Some((20,42)));assert!(io_fields("read_bytes: 20\nread_bytes: 40\nwrite_bytes: 42").is_none());assert!(drm(&info(1,2).replace("2 ns","2 ms")).is_none());assert!(drm(&info(1,2).replace("render:\t2\n","render:\t0\n")).is_none());}
    #[test]fn rates_respect_capacity_rollbacks_and_shared(){let a=Instant::now();let b=a+Duration::from_secs(1);let x=fixture(a,10,1_000_000_000,(10,20));let y=fixture(b,10,2_000_000_000,(1010,2020));let r=rates(&BTreeMap::from([(1,x.clone())]),&BTreeMap::from([(1,y.clone())]));assert_eq!(r[&1],(Some(1000.),Some(2000.),Some(50.)));let dup=rates(&BTreeMap::from([(1,x.clone()),(2,x.clone())]),&BTreeMap::from([(1,y.clone()),(2,y.clone())]));assert_eq!(dup[&1].2,None);let rollback=fixture(b,10,3,(1,1));assert_eq!(rates(&BTreeMap::from([(1,x)]),&BTreeMap::from([(1,rollback)]))[&1],(None,None,None));assert_eq!(rates(&BTreeMap::new(),&BTreeMap::from([(1,y)]))[&1],(None,None,None));}
    #[test]fn only_character_drm_fd_and_bounded_input(){
        use std::os::unix::fs::symlink;
        let dir=std::env::temp_dir().join(format!("smooth-resource-fixture-{}-{}",std::process::id(),std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).unwrap().as_nanos()));
        fs::create_dir_all(dir.join("fd")).unwrap();fs::create_dir_all(dir.join("fdinfo")).unwrap();
        fs::write(dir.join("io"),"read_bytes: 10\nwrite_bytes: 20\n").unwrap();
        fs::write(dir.join("regular"),"synthetic-private-fixture-contents").unwrap();
        symlink(dir.join("regular"),dir.join("fd/1")).unwrap();
        fs::write(dir.join("fdinfo/1"),info(7,8)).unwrap();
        let a=sample(&dir,&mut 10,Instant::now()+Duration::from_secs(1));assert_eq!(a.io,Some((10,20)));assert!(a.clients.is_empty());
        let a=sample(&dir,&mut 0,Instant::now()+Duration::from_secs(1));assert!(a.clients.is_empty());
        fs::remove_dir_all(dir).unwrap();
    }
}
