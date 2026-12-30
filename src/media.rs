// SPDX-License-Identifier: GPL-3.0-only
//! MPRIS only over the local session bus. No playerctl prefix/fallback matching.
//! Only chosen player's metadata; commands verify exact well-known name + owner.
//! busctl JSON is parsed with the existing bounded JSON parser, never shell eval.
use crate::{json,apps,lyric_lines,feeds::{parse,V}};
use std::{process::{Command,Stdio},time::{Duration,Instant},thread,io::Read,fs,path::Path,os::unix::fs::OpenOptionsExt};
const PREFIX:&str="org.mpris.MediaPlayer2.";
const PATH:&str="/org/mpris/MediaPlayer2";
const PLAYER:&str="org.mpris.MediaPlayer2.Player";
const LIMIT:usize=64*1024;
#[derive(Default)] pub struct Media{
    title:String,artist:String,playing:bool,available:bool,position:Option<f64>,duration:Option<f64>,volume:Option<f64>,art:Option<String>,
    player:Option<String>,owner:Option<String>,track:Option<String>,players:Vec<String>,reason:&'static str,
    can_previous:bool,can_next:bool,can_toggle:bool,can_seek:bool,can_volume:bool,
}
fn run(args:&[&str])->Option<String>{
    let mut child=Command::new("busctl").args(["--user","--json=short","--timeout=0.6s","--no-pager"]).args(args)
        .stdin(Stdio::null()).stderr(Stdio::null()).stdout(Stdio::piped()).spawn().ok()?;
    let deadline=Instant::now()+Duration::from_millis(780);
    loop {match child.try_wait(){Ok(Some(status))=>{if !status.success(){return None}break},
        Ok(None) if Instant::now()<deadline=>thread::sleep(Duration::from_millis(10)),
        _=>{let _=child.kill();let _=child.wait();return None}
    }}
    let mut out=String::new();child.stdout.take()?.take((LIMIT+1)as u64).read_to_string(&mut out).ok()?;
    (out.len()<=LIMIT).then(||out.trim().to_owned())
}
fn typed<'a>(v:&'a V,t:&str)->Option<&'a V>{(v.get("type")?.str()?==t).then(||v.get("data"))?}
fn reply(args:&[&str])->Option<V>{parse(&run(args)?)}
fn valid_player(s:&str)->bool{
    let Some(rest)=s.strip_prefix(PREFIX)else{return false};
    !rest.is_empty()&&s.len()<=255&&rest.split('.').all(|part|!part.is_empty()&&!part.as_bytes()[0].is_ascii_digit()&&part.bytes().all(|c|c.is_ascii_alphanumeric()||matches!(c,b'_'|b'-')))
    &&rest!="playerctld"&&!rest.starts_with("playerctld.")
}
fn valid_owner(s:&str)->bool{s.starts_with(':')&&s.len()<=100&&s[1..].split('.').count()>=2&&s[1..].split('.').all(|x|!x.is_empty()&&x.bytes().all(|b|b.is_ascii_digit()))}
fn valid_track(s:&str)->bool{
    s.len()<=1024&&s!="/org/mpris/MediaPlayer2/TrackList/NoTrack"&&s!="/"&&s.starts_with('/')
    &&s[1..].split('/').all(|x|!x.is_empty()&&x.bytes().all(|b|b.is_ascii_alphanumeric()||b==b'_'))
}
fn owner_for(player:&str)->Option<String>{
    if !valid_player(player){return None}
    let v=reply(&["call","org.freedesktop.DBus","/org/freedesktop/DBus","org.freedesktop.DBus","GetNameOwner","s",player])?;
    let s=typed(&v,"s")?.arr()?.first()?.str()?;
    valid_owner(s).then(||s.to_owned())
}
fn players()->Option<Vec<String>>{
    let v=reply(&["call","org.freedesktop.DBus","/org/freedesktop/DBus","org.freedesktop.DBus","ListNames"])?;
    let mut names:Vec<_>=typed(&v,"as")?.arr()?.first()?.arr()?.iter().filter_map(V::str)
        .filter(|s|valid_player(s)).map(str::to_owned).collect();
    names.sort();names.dedup();(names.len()<=128).then_some(names)
}
fn getall(owner:&str)->Option<V>{
    if !valid_owner(owner){return None}
    let v=reply(&["call",owner,PATH,"org.freedesktop.DBus.Properties","GetAll","s",PLAYER])?;
    let value=typed(&v,"a{sv}")?.arr()?.first()?.clone();
    matches!(value,V::Obj(_)).then_some(value)
}
fn field<'a>(v:&'a V,k:&str,t:&str)->Option<&'a V>{typed(v.get(k)?,t)}
fn str_field<'a>(v:&'a V,k:&str,t:&str)->Option<&'a str>{field(v,k,t)?.str()}
fn bool_field(v:&V,k:&str)->bool{field(v,k,"b").and_then(V::boolean)==Some(true)}
fn num_field(v:&V,k:&str,t:&str)->Option<f64>{field(v,k,t)?.num().filter(|x|x.is_finite()&&*x>=0.0)}
fn positive_micros(v:&V,k:&str)->Option<f64>{num_field(v,k,"x").map(|x|x/1_000_000.).filter(|x|*x<=604800.)}
fn art_url(v:Option<&str>)->Option<String>{v.filter(|s|s.starts_with("file:///")&&s.len()<2048&&!s.chars().any(|c|c.is_control())).map(str::to_owned)}
fn plain(s:&str)->String{s.chars().filter(|c|!c.is_control()).take(512).collect()}
fn parse_excludes(token:&str)->Option<Vec<String>>{
    if token.len()>9000||token.len()%2!=0||!token.bytes().all(|b|b.is_ascii_hexdigit()){return None}
    let bytes=(0..token.len()).step_by(2).map(|i|u8::from_str_radix(&token[i..i+2],16)).collect::<Result<Vec<_>,_>>().ok()?;
    let raw=String::from_utf8(bytes).ok()?;
    let v=parse(&raw)?;
    let a=v.arr()?;if a.len()>16{return None}
    let mut names=Vec::new();
    for x in a {let n=x.str()?;if !valid_player(n){return None}if !names.iter().any(|s|s==n){names.push(n.to_owned())}}
    Some(names)
}
fn select_name<'a>(names:&'a [String],selected:&str,excludes:&[String])->Result<Vec<&'a str>,&'static str>{
    if selected!="auto" {
        if !valid_player(selected){return Err("invalid_selection")}
        if excludes.iter().any(|x|x==selected){return Err("selected_excluded")}
        return names.iter().find(|x|x.as_str()==selected).map(|x|vec![x.as_str()]).ok_or("selected_unavailable")
    }
    let candidates:Vec<_>=names.iter().filter(|n|!excludes.contains(n)).map(String::as_str).collect();
    if candidates.is_empty(){Err("no_players")}else{Ok(candidates)}
}
fn status(owner:&str)->Option<String>{
    let v=reply(&["get-property",owner,PATH,PLAYER,"PlaybackStatus"])?;
    Some(typed(&v,"s")?.str()?.to_owned())
}
fn choose_owner<'a>(candidates:&[&'a str])->Option<(&'a str,String)>{
    // Auto prefers an active (Playing) player; only playback status (not
    // metadata) queried for up to 8 eligible candidates, bounded scan.
    if candidates.len()==1{return Some((candidates[0],owner_for(candidates[0])?))}
    let deadline=Instant::now()+Duration::from_millis(1400);let mut first=None;
    for &name in candidates.iter().take(8){
        if Instant::now()>=deadline{break}
        if let Some(owner)=owner_for(name){
            if status(&owner).as_deref()==Some("Playing"){return Some((name,owner))}
            if first.is_none(){first=Some((name,owner))}
        }
    }
    first
}
fn from_properties(p:&V)->Option<Media>{
    let status=str_field(p,"PlaybackStatus","s")?;
    if !matches!(status,"Playing"|"Paused"|"Stopped"){return None}
    let playing=status=="Playing";
    let meta=field(p,"Metadata","a{sv}");
    let title=meta.and_then(|m|str_field(m,"xesam:title","s")).map(plain).filter(|s|!s.is_empty()).unwrap_or("Медиаплеер".into());
    let artist=meta.and_then(|m|field(m,"xesam:artist","as")).and_then(V::arr).map(|a|a.iter().take(8).filter_map(V::str).map(plain).collect::<Vec<_>>().join(", ")).unwrap_or_default();
    let track=meta.and_then(|m|str_field(m,"mpris:trackid","o")).filter(|s|valid_track(s)).map(str::to_owned);
    let duration=meta.and_then(|m|positive_micros(m,"mpris:length")).filter(|x|*x>0.);
    let position=positive_micros(p,"Position");
    let volume=num_field(p,"Volume","d").filter(|x|*x<=1.5).map(|x|x*100.);
    let art=art_url(meta.and_then(|m|str_field(m,"mpris:artUrl","s")));
    let control=bool_field(p,"CanControl");
    Some(Media{title,artist,playing,available:true,position,duration,volume,art,track,
        can_previous:control&&bool_field(p,"CanGoPrevious"),can_next:control&&bool_field(p,"CanGoNext"),
        can_toggle:control&&bool_field(p,if playing{"CanPause"}else{"CanPlay"}),
        can_seek:control&&bool_field(p,"CanSeek")&&duration.is_some(),
        can_volume:control&&volume.is_some(),..Media::default()})
}
fn sample_selection(selected:&str,excludes:&[String])->Media{
    let Some(names)=players()else{return Media{reason:"bus_unavailable",..Media::default()}};
    let candidates=match select_name(&names,selected,excludes){Ok(c)=>c,Err(reason)=>return Media{players:names,reason,..Media::default()}};
    let Some((name,owner))=choose_owner(&candidates)else{return Media{players:names,reason:"selected_unavailable",..Media::default()}};
    let name=name.to_owned();
    let result=getall(&owner).and_then(|p|from_properties(&p)).filter(|_|owner_for(&name).as_deref()==Some(owner.as_str()));
    if let Some(mut m)=result {
        if m.track.is_none(){m.can_seek=false}
        m.player=Some(name);m.owner=Some(owner);m.players=names;m
    }else{Media{players:names,reason:"selected_unavailable",..Media::default()}}
}
pub fn sample()->Media{sample_selection("auto",&[])}
pub fn selected_sample(player_token:&str,exclude_token:&str)->Media{
    let Some(selected)=apps::unhex(player_token)else{return Media{reason:"invalid_selection",..Media::default()}};
    let Some(excludes)=parse_excludes(exclude_token)else{return Media{reason:"invalid_selection",..Media::default()}};
    sample_selection(&selected,&excludes)
}
fn identity(player_token:&str,owner_token:&str)->Result<(String,String,Media),String>{
    let player=apps::unhex(player_token).filter(|s|valid_player(s)).ok_or("Invalid media player")?;
    let owner=apps::unhex(owner_token).filter(|s|valid_owner(s)).ok_or("Invalid media owner")?;
    if owner_for(&player).as_deref()!=Some(&owner){return Err("Media owner changed".into())}
    let m=getall(&owner).and_then(|p|from_properties(&p)).ok_or("Media properties unavailable")?;
    if owner_for(&player).as_deref()!=Some(&owner){return Err("Media owner changed".into())}
    Ok((player,owner,m))
}
pub fn target_action(action:&str,player_token:&str,owner_token:&str)->Result<(),String>{
    let method=match action{"play-pause"=>"PlayPause","previous"=>"Previous","next"=>"Next",_=>return Err("Unsupported media action".into())};
    let (_,owner,m)=identity(player_token,owner_token)?;
    let allowed=match action{"play-pause"=>m.can_toggle,"previous"=>m.can_previous,"next"=>m.can_next,_=>false};
    if !allowed{return Err("Media control unavailable".into())}
    run(&["call",&owner,PATH,PLAYER,method]).map(|_|()).ok_or("Media action unavailable".into())
}
pub fn target_seek(value:&str,player_token:&str,owner_token:&str,track_token:&str)->Result<(),String>{
    let pos=value.parse::<f64>().ok().filter(|v|v.is_finite()&&(0.0..=604800.).contains(v)).ok_or("Invalid position")?;
    let track=apps::unhex(track_token).filter(|s|valid_track(s)).ok_or("Invalid track")?;
    let (_,owner,m)=identity(player_token,owner_token)?;
    if !m.can_seek||m.track.as_deref()!=Some(track.as_str())||m.duration.map_or(true,|d|pos>d){return Err("Media track changed or seek unavailable".into())}
    // Absolute position includes the exact current track ID. MPRIS ignores
    // stale IDs even if a track changes between this check and the call.
    let micros=format!("{:.0}",pos*1_000_000.);
    run(&["call",&owner,PATH,PLAYER,"SetPosition","ox",&track,&micros]).map(|_|()).ok_or("Seek unavailable".into())
}
pub fn target_volume(value:&str,player_token:&str,owner_token:&str)->Result<(),String>{
    let v=value.parse::<u8>().ok().filter(|v|*v<=100).ok_or("Invalid media volume")?;
    let (_,owner,m)=identity(player_token,owner_token)?;
    if !m.can_volume{return Err("Media volume unavailable".into())}
    run(&["set-property",&owner,PATH,PLAYER,"Volume","d",&format!("{:.2}",v as f64/100.)]).map(|_|()).ok_or("Volume unavailable".into())
}
pub fn lyrics(token:&str)->String{
    let Some(s)=apps::unhex(token)else{return "[]".into()};let p=Path::new(&s);
    if !p.is_absolute()||p.extension().and_then(|s|s.to_str()).map(str::to_ascii_lowercase).as_deref()!=Some("lrc"){return "[]".into()}
    // Only the explicit FileDialog path. Linux O_NOFOLLOW|O_NONBLOCK; no
    // symlink, FIFO or device read, no external retrieval.
    let Ok(f)=fs::OpenOptions::new().read(true).custom_flags(0x20000|0x800).open(p)else{return "[]".into()};
    if !f.metadata().map(|m|m.is_file()&&m.len()<=128*1024).unwrap_or(false){return "[]".into()}
    let mut text=String::new();if f.take(128*1024+1).read_to_string(&mut text).is_err()||text.len()>128*1024{return "[]".into()}
    let lines=lyric_lines::parse(&text);
    format!("[{}]",lines.into_iter().filter(|l|l.at<=604800.).take(1000).map(|l|format!(r#"{{"at":{},"text":{}}}"#,json::number(Some(l.at)),json::string(&l.text.chars().take(1000).collect::<String>()))).collect::<Vec<_>>().join(","))
}
fn nullable(v:Option<&str>)->String{v.map(json::string).unwrap_or("null".into())}
impl Media{pub fn to_json(&self)->String{
    format!(r#"{{"available":{},"playing":{},"title":{},"artist":{},"position":{},"duration":{},"volume":{},"art":{},"player":{},"owner":{},"track":{},"players":[{}],"reason":{},"can_previous":{},"can_next":{},"can_toggle":{},"can_seek":{},"can_volume":{}}}"#,
    self.available,self.playing,json::string(&self.title),json::string(&self.artist),json::number(self.position),json::number(self.duration),json::percent(self.volume),nullable(self.art.as_deref()),nullable(self.player.as_deref()),nullable(self.owner.as_deref()),nullable(self.track.as_deref()),self.players.iter().map(|x|json::string(x)).collect::<Vec<_>>().join(","),json::string(self.reason),self.can_previous,self.can_next,self.can_toggle,self.can_seek,self.can_volume)
}}
#[cfg(test)]mod tests{
 use super::*;
 #[test]fn exact_selection(){
   let a="org.mpris.MediaPlayer2.mock".to_owned();let b="org.mpris.MediaPlayer2.mock.instance42".to_owned();let names=vec![a.clone(),b.clone()];
   assert_eq!(select_name(&names,&a,&[]),Ok(vec![a.as_str()]));
   assert_eq!(select_name(&names,"org.mpris.MediaPlayer2.mock.missing",&[]),Err("selected_unavailable"));
   assert_eq!(select_name(&names,&a,&[a.clone()]),Err("selected_excluded"));
   assert_eq!(select_name(&names,"auto",&[a.clone()]),Ok(vec![b.as_str()]));
   assert!(!valid_player("mock"));assert!(!valid_player("org.mpris.MediaPlayer2.playerctld"));
   assert!(!valid_player("org.mpris.MediaPlayer2.bad;arg"));assert!(!valid_owner(":1..4"));assert!(valid_owner(":1.42"));
   assert!(valid_track("/synthetic/track"));assert!(!valid_track("/org/mpris/MediaPlayer2/TrackList/NoTrack"));
 }
 #[test]fn typed_metadata(){
   let p=parse(r#"{"PlaybackStatus":{"type":"s","data":"Paused"},"Metadata":{"type":"a{sv}","data":{"xesam:title":{"type":"s","data":"Neutral"},"mpris:trackid":{"type":"o","data":"/mock/track"},"mpris:length":{"type":"x","data":180000000}}},"Position":{"type":"x","data":42000000},"Volume":{"type":"d","data":0.4},"CanControl":{"type":"b","data":true},"CanPlay":{"type":"b","data":true},"CanSeek":{"type":"b","data":true}}"#).unwrap();
   let m=from_properties(&p).unwrap();assert_eq!(m.position,Some(42.));assert_eq!(m.duration,Some(180.));assert_eq!(m.track.as_deref(),Some("/mock/track"));assert!(m.can_seek&&m.can_toggle&&m.can_volume&&!m.can_next&&!m.playing);
 }
 #[test]fn default_state(){let s=Media::default().to_json();assert!(s.contains("\"available\":false")&&s.contains("\"position\":null"));}
 #[test]fn no_remote_art(){assert!(art_url(Some("https://example.com/album.jpg")).is_none());assert!(art_url(Some("file:///home/test/album.jpg")).is_some());}
}
