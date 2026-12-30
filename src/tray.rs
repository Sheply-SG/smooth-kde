// SPDX-License-Identifier: GPL-3.0-only
//! Read-only client of the existing local StatusNotifierWatcher; never starts,
//! registers, intercepts or replaces a watcher/host. Application actions are
//! handled only following an explicit UI click and revalidated against the bus.
use crate::{feeds::{parse,V},json};
use std::{io::Read,process::{Command,Stdio},time::{Instant,Duration},collections::{BTreeMap,BTreeSet}};
const WATCH:&str="org.kde.StatusNotifierWatcher";
const WATCH_PATH:&str="/StatusNotifierWatcher";
const SNI:&str="org.kde.StatusNotifierItem";
const PROPS:&str="org.freedesktop.DBus.Properties";
const MENU:&str="com.canonical.dbusmenu";
const LIMIT:usize=512*1024;
const MAX_ITEMS:usize=32;
fn local_session()->bool {
    std::env::var("DBUS_SESSION_BUS_ADDRESS").ok().is_some_and(|s| !s.contains(';') && (s.starts_with("unix:path=/")||s.starts_with("unix:abstract=")) && !s.chars().any(|c|c.is_control()))
}
fn bus(args:&[&str])->Option<V>{
    if !local_session(){return None}
    let mut child=Command::new("/usr/bin/timeout").args(["-k","0.2s","1.2s","/usr/bin/busctl","--user","--json=short","--timeout=1s","--auto-start=no"])
        .args(args).stdin(Stdio::null()).stdout(Stdio::piped()).stderr(Stdio::null()).spawn().ok()?;
    let mut out=Vec::new();
    if child.stdout.take()?.take((LIMIT+1) as u64).read_to_end(&mut out).is_err()||out.len()>LIMIT{let _=child.kill();let _=child.wait();return None}
    if !child.wait().ok()?.success(){return None}
    if out.is_empty(){Some(V::Null)}else{parse(std::str::from_utf8(&out).ok()?)}
}
fn data(v:&V)->Option<&V>{v.get("data")}
fn call(s:&str,p:&str,i:&str,m:&str,tail:&[&str])->Option<V>{
 let mut args=vec!["call",s,p,i,m];args.extend_from_slice(tail);bus(&args)
}
fn prop(s:&str,p:&str,i:&str,k:&str)->Option<V>{bus(&["get-property",s,p,i,k])}
fn text_data(v:&V)->Option<&str>{let v=data(v)?;v.str().or_else(||v.arr()?.first()?.str())}
fn proptext(v:&V,k:&str)->Option<String>{text_data(v.get(k)?).map(str::to_owned)}
fn boolean_prop(v:&V,k:&str)->Option<bool>{data(v.get(k)?)?.boolean()}
fn int(v:&V)->Option<i32>{let n=v.num()?;(n.fract()==0.0&&n>=i32::MIN as f64&&n<=i32::MAX as f64).then_some(n as i32)}
fn int_prop(v:&V,k:&str)->Option<i32>{int(data(v.get(k)?)?)}
fn display(s:&str)->String{s.chars().filter(|c|!c.is_control()).take(120).collect::<String>().trim().to_owned()}
fn safe_icon(s:&str)->bool{!s.is_empty()&&s.len()<=128&&s.bytes().all(|c|c.is_ascii_alphanumeric()||b"_.-".contains(&c))&&!s.starts_with('.')}
fn valid_name(s:&str)->bool{
 if s.len()>255||!s.contains('.')||s.starts_with('-')||s.starts_with('.')||s.ends_with('.')||s.contains(".."){return false}
 let unique=s.starts_with(':');let s=if unique{&s[1..]}else{s};
 !s.is_empty()&&s.split('.').all(|p|!p.is_empty()&&(unique||!p.as_bytes()[0].is_ascii_digit())&&p.bytes().all(|c|c.is_ascii_alphanumeric()||b"_-".contains(&c)))
}
fn valid_path(s:&str)->bool{s=="/"||(s.len()<=255&&s.starts_with('/')&&!s.ends_with('/')&&s[1..].split('/').all(|p|!p.is_empty()&&p.bytes().all(|c|c.is_ascii_alphanumeric()||c==b'_')))}
#[derive(Clone,Debug,PartialEq,Eq)]
struct Endpoint { entry:String,service:String,path:String }
fn endpoint(s:&str)->Option<Endpoint>{
 if s.len()>512{return None}
 let (service,path)=match s.split_once('/') {Some((a,b))=>(a,format!("/{b}")),None=>(s,"/StatusNotifierItem".to_owned())};
 if !valid_name(service)||!valid_path(&path)||path=="/"||service==WATCH||service=="org.freedesktop.DBus"{return None}
 Some(Endpoint{entry:s.into(),service:service.into(),path})
}
fn registry(v:&V)->Option<Vec<Endpoint>>{
 if v.get("type")?.str()? != "as"{return None}
 let a=data(v)?.arr()?;let a=if a.len()==1{a[0].arr().unwrap_or(a)}else{a};
 let mut seen=BTreeSet::new();
 Some(a.iter().filter_map(|x|endpoint(x.str()?)).filter(|x|seen.insert(x.entry.clone())).take(MAX_ITEMS).collect())
}
fn registered()->Option<Vec<Endpoint>>{registry(&prop(WATCH,WATCH_PATH,WATCH,"RegisteredStatusNotifierItems")?)}
fn owner(service:&str)->Option<String>{
 let v=call("org.freedesktop.DBus","/org/freedesktop/DBus","org.freedesktop.DBus","GetNameOwner",&["s",service])?;
 let own=text_data(&v)?; (own.starts_with(':')&&valid_name(own)).then(||own.to_owned())
}
fn hex(s:&str)->String{s.as_bytes().iter().map(|b|format!("{b:02x}")).collect()}
fn unhex(s:&str)->Option<String>{if s.is_empty()||s.len()>1600||s.len()%2!=0||!s.bytes().all(|c|c.is_ascii_hexdigit()){return None}let v=(0..s.len()).step_by(2).map(|i|u8::from_str_radix(&s[i..i+2],16)).collect::<Result<Vec<_>,_>>().ok()?;String::from_utf8(v).ok()}
fn token(ep:&Endpoint,own:&str)->String{hex(&format!("{}\n{own}",ep.entry))}
fn validate_token(tok:&str)->Option<(Endpoint,String)>{
 let s=unhex(tok)?;let (entry,own)=s.split_once('\n')?;let ep=endpoint(entry)?;
 if !own.starts_with(':')||!valid_name(own)||!registered()?.iter().any(|x|x==&ep)||owner(&ep.service)?.as_str()!=own{return None}
 Some((ep,own.into()))
}
fn getall(ep:&Endpoint,own:&str,budget:Instant)->Option<V>{
 if let Some(v)=call(own,&ep.path,PROPS,"GetAll",&["s",SNI]){
  if let Some(V::Obj(m))=data(&v).and_then(V::arr).and_then(|a|a.first()){return Some(V::Obj(m.clone()))}
 }
 // Massive/malformed IconPixmap payloads can exceed parser limits. Query only
 // the properties we display instead, bounded by the overall list deadline.
 let mut m=BTreeMap::new();
 for k in ["Id","Title","Status","IconName","AttentionIconName","ItemIsMenu","Menu"]{
  if Instant::now()>=budget{break}
  if let Some(v)=prop(own,&ep.path,SNI,k){m.insert(k.into(),v);}
 }
 // On overflow, a bounded separate pixmap property read can recover small
 // icons without fetching the other potentially huge properties.
 if Instant::now()<budget&&!m.get("IconName").and_then(text_data).is_some_and(safe_icon){
  if let Some(v)=prop(own,&ep.path,SNI,"IconPixmap"){m.insert("IconPixmap".into(),v);}
 }
 (!m.is_empty()).then_some(V::Obj(m))
}
fn png_crc(bytes:&[u8])->u32{
 let mut c=0xffff_ffffu32;for b in bytes{c^=*b as u32;for _ in 0..8{c=if c&1==1{(c>>1)^0xedb8_8320}else{c>>1}}}!c
}
fn png_chunk(v:&mut Vec<u8>,name:&[u8;4],d:&[u8]){v.extend((d.len() as u32).to_be_bytes());v.extend(name);v.extend(d);let crc=png_crc(&v[v.len()-d.len()-4..]);v.extend(crc.to_be_bytes())}
fn data_uri(w:u32,h:u32,raw:&[u8])->Option<String>{
 if w==0||h==0||w>128||h>128||raw.len()!=w as usize*h as usize*4{return None}
 // StatusNotifierItem pixmaps are ARGB32 network byte order. Convert to RGBA.
 let mut scan=Vec::with_capacity(raw.len()+h as usize);
 for row in raw.chunks_exact(w as usize*4){scan.push(0);for p in row.chunks_exact(4){scan.extend([p[1],p[2],p[3],p[0]])}}
 // zlib stored blocks: bounded dimensions, no extra dependency.
 let mut z=vec![0x78,0x01];let blocks=scan.chunks(65535).len();
 for (i,p) in scan.chunks(65535).enumerate(){z.push((i+1==blocks)as u8);let n=p.len() as u16;z.extend(n.to_le_bytes());z.extend((!n).to_le_bytes());z.extend(p)}
 let (mut a,mut b)=(1u32,0u32);for x in &scan{a=(a+*x as u32)%65521;b=(b+a)%65521}z.extend(((b<<16)|a).to_be_bytes());
 let mut png=b"\x89PNG\r\n\x1a\n".to_vec();let mut hdata=Vec::new();hdata.extend(w.to_be_bytes());hdata.extend(h.to_be_bytes());hdata.extend([8,6,0,0,0]);
 png_chunk(&mut png,b"IHDR",&hdata);png_chunk(&mut png,b"IDAT",&z);png_chunk(&mut png,b"IEND",&[]);
 let alphabet=b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";let mut out=String::from("data:image/png;base64,");
 for p in png.chunks(3){let n=((p[0]as u32)<<16)|((p.get(1).copied().unwrap_or(0)as u32)<<8)|(p.get(2).copied().unwrap_or(0)as u32);
 for j in 0..4{out.push(if j==3&&p.len()<3||j==2&&p.len()<2{'='}else{alphabet[((n>>(18-6*j))&63)as usize]as char});}}
 Some(out)
}
fn pixmap(v:&V)->Option<String>{
 let rows=data(v)?.arr()?;
 let (w,h,bytes)=rows.iter().filter_map(|r|{
  let a=r.arr()?;let(w,h)=(int(a.first()?)?,int(a.get(1)?)?);if !(1..=128).contains(&w)||!(1..=128).contains(&h){return None}
  let bytes=a.get(2)?.arr()?;if bytes.len()!=w as usize*h as usize*4{return None}
  Some((w,h,bytes))
 }).max_by_key(|(w,h,_)|if *w>=24&&*h>=24{10000-i32::abs(*w-32)-i32::abs(*h-32)}else{*w+*h})?;
 let bytes=bytes.iter().map(|v|u8::try_from(int(v)?).ok()).collect::<Option<Vec<_>>>()?;
 data_uri(w as u32,h as u32,&bytes)
}
#[derive(Clone)]
struct Item{key:String,title:String,icon:String,pixmap:String,status:String,menu:bool,token:String}
fn item(ep:&Endpoint,own:&str,props:&V)->Option<Item>{
 let id=display(&proptext(props,"Id").unwrap_or_default());let title=display(&proptext(props,"Title").unwrap_or_default());
 if id.is_empty()&&title.is_empty(){return None}
 let key=hex(if id.is_empty(){if ep.service.starts_with(':'){&title}else{&ep.service}}else{&id});
 let status=match proptext(props,"Status").as_deref(){Some("NeedsAttention")=>"attention",Some("Passive")=>"passive",_=>"active"};
 let name=if status=="attention"{proptext(props,"AttentionIconName").filter(|s|safe_icon(s))}else{None}.or_else(||proptext(props,"IconName").filter(|s|safe_icon(s))).unwrap_or_default();
 let p=if name.is_empty(){
  (if status=="attention"{props.get("AttentionIconPixmap").and_then(pixmap)}else{None}).or_else(||props.get("IconPixmap").and_then(pixmap)).unwrap_or_default()
 }else{String::new()};
 Some(Item{key,title:if title.is_empty(){id}else{title},icon:if name.is_empty(){"application-x-executable".into()}else{name},pixmap:p,status:status.into(),menu:boolean_prop(props,"ItemIsMenu").unwrap_or(false),token:token(ep,own)})
}
fn items_json(items:&[Item],partial:bool)->String{
 let mut count=BTreeMap::<&str,usize>::new();for i in items{*count.entry(&i.key).or_default()+=1;}
 let mut rows=Vec::new();
 for i in items{let key=if count.get(i.key.as_str()).copied().unwrap_or(0)>1{format!("{}-{}",i.key,i.token)}else{i.key.clone()};
 rows.push(format!(r#"{{"key":{},"title":{},"icon":{},"pixmap":{},"status":{},"is_menu":{},"token":{}}}"#,json::string(&key),json::string(&i.title),json::string(&i.icon),json::string(&i.pixmap),json::string(&i.status),i.menu,json::string(&i.token)))}
 format!(r#"{{"available":true,"partial":{partial},"items":[{}]}}"#,rows.join(","))
}
pub fn list()->String{
 let Some(reg)=registered()else{return r#"{"available":false,"partial":false,"items":[]}"#.into()};
 let budget=Instant::now()+Duration::from_secs(3);let mut items=Vec::new();let mut partial=false;
 for ep in reg{if Instant::now()>=budget{partial=true;break}
 if let Some(own)=owner(&ep.service){if let Some(props)=getall(&ep,&own,budget){if let Some(item)=item(&ep,&own,&props){items.push(item);continue}}}
 partial=true;
 }
 items_json(&items,partial)
}
fn coords(x:&str,y:&str)->Option<(String,String)>{
 let (x,y)=(x.parse::<i32>().ok()?,y.parse::<i32>().ok()?);if !(-100000..=100000).contains(&x)||!(-100000..=100000).contains(&y){return None}Some((x.to_string(),y.to_string()))
}
fn ok(value:bool)->String{format!(r#"{{"ok":{value}}}"#)}
pub fn action(tok:&str,kind:&str,a:&str,b:&str)->String{
 let Some((ep,own))=validate_token(tok)else{return ok(false)};
 if kind=="scroll"{
  let Some(delta)=a.parse::<i32>().ok().filter(|n|(-1200..=1200).contains(n)&&*n!=0)else{return ok(false)};
  if !matches!(b,"vertical"|"horizontal"){return ok(false)}
  return ok(call(&own,&ep.path,SNI,"Scroll",&["is",&delta.to_string(),b]).is_some())
 }
 let method=match kind{"activate"=>"Activate","secondary"=>"SecondaryActivate","context"=>"ContextMenu",_=>return ok(false)};
 let Some((x,y))=coords(a,b)else{return ok(false)};
 ok(call(&own,&ep.path,SNI,method,&["ii",&x,&y]).is_some())
}
fn menu_path(ep:&Endpoint,own:&str)->Option<String>{
 let v=prop(own,&ep.path,SNI,"Menu")?;let p=text_data(&v)?; (valid_path(p)&&p!="/"&&p!="/NO_DBUSMENU").then(||p.to_owned())
}
#[derive(Clone,Debug)]
struct Entry{id:i32,label:String,enabled:bool,separator:bool,submenu:bool,checked:Option<bool>,icon:String,children:Vec<Entry>}
fn node(v:&V,depth:usize,total:&mut usize)->Option<Entry>{
 if depth>8||*total>=160{return None}*total+=1;
 let v=if let Some(d)=data(v){d}else{v};let a=v.arr()?;let id=int(a.first()?)?;let props=a.get(1)?;
 if boolean_prop(props,"visible")==Some(false){return None}
 let separator=proptext(props,"type").as_deref()==Some("separator");
 let label=display(&proptext(props,"label").unwrap_or_default()).replace("__","\u{E000}").replace('_',"").replace('\u{E000}',"_");
 let children=a.get(2)?.arr()?.iter().filter_map(|x|node(x,depth+1,total)).collect::<Vec<_>>();
 let submenu=proptext(props,"children-display").as_deref()==Some("submenu")||!children.is_empty();
 let checked=if matches!(proptext(props,"toggle-type").as_deref(),Some("checkmark"|"radio")){int_prop(props,"toggle-state").map(|x|x==1)}else{None};
 Some(Entry{id,label,enabled:boolean_prop(props,"enabled").unwrap_or(true),separator,submenu,checked,icon:proptext(props,"icon-name").filter(|s|safe_icon(s)).unwrap_or_default(),children})
}
fn layout(own:&str,path:&str,parent:i32,refresh:bool)->Option<Entry>{
 let p=parent.to_string();if refresh{let _=call(own,path,MENU,"AboutToShow",&["i",&p]);}
 // Explicit property selection prevents fetching arbitrary/custom data or icon bytes.
 let v=call(own,path,MENU,"GetLayout",&["iias",&p,"6","8","type","label","enabled","visible","children-display","toggle-type","toggle-state","icon-name"])?;
 let d=data(&v)?.arr()?;let mut total=0;let e=node(d.get(1)?,0,&mut total)?;(e.id==parent).then_some(e)
}
fn menu_json(e:&Entry)->String{
 format!(r#"{{"id":{},"label":{},"enabled":{},"separator":{},"submenu":{},"checked":{},"icon":{},"children":[{}]}}"#,e.id,json::string(&e.label),e.enabled,e.separator,e.submenu,e.checked.map(|x|x.to_string()).unwrap_or("null".into()),json::string(&e.icon),e.children.iter().map(menu_json).collect::<Vec<_>>().join(","))
}
fn find(e:&Entry,id:i32)->Option<&Entry>{if e.id==id{return Some(e)}if !e.enabled{return None}e.children.iter().find_map(|x|find(x,id))}
pub fn menu(tok:&str,parent:&str)->String{
 let unavailable=r#"{"available":false,"items":[]}"#;
 let Some((ep,own))=validate_token(tok)else{return unavailable.into()};
 let Some(path)=menu_path(&ep,&own)else{return unavailable.into()};
 let Some(id)=parent.parse::<i32>().ok().filter(|x|*x>=0)else{return unavailable.into()};
 if id!=0&& !layout(&own,&path,0,false).and_then(|e|find(&e,id).cloned()).is_some_and(|e|e.enabled&&e.submenu){return unavailable.into()}
 let Some(e)=layout(&own,&path,id,true)else{return unavailable.into()};
 format!(r#"{{"available":true,"items":[{}]}}"#,e.children.iter().map(menu_json).collect::<Vec<_>>().join(","))
}
pub fn event(tok:&str,id:&str)->String{
 let Some((ep,own))=validate_token(tok)else{return ok(false)};
 let Some(path)=menu_path(&ep,&own)else{return ok(false)};
 let Some(id)=id.parse::<i32>().ok().filter(|i|*i>0)else{return ok(false)};
 // Re-read the current menu and reject stale/hidden/disabled/separator/submenu ids.
 let Some(root)=layout(&own,&path,0,false)else{return ok(false)};
 if !find(&root,id).is_some_and(|e|e.enabled&&!e.separator&&!e.submenu){return ok(false)}
 ok(call(&own,&path,MENU,"Event",&["isvu",&id.to_string(),"clicked","i","0","0"]).is_some())
}
#[cfg(test)]
mod tests{
 use super::*;
 #[test]fn registry_validation(){let v=parse(r#"{"type":"as","data":["org.example.App/StatusNotifierItem",":1.2/Item","org.example.App/StatusNotifierItem","-option/Bad","a.b/../Bad","org.freedesktop.DBus/Bad"]}"#).unwrap();assert_eq!(registry(&v).unwrap().len(),2)}
 #[test]fn icon_safety(){assert!(safe_icon("network-manager"));assert!(!safe_icon("file:///etc/passwd"));assert!(!safe_icon("../../foo"))}
 #[test]fn token_roundtrip(){let e=endpoint(":1.2/Item").unwrap();assert_eq!(unhex(&token(&e,":1.2")).unwrap(),":1.2/Item\n:1.2");assert!(unhex("xx").is_none());assert!(coords("2147483648","0").is_none())}
 #[test]fn pixmap_validation(){assert!(data_uri(1,1,&[255,0,100,255]).unwrap().starts_with("data:image/png;base64,iVBOR"));assert!(data_uri(200,20,&[]).is_none());assert!(data_uri(1,2,&[1,2]).is_none())}
 #[test]fn menu_validation(){let v=parse(r#"[0,{},[{"data":[1,{"label":{"data":"_Open"}},[]]},{"data":[2,{"visible":{"data":false}},[]]},{"data":[3,{"label":{"data":"Disabled"},"enabled":{"data":false}},[]]}]]"#).unwrap();let e=node(&v,0,&mut 0).unwrap();assert_eq!(e.children.len(),2);assert_eq!(find(&e,1).unwrap().label,"Open");assert!(find(&e,2).is_none());assert!(!find(&e,3).unwrap().enabled)}
}
