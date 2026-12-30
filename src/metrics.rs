// SPDX-License-Identifier: GPL-3.0-or-later
use crate::json;
use std::{collections::BTreeMap, fs, path::{Path,PathBuf}, thread, time::{Duration,Instant}};

#[derive(Clone,Copy,Debug)] struct Cpu { total:u64, idle:u64 }
fn cpu(text:&str)->Option<Cpu>{
    let mut line=text.lines().next()?.split_whitespace();
    if line.next()? != "cpu" {return None;}
    let v:Vec<u64>=line.take(8).map(str::parse).collect::<Result<_,_>>().ok()?;
    if v.len()<4 {return None;}
    Some(Cpu{total:v.iter().sum(),idle:v[3]+v.get(4).copied().unwrap_or(0)})
}
fn cpu_delta(a:Cpu,b:Cpu)->Option<f64>{
    let total=b.total.checked_sub(a.total)?;
    let idle=b.idle.checked_sub(a.idle)?;
    if total==0 || idle>total {return None;}
    Some(100.0*(total-idle) as f64/total as f64)
}
fn mem(text:&str)->Option<(u64,u64)>{
    let vals:BTreeMap<_,_>=text.lines().filter_map(|s| {
        let (key,rest)=s.split_once(':')?;
        Some((key,rest.split_whitespace().next()?.parse::<u64>().ok()?))
    }).collect();
    let total=*vals.get("MemTotal")?;
    let avail=(*vals.get("MemAvailable")?).min(total);
    (total>0).then_some((total, total-avail))
}
type Net=BTreeMap<String,(u64,u64)>;
fn safe_name(s:&str)->bool{
    !s.is_empty() && s.len()<=128 && s.bytes().all(|c|c.is_ascii_alphanumeric()||matches!(c,b'_'|b'-'|b'.'|b'@'))
    && s!="." && s!=".."
}
fn network_all(text:&str)->Net{
    text.lines().filter_map(|s| {
        let (iface,stats)=s.split_once(':')?;
        let iface=iface.trim();
        if !safe_name(iface){return None}
        let v:Vec<u64>=stats.split_whitespace().map(str::parse).collect::<Result<_,_>>().ok()?;
        if v.len()<16 {return None;}
        Some((iface.to_owned(),(v[0],v[8])))
    }).collect()
}
fn default_nic(name:&str)->bool{
    name.starts_with("en")||name.starts_with("eth")||name.starts_with("wl")||name.starts_with("ww")
}
fn network(text:&str)->Net{network_all(text).into_iter().filter(|(name,_)|default_nic(name)).collect()}
fn default_disk(name:&str)->bool{
    (name.starts_with("sd")&&name.len()>2&&name[2..].bytes().all(|c|c.is_ascii_alphabetic()))
    ||(name.starts_with("vd")&&name.len()>2&&name[2..].bytes().all(|c|c.is_ascii_alphabetic()))
    ||(name.starts_with("nvme")&&!name[4..].contains('p'))
    ||(name.starts_with("mmcblk")&&!name[6..].contains('p')&&!name.contains("boot"))
}
fn diskstats_all(text:&str)->Net{
    text.lines().filter_map(|line|{
        let v:Vec<_>=line.split_whitespace().collect();let name=*v.get(2)?;
        if !safe_name(name)||v.len()<11{return None}
        // Linux diskstats sector counters always express 512-byte sectors.
        let read=v[5].parse::<u64>().ok()?.checked_mul(512)?;
        let written=v[9].parse::<u64>().ok()?.checked_mul(512)?;
        Some((name.into(),(read,written)))
    }).collect()
}
fn diskstats(text:&str)->Net{diskstats_all(text).into_iter().filter(|(name,_)|default_disk(name)).collect()}
fn rates(a:&Net,b:&Net,seconds:f64)->Option<(f64,f64)>{
    if seconds<=0.0 || !seconds.is_finite(){return None;}
    let (mut rx,mut tx,mut count)=(0u64,0u64,0u32);
    for(name,(r2,t2))in b{
        if let Some((r1,t1))=a.get(name){
            if let(Some(r),Some(t))=(r2.checked_sub(*r1),t2.checked_sub(*t1)){
                rx=rx.saturating_add(r);tx=tx.saturating_add(t);count+=1;
            }
        }
    }
    (count>0).then_some((rx as f64/seconds,tx as f64/seconds))
}
fn read(path:impl AsRef<Path>)->Option<String>{fs::read_to_string(path).ok()}
fn number(path:impl AsRef<Path>)->Option<f64>{read(path)?.trim().parse::<f64>().ok().filter(|v|v.is_finite())}
fn nonnegative(path:impl AsRef<Path>)->Option<f64>{number(path).filter(|v|*v>=0.0)}
fn text(path:impl AsRef<Path>)->Option<String>{
    let s=read(path)?; let s=s.trim();
    (!s.is_empty()&&s.len()<=256&&!s.chars().any(|c|c.is_control())).then(||s.to_owned())
}
fn jtext(s:Option<&str>)->String{s.map(json::string).unwrap_or_else(||"null".into())}
fn jarray<T>(v:Option<&[T]>,format:impl Fn(&T)->String)->String{
    match v {None=>"null".into(),Some(v)=>format!("[{}]",v.iter().map(format).collect::<Vec<_>>().join(","))}
}
fn dirs(path:&Path)->Option<Vec<(String,PathBuf)>>{
    let mut v=Vec::new();
    for entry in fs::read_dir(path).ok()?{
        let entry=entry.ok()?;
        let name=entry.file_name().to_string_lossy().to_string();
        if safe_name(&name){v.push((name,entry.path()));}
    }
    v.sort_by(|a,b|a.0.cmp(&b.0));Some(v)
}
fn uptime(text:&str)->Option<f64>{
    text.split_whitespace().next()?.parse::<f64>().ok().filter(|v|v.is_finite()&&*v>=0.0)
}
#[derive(Debug)]struct DeviceRate {
    name:String,first:Option<f64>,second:Option<f64>,aggregate:bool,
    kind:Option<&'static str>,state:Option<String>,
}
fn device_rates(a:Option<&Net>,b:&Net,seconds:f64,
    eligible:impl Fn(&str)->bool,kind:impl Fn(&str)->Option<&'static str>,
    state:impl Fn(&str)->Option<String>)->Vec<DeviceRate>{
    b.iter().map(|(name,(v1,v2))|{
        let delta=a.and_then(|m|m.get(name)).filter(|_|seconds.is_finite()&&seconds>0.0);
        let first=delta.and_then(|(old,_)|v1.checked_sub(*old)).map(|d|d as f64/seconds);
        let second=delta.and_then(|(_,old)|v2.checked_sub(*old)).map(|d|d as f64/seconds);
        DeviceRate{name:name.clone(),first,second,aggregate:eligible(name),kind:kind(name),state:state(name)}
    }).collect()
}
impl DeviceRate{
    fn to_json(&self,a:&str,b:&str)->String{
        format!("{{\"id\":{},\"{}\":{},\"{}\":{},\"included_in_aggregate\":{},\"kind\":{},\"state\":{}}}",
          json::string(&self.name),a,json::number(self.first),b,json::number(self.second),
          self.aggregate,jtext(self.kind),jtext(self.state.as_deref()))
    }
}
#[derive(Debug)]struct Battery {
    id:String,capacity:Option<f64>,status:Option<String>,
    seconds:Option<f64>,time_direction:Option<&'static str>,time_estimated:Option<bool>,
}
fn remaining_seconds(now:Option<f64>,full:Option<f64>,rate:Option<f64>,charging:bool)->Option<f64>{
    let now=now?;let rate=rate?.abs();if !now.is_finite()||!rate.is_finite()||now<0.0||rate<=0.0{return None}
    let amount=if charging{let full=full?;if full<now{return None}full-now}else{now};
    let sec=amount/rate*3600.0;
    (sec.is_finite()&&sec>=0.0).then_some(sec)
}
fn batteries(root:&Path)->Option<Vec<Battery>>{
    Some(dirs(&root.join("class/power_supply"))?.into_iter().filter_map(|(id,p)|{
        if text(p.join("type")).as_deref()!=Some("Battery"){return None}
        // An explicitly absent removable battery is not a real battery.
        if number(p.join("present"))==Some(0.0){return None}
        let capacity=number(p.join("capacity")).filter(|v|(0.0..=100.0).contains(v));
        let status=text(p.join("status")).filter(|s|matches!(s.as_str(),"Charging"|"Discharging"|"Full"|"Not charging"|"Unknown"));
        let direction=match status.as_deref(){Some("Charging")=>Some("full"),Some("Discharging")=>Some("empty"),_=>None};
        let explicit=direction.and_then(|d|nonnegative(p.join(if d=="full"{"time_to_full_now"}else{"time_to_empty_now"})));
        let computed=direction.and_then(|d|{
            let c=d=="full";
            remaining_seconds(nonnegative(p.join("energy_now")),nonnegative(p.join("energy_full")),number(p.join("power_now")),c)
            .or_else(||remaining_seconds(nonnegative(p.join("charge_now")),nonnegative(p.join("charge_full")),number(p.join("current_now")),c))
        });
        let (seconds,time_estimated)=if let Some(sec)=explicit{(Some(sec),Some(false))}
        else if let Some(sec)=computed{(Some(sec),Some(true))}else{(None,None)};
        Some(Battery{id,capacity,status,seconds,time_direction:direction,time_estimated})
    }).collect())
}
impl Battery{
    fn to_json(&self)->String{
        format!("{{\"id\":{},\"capacity\":{},\"status\":{},\"time_seconds\":{},\"time_direction\":{},\"time_estimated\":{}}}",
            json::string(&self.id),json::percent(self.capacity),jtext(self.status.as_deref()),json::number(self.seconds),
            jtext(self.time_direction),self.time_estimated.map(|b|b.to_string()).unwrap_or_else(||"null".into()))
    }
}
#[derive(Debug)]struct GpuSensor { id:String,label:Option<String>,celsius:f64 }
impl GpuSensor{
    fn to_json(&self)->String{
        format!("{{\"id\":{},\"label\":{},\"temperature_c\":{}}}",
          json::string(&self.id),jtext(self.label.as_deref()),json::number(Some(self.celsius)))
    }
}
#[derive(Debug)]struct Gpu {
    id:String,model:Option<String>,vendor_id:Option<String>,device_id:Option<String>,
    busy:Option<f64>,temp:Option<f64>,temp_label:Option<String>,sensors:Option<Vec<GpuSensor>>,
    vram_total:Option<f64>,vram_used:Option<f64>,
}
fn hex_id(p:impl AsRef<Path>)->Option<String>{
    let s=text(p)?;let h=s.strip_prefix("0x")?;
    (h.len()==4&&h.bytes().all(|v|v.is_ascii_hexdigit())).then_some(s)
}
fn gpu_sensors(device:&Path)->Option<Vec<GpuSensor>>{
    let mut values=Vec::new();
    for (hwmon,p) in dirs(&device.join("hwmon"))?{
        let Some(files)=dirs(&p)else{continue};
        for (n,f) in files{
            let Some(sensor)=n.strip_suffix("_input")else{continue};
            let Some(idx)=sensor.strip_prefix("temp")else{continue};
            if idx.is_empty()||!idx.bytes().all(|v|v.is_ascii_digit()){continue}
            let Some(v)=number(f).filter(|v|(0.0..=150000.0).contains(v))else{continue};
            values.push(GpuSensor{id:format!("{hwmon}/{sensor}"),label:text(p.join(format!("{sensor}_label"))),celsius:v/1000.0});
        }
    }
    Some(values)
}
fn primary_gpu_sensor(sensors:&[GpuSensor])->Option<&GpuSensor>{
    fn rank(s:&GpuSensor)->u8{
        match s.label.as_deref().map(str::to_lowercase).as_deref(){
            Some("edge"|"gpu"|"gpu core"|"core")=>2,
            Some("junction"|"hotspot"|"hot spot")=>1,
            _=>0
        }
    }
    sensors.iter().filter(|s|rank(s)>0).max_by(|a,b|rank(a).cmp(&rank(b)).then_with(||a.celsius.total_cmp(&b.celsius)))
      .or_else(|| if sensors.len()==1&&sensors[0].label.is_none(){sensors.first()}else{None})
}
fn gpus(root:&Path)->Option<Vec<Gpu>>{
    Some(dirs(&root.join("class/drm"))?.into_iter().filter_map(|(id,p)|{
        let n=id.strip_prefix("card")?;
        if n.is_empty()||!n.bytes().all(|v|v.is_ascii_digit()){return None}
        let device=p.join("device");
        // A DRM card without a device directory does not expose hardware metrics.
        let model=text(device.join("product_name")).or_else(||text(device.join("model")));
        let vendor_id=hex_id(device.join("vendor"));let device_id=hex_id(device.join("device"));
        let busy=number(device.join("gpu_busy_percent")).filter(|v|(0.0..=100.0).contains(v));
        let vram_total=nonnegative(device.join("mem_info_vram_total"));
        let vram_used=nonnegative(device.join("mem_info_vram_used"))
            .filter(|v|vram_total.map_or(true,|t|*v<=t));
        let sensors=gpu_sensors(&device);
        let primary=sensors.as_deref().and_then(primary_gpu_sensor);
        let temp=primary.map(|s|s.celsius);let temp_label=primary.and_then(|s|s.label.clone());
        Some(Gpu{id,model,vendor_id,device_id,busy,temp,temp_label,sensors,vram_total,vram_used})
    }).collect())
}
impl Gpu{
    fn to_json(&self)->String{
        format!("{{\"id\":{},\"model\":{},\"pci_vendor_id\":{},\"pci_device_id\":{},\"busy\":{},\"temperature_c\":{},\"temperature_label\":{},\"temperature_sensors\":{},\"vram_total_bytes\":{},\"vram_used_bytes\":{}}}",
            json::string(&self.id),jtext(self.model.as_deref()),jtext(self.vendor_id.as_deref()),jtext(self.device_id.as_deref()),
            json::percent(self.busy),json::number(self.temp),jtext(self.temp_label.as_deref()),
            jarray(self.sensors.as_deref(),GpuSensor::to_json),json::number(self.vram_total),json::number(self.vram_used))
    }
}
fn temperature(root:&Path)->Option<f64>{
    let mut values=Vec::new();
    for (name,p) in dirs(&root.join("class/thermal"))?{
        if !name.starts_with("thermal_zone"){continue;}
        let ty=text(p.join("type")).unwrap_or_default().to_lowercase();
        if !(ty.contains("cpu")||ty.contains("x86_pkg")||ty.contains("soc")){continue;}
        if let Some(v)=number(p.join("temp")){if (0.0..=125000.0).contains(&v){values.push(v/1000.0);}}
    }
    values.into_iter().reduce(f64::max)
}
pub struct Sample {
    cpu:Option<f64>,ram:Option<(u64,u64)>,net:Option<(f64,f64)>,disk:Option<(f64,f64)>,
    battery:Option<f64>,gpu:Option<f64>,temp:Option<f64>,uptime:Option<f64>,
    network_devices:Option<Vec<DeviceRate>>,disk_devices:Option<Vec<DeviceRate>>,
    batteries:Option<Vec<Battery>>,gpus:Option<Vec<Gpu>>,
}
// Full callers retain the legacy sample. Panel callers explicitly request only shown meters.
const CPU:u8=1; const RAM:u8=2; const NET:u8=4; const DISK:u8=8; const BAT:u8=16; const GPU:u8=32; const PANEL_ALL:u8=63;
pub fn sample()->Sample{sample_from(Path::new("/proc"),Path::new("/sys"),Duration::from_millis(250))}
pub fn panel_sample(mask:u8)->Option<Sample>{
    if mask==0||mask>PANEL_ALL{return None}
    Some(sample_scoped(Path::new("/proc"),Path::new("/sys"),Duration::from_millis(250),mask,false))
}
fn sample_from(proc:&Path,sys:&Path,interval:Duration)->Sample{sample_scoped(proc,sys,interval,PANEL_ALL,true)}
fn sample_scoped(proc:&Path,sys:&Path,interval:Duration,mask:u8,details:bool)->Sample{
    let want=|bit|mask&bit!=0;
    let c1=want(CPU).then(||read(proc.join("stat"))).flatten().as_deref().and_then(cpu);
    let nt1=want(NET).then(||read(proc.join("net/dev"))).flatten();let dt1=want(DISK).then(||read(proc.join("diskstats"))).flatten();
    let start=Instant::now();
    if want(CPU|NET|DISK){thread::sleep(interval);}
    let c2=want(CPU).then(||read(proc.join("stat"))).flatten().as_deref().and_then(cpu);
    let nt2=want(NET).then(||read(proc.join("net/dev"))).flatten();let dt2=want(DISK).then(||read(proc.join("diskstats"))).flatten();
    let elapsed=start.elapsed().as_secs_f64();
    let alln1=nt1.as_deref().map(network_all);let alld1=dt1.as_deref().map(diskstats_all);
    let alln2=nt2.as_deref().map(network_all);let alld2=dt2.as_deref().map(diskstats_all);
    let n1=alln1.as_ref().map(|m|m.iter().filter(|(k,_)|default_nic(k)).map(|(k,v)|(k.clone(),*v)).collect());
    let n2=alln2.as_ref().map(|m|m.iter().filter(|(k,_)|default_nic(k)).map(|(k,v)|(k.clone(),*v)).collect());
    let d1=alld1.as_ref().map(|m|m.iter().filter(|(k,_)|default_disk(k)).map(|(k,v)|(k.clone(),*v)).collect());
    let d2=alld2.as_ref().map(|m|m.iter().filter(|(k,_)|default_disk(k)).map(|(k,v)|(k.clone(),*v)).collect());
    let network_devices=alln2.as_ref().map(|b|device_rates(alln1.as_ref(),b,elapsed,default_nic,
      |n|{let p=sys.join("class/net").join(n);if p.join("device").exists(){Some("hardware")}else if n=="lo"{Some("loopback")}else if p.exists(){Some("virtual")}else{None}},
      |n|text(sys.join("class/net").join(n).join("operstate"))));
    // /sys/block contains whole block devices, not partitions. If that directory
    // cannot be read, use the conservative legacy whole-disk set only.
    let whole=want(DISK).then(||dirs(&sys.join("block"))).flatten();
    let disk_devices=alld2.map(|b|{
        let b:Net=b.into_iter().filter(|(n,_)|whole.as_ref().map_or_else(||default_disk(n),|v|v.iter().any(|(id,_)|id==n))).collect();
        device_rates(alld1.as_ref(),&b,elapsed,default_disk,
          |n|{let p=sys.join("block").join(n);if p.join("device").exists(){Some("hardware")}else if p.exists(){Some("virtual")}else{None}},|_|None)
    });
    let b=want(BAT).then(||batteries(sys)).flatten();let g=want(GPU).then(||gpus(sys)).flatten();
    let battery=b.as_ref().and_then(|v|{
        let a:Vec<_>=v.iter().filter_map(|x|x.capacity).collect();
        (!a.is_empty()).then(||a.iter().sum::<f64>()/a.len() as f64)
    });
    let gpu=g.as_ref().and_then(|v|v.iter().filter_map(|x|x.busy).reduce(f64::max));
    Sample{cpu:c1.zip(c2).and_then(|(a,b)|cpu_delta(a,b)),ram:want(RAM).then(||read(proc.join("meminfo"))).flatten().as_deref().and_then(mem),
        net:n1.zip(n2).and_then(|(a,b)|rates(&a,&b,elapsed)),disk:d1.zip(d2).and_then(|(a,b)|rates(&a,&b,elapsed)),
        battery,gpu,temp:details.then(||temperature(sys)).flatten(),uptime:details.then(||read(proc.join("uptime"))).flatten().as_deref().and_then(uptime),
        network_devices,disk_devices,batteries:b,gpus:g}
}
impl Sample{
    pub fn to_json(&self)->String{
        let ram=self.ram.map(|(t,u)|100.0*u as f64/t as f64);
        format!(r#"{{"cpu":{},"ram":{},"ram_used_gib":{},"ram_total_gib":{},"rx_bytes_sec":{},"tx_bytes_sec":{},"disk_read_bytes_sec":{},"disk_write_bytes_sec":{},"battery":{},"gpu":{},"temp":{},"uptime_seconds":{},"network_devices":{},"disk_devices":{},"batteries":{},"gpus":{}}}"#,
            json::percent(self.cpu),json::percent(ram),json::number(self.ram.map(|(_,u)|u as f64/1048576.0)),
            json::number(self.ram.map(|(t,_)|t as f64/1048576.0)),json::number(self.net.map(|(r,_)|r)),
            json::number(self.net.map(|(_,t)|t)),json::number(self.disk.map(|(r,_)|r)),json::number(self.disk.map(|(_,w)|w)),
            json::percent(self.battery),json::percent(self.gpu),json::number(self.temp),json::number(self.uptime),
            jarray(self.network_devices.as_deref(),|v|v.to_json("rx_bytes_sec","tx_bytes_sec")),
            jarray(self.disk_devices.as_deref(),|v|v.to_json("read_bytes_sec","write_bytes_sec")),
            jarray(self.batteries.as_deref(),Battery::to_json),jarray(self.gpus.as_deref(),Gpu::to_json))
    }
}
#[cfg(test)]mod tests{
    use super::*;
    use std::{sync::atomic::{AtomicU64,Ordering},time::{SystemTime,UNIX_EPOCH}};
    static NEXT:AtomicU64=AtomicU64::new(0);
    struct Fixture(PathBuf);
    impl Fixture{
        fn new()->Self{
            let p=std::env::temp_dir().join(format!("smooth-metrics-{}-{}-{}",std::process::id(),
                SystemTime::now().duration_since(UNIX_EPOCH).unwrap().as_nanos(),NEXT.fetch_add(1,Ordering::Relaxed)));
            fs::create_dir(&p).unwrap();Self(p)
        }
        fn write(&self,path:&str,data:&str){let p=self.0.join(path);fs::create_dir_all(p.parent().unwrap()).unwrap();fs::write(p,data).unwrap();}
        fn dir(&self,path:&str){fs::create_dir_all(self.0.join(path)).unwrap();}
    }
    impl Drop for Fixture{fn drop(&mut self){let _=fs::remove_dir_all(&self.0);}}
    #[test]fn cpu_busy(){let a=cpu("cpu 10 0 10 80 0 0 0 0 100 200").unwrap();let b=cpu("cpu 20 0 20 160 0 0 0 0 100 200").unwrap();assert_eq!(cpu_delta(a,b),Some(20.0));assert_eq!(cpu_delta(b,a),None);}
    #[test]fn available_and_missing(){assert_eq!(mem("MemTotal: 1000 kB\nMemAvailable: 650 kB\n"),Some((1000,350)));assert!(mem("MemTotal: 1000 kB").is_none());}
    #[test]fn net_does_not_double_count(){let a=network("enp1s0: 100 0 0 0 0 0 0 0 50 0 0 0 0 0 0 0\nwg0: 100 0 0 0 0 0 0 0 50 0 0 0 0 0 0 0");let b=network("enp1s0: 300 0 0 0 0 0 0 0 90 0 0 0 0 0 0 0");assert_eq!(rates(&a,&b,2.0),Some((100.0,20.0)));assert!(rates(&b,&a,1.0).is_none());}
    #[test]fn disks_exclude_partitions(){let d=diskstats("8 0 sda 1 0 2 0 1 0 4 0 0 0 0\n8 1 sda1 1 0 2 0 1 0 4 0 0 0 0\n259 0 nvme0n1 1 0 5 0 1 0 6 0 0 0 0");assert_eq!(d.len(),2);assert_eq!(d["sda"],(1024,2048));assert!(d.get("sda1").is_none());}
    #[test]fn rate_new_device_counter_reset_and_zero(){let a=BTreeMap::from([("a".into(),(20,40)),("b".into(),(2,2))]);let b=BTreeMap::from([("a".into(),(10,80)),("b".into(),(2,2)),("c".into(),(8,9))]);let v=device_rates(Some(&a),&b,2.0,|n|n=="a",|_|None,|_|None);assert_eq!((v[0].first,v[0].second),(None,Some(20.0)));assert_eq!((v[1].first,v[1].second),(Some(0.0),Some(0.0)));assert_eq!((v[2].first,v[2].second),(None,None));assert!(v[0].aggregate&&!v[1].aggregate);}
    #[test]fn uptime_and_unknown(){assert_eq!(uptime("1234.56 987.00\n"),Some(1234.56));assert_eq!(uptime("NaN"),None);assert_eq!(uptime("-2"),None);}
    #[test]fn battery_energy_and_current(){
        let f=Fixture::new();
        for (name,val) in [("type","Battery"),("status","Discharging"),("capacity","50"),("energy_now","20000000"),("energy_full","40000000"),("power_now","10000000")]{f.write(&format!("class/power_supply/BAT0/{name}"),val);}
        for (name,val) in [("type","Battery"),("status","Charging"),("capacity","25"),("charge_now","1000000"),("charge_full","4000000"),("current_now","-1500000")]{f.write(&format!("class/power_supply/BAT1/{name}"),val);}
        f.write("class/power_supply/BAT2/type","Battery");f.write("class/power_supply/BAT2/present","0");
        f.write("class/power_supply/AC/type","Mains");
        let v=batteries(&f.0).unwrap();assert_eq!(v.len(),2);assert_eq!(v[0].seconds,Some(7200.0));assert_eq!(v[0].time_direction,Some("empty"));assert_eq!(v[1].seconds,Some(7200.0));assert_eq!(v[1].time_direction,Some("full"));assert_eq!(v[0].time_estimated,Some(true));
    }
    #[test]fn battery_explicit_and_unavailable(){
        let f=Fixture::new();for(name,val)in[("type","Battery"),("status","Discharging"),("time_to_empty_now","123"),("power_now","0"),("capacity","101")]{f.write(&format!("class/power_supply/BAT0/{name}"),val);}
        f.write("class/power_supply/BAT1/type","Battery");f.write("class/power_supply/BAT1/status","Unknown");
        let v=batteries(&f.0).unwrap();assert_eq!(v[0].seconds,Some(123.0));assert_eq!(v[0].time_estimated,Some(false));assert_eq!(v[0].capacity,None);assert_eq!(v[1].seconds,None);
        assert!(remaining_seconds(Some(2.0),Some(1.0),Some(1.0),true).is_none());assert!(remaining_seconds(Some(2.0),None,Some(0.0),false).is_none());
    }
    #[test]fn gpu_exposed_fields_only(){
        let f=Fixture::new();
        for(name,val)in[("product_name","Synthetic GPU"),("vendor","0x1002"),("device","0x1234"),("gpu_busy_percent","35"),("mem_info_vram_total","8000000"),("mem_info_vram_used","2000000"),("hwmon/hwmon0/temp1_input","42000"),("hwmon/hwmon0/temp1_label","edge"),("hwmon/hwmon0/temp2_input","90000"),("hwmon/hwmon0/temp2_label","memory")]{f.write(&format!("class/drm/card0/device/{name}"),val);}
        f.dir("class/drm/card0-DP-1");f.write("class/drm/card1/device/vendor","0x8086");
        f.write("class/drm/card1/device/hwmon/hwmon1/temp1_input","55000");f.write("class/drm/card1/device/hwmon/hwmon1/temp1_label","junction");
        let v=gpus(&f.0).unwrap();assert_eq!(v.len(),2);assert_eq!(v[0].model.as_deref(),Some("Synthetic GPU"));assert_eq!(v[0].temp,Some(42.0));assert_eq!(v[0].vram_used,Some(2000000.0));assert_eq!(v[1].temp,Some(55.0));assert_eq!(v[1].temp_label.as_deref(),Some("junction"));assert_eq!(v[0].sensors.as_ref().unwrap().len(),2);assert_eq!(v[1].model,None);assert_eq!(v[1].busy,None);assert_eq!(v[1].vram_total,None);
    }
    #[test]fn absent_hardware_json(){
        let f=Fixture::new();let s=sample_from(&f.0.join("proc"),&f.0.join("sys"),Duration::ZERO);let j=s.to_json();
        for key in ["battery","gpu","uptime_seconds","batteries","gpus","network_devices","disk_devices"]{
            assert!(j.contains(&format!("\"{key}\":null")),"{j}");
        }
    }
    #[test]fn whole_disk_and_nic_selection(){
        let f=Fixture::new();f.write("proc/diskstats","8 0 sda 1 0 2 0 1 0 4 0 0 0 0\n8 1 sda1 1 0 2 0 1 0 4 0 0 0 0\n7 0 loop0 1 0 2 0 1 0 4 0 0 0 0\n");
        f.dir("sys/block/sda/device");f.dir("sys/block/loop0");f.write("proc/net/dev","eth0: 100 0 0 0 0 0 0 0 50 0 0 0 0 0 0 0\nwg0: 100 0 0 0 0 0 0 0 50 0 0 0 0 0 0 0\n");
        f.dir("sys/class/net/eth0/device");f.write("sys/class/net/eth0/operstate","up");f.dir("sys/class/net/wg0");f.write("proc/uptime","55.5 10.1");
        let s=sample_from(&f.0.join("proc"),&f.0.join("sys"),Duration::from_millis(1));let d=s.disk_devices.unwrap();let n=s.network_devices.unwrap();
        assert_eq!(d.len(),2);assert!(!d.iter().any(|v|v.name=="sda1"));assert!(d.iter().find(|v|v.name=="sda").unwrap().aggregate);assert!(!d.iter().find(|v|v.name=="loop0").unwrap().aggregate);
        assert_eq!(n[0].state.as_deref(),Some("up"));assert_eq!(n[1].kind,Some("virtual"));assert!(!n[1].aggregate);assert_eq!(s.uptime,Some(55.5));
    }
    #[test]fn panel_demand_is_bounded_and_skips_unrequested_fields(){
        assert!(panel_sample(0).is_none());assert!(panel_sample(64).is_none());
        let f=Fixture::new();
        f.write("proc/meminfo","MemTotal: 1048576 kB\nMemAvailable: 524288 kB\n");
        f.write("proc/uptime","42.5 10.1");
        f.write("proc/net/dev","eth0: 100 0 0 0 0 0 0 0 50 0 0 0 0 0 0 0\n");
        f.write("proc/diskstats","8 0 sda 1 0 2 0 1 0 4 0 0 0 0\n");
        f.write("sys/class/power_supply/BAT0/type","Battery");f.write("sys/class/power_supply/BAT0/capacity","50");
        f.write("sys/class/drm/card0/device/gpu_busy_percent","35");
        let p=sample_scoped(&f.0.join("proc"),&f.0.join("sys"),Duration::ZERO,RAM|BAT,false);
        assert_eq!(p.ram,Some((1048576,524288)));assert_eq!(p.battery,Some(50.0));
        assert!(p.network_devices.is_none()&&p.disk_devices.is_none()&&p.gpus.is_none()&&p.uptime.is_none()&&p.temp.is_none());
        let full=sample_scoped(&f.0.join("proc"),&f.0.join("sys"),Duration::ZERO,PANEL_ALL,true);
        assert_eq!(full.ram,p.ram);assert_eq!(full.battery,p.battery);assert_eq!(full.uptime,Some(42.5));
        assert!(full.network_devices.is_some()&&full.disk_devices.is_some()&&full.gpus.is_some());
    }
    #[test]fn full_fixture_json(){
        let f=Fixture::new();
        f.write("proc/stat","cpu 1 0 1 8 0 0 0 0\n");
        f.write("proc/meminfo","MemTotal: 1048576 kB\nMemAvailable: 524288 kB\n");
        f.write("proc/uptime","1234.5 1000.0");
        f.write("proc/net/dev","eth0: 100 0 0 0 0 0 0 0 50 0 0 0 0 0 0 0\n");
        f.write("proc/diskstats","8 0 sda 1 0 2 0 1 0 4 0 0 0 0\n");
        f.dir("sys/class/net/eth0/device");f.dir("sys/block/sda/device");
        for(name,val)in[("type","Battery"),("status","Charging"),("capacity","50"),("energy_now","20000000"),("energy_full","40000000"),("power_now","10000000")]{f.write(&format!("sys/class/power_supply/BAT0/{name}"),val);}
        for(name,val)in[("product_name","Synthetic GPU"),("vendor","0x1002"),("device","0x1234"),("gpu_busy_percent","35"),("mem_info_vram_total","8000000"),("mem_info_vram_used","2000000"),("hwmon/hwmon0/temp1_input","42000"),("hwmon/hwmon0/temp1_label","edge")]{f.write(&format!("sys/class/drm/card0/device/{name}"),val);}
        let s=sample_from(&f.0.join("proc"),&f.0.join("sys"),Duration::from_millis(1));
        println!("FIXTURE_JSON:{}",s.to_json());
    }

}
