// SPDX-License-Identifier: GPL-3.0-or-later
mod metrics;
mod media;
mod wave;
#[allow(dead_code)] mod lyric_lines;
mod json;
mod apps;
mod audio;
mod removable;
mod microphone;
mod taskmanager;
mod task_resources;
mod window_output;
mod desktop_pager;
mod quick_extra;
mod connectivity;
mod keyboard;
mod ai_status;
mod catalogs;
mod ai_targets;
mod tray;
mod capsule;
mod markup;
mod devices;
mod external_brightness;
mod wallpaper;
mod categories;
mod steam;
mod prefs;
mod habits;
mod controls;
mod desk;
mod clip_pins;
mod wallet_pins;
#[allow(dead_code)] mod ics;
#[allow(dead_code)] mod downloads;
mod calendar_io;
mod calendar_subscription;
#[allow(dead_code)] mod calendars;
mod calendar_alt;
mod secrets;
mod qr;
mod feeds;
mod github_calendar;
mod quotas;
mod calc;
#[allow(dead_code)] mod date;
#[allow(dead_code)] mod search;
#[allow(dead_code)] mod motion;
#[allow(dead_code)] mod quickadd;
#[allow(dead_code)] mod i18n;
mod runner_search;
mod quota_balance;
use std::{env, process::ExitCode};

fn config_path(file:&str)->std::path::PathBuf {
    env::var_os("XDG_CONFIG_HOME").map(std::path::PathBuf::from).or_else(||env::var_os("HOME").map(|h|std::path::PathBuf::from(h).join(".config"))).unwrap_or_default().join("smooth-plasma").join(file)
}
fn main() -> ExitCode {
    i18n::set_language(&env::var("SMOOTH_LANGUAGE").ok().filter(|v|i18n::find(v).is_some()).unwrap_or("ru".into()));
    i18n::set_typed(&["ru-RU".into()]);
    let args: Vec<_> = env::args().skip(1).collect();
    let result = match args.iter().map(String::as_str).collect::<Vec<_>>().as_slice() {
        ["--metrics"] => println!("{}", metrics::sample().to_json()),
        ["--metrics-panel",mask] => if let Some(s)=mask.parse::<u8>().ok().and_then(metrics::panel_sample){println!("{}",s.to_json())}else{return ExitCode::from(2)},
        ["--motion"] => {let m=motion::Motion::default(); println!(r#"{{"popover":{},"hop":{},"bloom":{},"content":{}}}"#,m.popover().as_millis(),m.hop().as_millis(),m.bloom().as_millis(),m.content_in().as_millis());},
        ["--alt-calendar",which,day]=>println!("{}",calendar_alt::grid(which,day)),
        ["--alt-calendar",which,day,week]=>println!("{}",calendar_alt::grid_with_week(which,day,week)),
        ["--krunner-query",scope,token,generation] if !generation.is_empty()&&generation.len()<=10&&generation.bytes().all(|c|c.is_ascii_digit())=>{let ok=apps::unhex(token).filter(|q|q.chars().count()<=200).map(|q|runner_search::handoff(scope,&q)).unwrap_or(false);println!(r#"{{"ok":{ok}}}"#);},
        ["--search-web",token]=>{
            let value=apps::unhex(token).filter(|q|q.chars().count()<=200).and_then(|q|{
                let pair=search::shortcut(&q).map(|(label,url)|(label.to_owned(),url)).or_else(||search::as_url(&q).map(|url|("Открыть в браузере".into(),url)))?;
                let authority=pair.1.split_once("://")?.1.split(['/','?','#']).next()?;
                if authority.contains('@')||pair.1.chars().any(|c|c.is_control()){return None}
                Some(format!(r#"{{"label":{},"url":{}}}"#,json::string(&pair.0),json::string(&pair.1)))
            });println!("{}",value.unwrap_or("null".into()));
        },
        ["--calendar-file",token,from,to] => println!("{}",calendar_io::list(token,from,to)),
        ["--calendar-file",token,from,to,nonce] if !nonce.is_empty()&&nonce.len()<=32&&nonce.bytes().all(|b|b.is_ascii_digit()) => println!("{}",calendar_io::list(token,from,to)),
        ["--calendar-subscriptions",from,to] => println!("{}",calendar_subscription::sample(&config_path("calendar-subscriptions.json"),from,to)),
        ["--calendar-subscriptions",from,to,nonce] if !nonce.is_empty()&&nonce.len()<=32&&nonce.bytes().all(|b|b.is_ascii_digit()) => println!("{}",calendar_subscription::sample(&config_path("calendar-subscriptions.json"),from,to)),
        ["--quickadd",token,today,page] => {
            let item=apps::unhex(token).filter(|q|q.chars().count()<=300).and_then(|q|quickadd::parse(&q,date::Date::parse(today).filter(|d|(1900..=2200).contains(&d.y))?,date::Date::parse(page).filter(|d|(1900..=2200).contains(&d.y))?));
            println!("{}", item.map(|v|format!(r#"{{"title":{},"day":{},"minutes":{}}}"#,json::string(&v.title),json::string(&v.day.key()),v.minutes.map(|n|n.to_string()).unwrap_or("null".into()))).unwrap_or("null".into()));
        },
        ["--timer-text",token] => {
            let v=apps::unhex(token).filter(|q|q.chars().count()<=100).and_then(|q|quickadd::timer(&q).or_else(||quickadd::duration(&q)));
            println!("{}",v.map(|n|n.to_string()).unwrap_or("null".into()));
        },
        ["--datesum",token,today] => {
            let v=apps::unhex(token).filter(|q|q.chars().count()<=200).and_then(|q|quickadd::sum(&q,date::Date::parse(today).filter(|d|(1900..=2200).contains(&d.y))?));
            println!("{}",v.map(|v|match v{quickadd::Sum::Day(d)=>json::string(&d.key()),quickadd::Sum::Days(n)=>json::string(&format!("{} дн.",n))}).unwrap_or("null".into()));
        },
        ["--calc", token] => {let v=apps::unhex(token).and_then(|q|calc::eval(&q,true,false)); println!("{}",v.map(|v|json::string(&calc::show(v,true))).unwrap_or("null".into()));},
        ["--prefs-export",path,data]=>println!("{}",prefs::export(path,data)),
        ["--prefs-import",path]=>println!("{}",prefs::import(path)),
        ["--steam"]=>println!("{}",steam::list(None)),
        ["--steam-search",token]=>if let Some(q)=apps::unhex(token){println!("{}",steam::list(Some(&q)))}else{return ExitCode::from(2)},
        ["--steam-launch",id]=>if let Err(e)=steam::launch(id){eprintln!("{e}");return ExitCode::FAILURE;},
        ["--apps"] => println!("{}",apps::list(None)),
        ["--search-learned",token]=>if let Some(q)=apps::unhex(token){let habits=habits::Habits::load(&config_path("habits.json"));println!("{}",apps::ranked(Some(&q),Some(&habits)))}else{return ExitCode::from(2)},
        ["--habit-learn",token,query]=>println!(r#"{{"ok":{}}}"#,apps::unhex(query).is_some_and(|q|apps::learn(token,&q,&config_path("habits.json")))),
        ["--habit-clear"]=>{let p=config_path("habits.json");let ok=if p.exists(){std::fs::symlink_metadata(&p).is_ok_and(|m|m.is_file())&&std::fs::remove_file(p).is_ok()}else{true};println!(r#"{{"ok":{ok}}}"#)},
        ["--search", token] => if let Some(q)=apps::unhex(token){println!("{}",apps::list(Some(&q)))}else{return ExitCode::from(2)},
        ["--app-pin-drop", token] => println!("{}",apps::pin_drop(token)),
        ["--app-reveal", token] => println!("{}", if apps::reveal(token) {r#"{"ok":true}"#} else {r#"{"ok":false}"#}),
        ["--app-manager"] => println!("{}", if apps::package_manager() {r#"{"ok":true}"#} else {r#"{"ok":false}"#}),
        ["--launch", token] => if let Err(e)=apps::launch(token){eprintln!("{e}");return ExitCode::FAILURE;},
        ["--wallpaper",screen] => println!("{}",wallpaper::sample(screen)),
        ["--removable"] => println!("{}",devices::removable()),
        ["--external-brightness"] => println!("{}",external_brightness::list()),
        ["--external-brightness-set",token,pct] => println!("{}",external_brightness::set(token,pct)),
        ["--external-brightness-settings"] => println!("{}",external_brightness::settings()),
        ["--bluetooth-battery"] => println!("{}",devices::bluetooth()),
        ["--connectivity-state",which] => println!("{}",connectivity::state(which)),
        ["--wifi-profile",uuid,want] => println!("{}",connectivity::wifi_profile(uuid,want)),
        ["--tray"] => println!("{}",tray::list()),
        ["--tray-action",token,kind,x,y] => println!("{}",tray::action(token,kind,x,y)),
        ["--tray-menu",token,parent] => println!("{}",tray::menu(token,parent)),
        ["--tray-event",token,id] => println!("{}",tray::event(token,id)),
        ["--capsule-privacy"] => println!("{}",capsule::sample()),
        ["--volume-state"] => println!("{}",controls::volume_state()),
        ["--primary-calendar",which,anchor,delta] => println!("{}",calendar_alt::primary(which,anchor,delta)),
        ["--primary-calendar",which,anchor,delta,week] => println!("{}",calendar_alt::primary_with_week(which,anchor,delta,week)),
        ["--markup-save",src,dst,w,h,marks] => println!("{}",markup::save(src,dst,w,h,marks)),
        ["--audio"] => println!("{}",audio::sample()),
        ["--bar-volume-step",dir] => println!("{}",audio::wheel_volume(dir)),
        ["--audio-action",rest @ ..] => if let Err(e)=audio::action(rest){eprintln!("{e}");return ExitCode::FAILURE;},
        ["--quick-layout"] => println!("{}",keyboard::state()),
        ["--quick-layout-set",index,token] => println!("{}",keyboard::set(index,token)),
        ["--quick-nightlight-capability"] => println!("{}",keyboard::nightlight_toggle_capability()),
        ["--quick-nightlight-toggle"] => println!("{}",keyboard::nightlight_toggle()),
        ["--quick-nightlight"] => println!("{}",keyboard::nightlight()),
        ["--quick-extra"] => println!("{}",quick_extra::state()),
        ["--quick-profile",kind,uuid,want] => println!("{}",quick_extra::profile(kind,uuid,want)),
        ["--quick-radio",want] => println!("{}",quick_extra::radio_set(want)),
        ["--quick-native",which] => println!("{}",quick_extra::native(which)),
        ["--storage"] => println!("{}",removable::state()),
        ["--storage-action",kind,token] => println!("{}",removable::action(kind,token)),
        ["--microphone"] => println!("{}",microphone::state()),
        ["--microphone-mute",id,token,mute] => println!("{}",microphone::mute(id,token,mute)),
        ["--desktop-action",rest @ ..] => println!("{}",desktop_pager::action(rest)),
        ["--window-move",uuid,pid,output] => println!("{}",window_output::move_window(uuid,pid,output)),
        ["--taskmanager"] => println!("{}",taskmanager::list(false)),
        ["--taskmanager-resources"] => println!("{}",taskmanager::list(true)),
        ["--startups"] => println!("{}",taskmanager::startups()),
        ["--startups-native"] => println!("{}",taskmanager::open_startups()),
        ["--taskmanager-terminate",pid,start] => println!("{}",taskmanager::terminate(pid,start)),
        ["--startup-set",token,state] => println!("{}",taskmanager::startup_set(token,state)),
        ["--controls"] => println!("{}",controls::status()),
        ["--controls-panel",mask] => if let Some(s)=mask.parse::<u8>().ok().and_then(controls::panel_status){println!("{}",s)}else{return ExitCode::from(2)},
        ["--alert",token] => if let Some(title)=apps::unhex(token){controls::alert(&title)}else{return ExitCode::from(2);},
        ["--alert",token,nonce] if nonce.len()==32&&nonce.bytes().all(|b|b.is_ascii_hexdigit()) => if let Some(title)=apps::unhex(token){controls::alert(&title)}else{return ExitCode::from(2);},
        ["--clipboard-history"] => println!("{}",desk::clipboard()),
        ["--clipboard-pins"] => println!("{}",desk::clipboard_pins()),
        ["--clipboard-pin",index,fp,consent] => println!("{}",desk::clipboard_pin(index,fp,consent)),
        ["--clipboard-unpin",id] => println!("{}",desk::clipboard_unpin(id)),
        ["--clipboard-pinned-text",id] => println!("{}",desk::clipboard_pinned_text(id)),
        ["--clipboard-wallet-status"] => println!("{}",desk::clipboard_wallet_status()),
        ["--clipboard-wallet-status",generation] if generation.parse::<u32>().is_ok()=>println!("{}",desk::clipboard_wallet_status()),
        ["--clipboard-wallet-pins",consent] => println!("{}",desk::clipboard_wallet_pins(consent)),
        ["--clipboard-wallet-pins",consent,generation] if generation.parse::<u32>().is_ok()=>println!("{}",desk::clipboard_wallet_pins(consent)),
        ["--clipboard-wallet-pin",index,fp,consent] => println!("{}",desk::clipboard_wallet_pin(index,fp,consent)),
        ["--clipboard-wallet-unpin",id,consent] => println!("{}",desk::clipboard_wallet_unpin(id,consent)),
        ["--clipboard-wallet-text",id,consent] => println!("{}",desk::clipboard_wallet_text(id,consent)),
        ["--clipboard-text",index,fp] => println!("{}",desk::clipboard_text(index,fp)),
        ["--clipboard-preview",index,fp,nonce] if nonce.parse::<u32>().is_ok() => println!("{}",desk::clipboard_preview(index,fp)),
        ["--clipboard-qr",index,fp,nonce] if nonce.parse::<u32>().is_ok() => println!("{}",desk::clipboard_qr(index,fp)),
        ["--qr",token] => println!("{}",desk::qr_code(token)),
        ["--ocr",token] => println!("{}",desk::ocr(token)),
        ["--screenshots",token] => println!("{}",desk::screenshots(token)),
        ["--downloads"] | ["--downloads-watch"] => println!("{}",desk::downloads()),
        ["--idle"] => println!("{}",desk::idle()),
        ["--weather"] => println!("{}",feeds::weather(&config_path("weather.json"))),
        ["--github"] => println!("{}",feeds::github(&config_path("github.json"))),
        ["--github-calendar"] => println!("{}",github_calendar::sample(&config_path("github-calendar.json"))),
        ["--ai-status"] => println!("{}",ai_status::sample(&config_path("ai-status.json"))),
        ["--ai-targets",source] => println!("{}",ai_targets::list(source)),
        ["--ai-targets",source,generation] if generation.parse::<u32>().is_ok() => println!("{}",ai_targets::list(source)),
        ["--ai-target-open",source,id,action] => println!("{}",ai_targets::open(source,id,action)),
        ["--ai-target-export",source,dest] => println!("{}",ai_targets::export(source,dest)),
        ["--quotas"] => println!("{}",quotas::sample(&config_path("quotas.json"))),
        ["--geocode",token] => if let Some(q)=apps::unhex(token){println!("{}",feeds::geocode(&config_path("weather.json"),&q))}else{return ExitCode::from(2)},
        ["--limits"] => println!("{}",controls::limits()),
        ["--action",a] => if let Err(e)=controls::action(a,None){eprintln!("{e}");return ExitCode::FAILURE;},
        ["--action",a,v] => if let Err(e)=controls::action(a,Some(v)){eprintln!("{e}");return ExitCode::FAILURE;},
        ["--ai-discover",dir,nonce] if nonce.parse::<u32>().is_ok() => println!("{}",catalogs::ai_discover(dir)),
        ["--ai-discovered-sample",dir,ids,nonce] if nonce.parse::<u32>().is_ok() => println!("{}",catalogs::ai_sample(dir,ids)),
        ["--lyric-discover",dir,title,artist,len,nonce] if nonce.parse::<u32>().is_ok() => println!("{}",catalogs::lyric_discover(dir,title,artist,len)),
        ["--lyric-catalog-load",dir,id,title,artist,len,nonce] if nonce.parse::<u32>().is_ok() => println!("{}",catalogs::lyric_load(dir,id,title,artist,len)),
        ["--lyrics",token] => println!("{}",media::lyrics(token)),
        ["--lyrics",token,generation] if generation.len()<=10&&generation.parse::<u32>().is_ok() => println!("{}",media::lyrics(token)),
        ["--media-seek",value,player,owner,track] => if let Err(e)=media::target_seek(value,player,owner,track){eprintln!("{e}");return ExitCode::FAILURE;},
        ["--media-volume",value,player,owner] => if let Err(e)=media::target_volume(value,player,owner){eprintln!("{e}");return ExitCode::FAILURE;},
        ["--wave"] => println!("{}",wave::sample()),
        ["--media"] => println!("{}", media::sample().to_json()),
        ["--media",player,excludes] => println!("{}", media::selected_sample(player,excludes).to_json()),
        ["--media-action", action, player, owner] => {
            if let Err(e) = media::target_action(action,player,owner) {
                eprintln!("{e}");return ExitCode::FAILURE;
            }
        }
        ["--version"] => println!("smooth-kde-core {}", env!("CARGO_PKG_VERSION")),
        ["--help"] | [] => println!("Smooth Plasma core v{}\n--metrics: JSON CPU/RAM/network/battery/GPU\n--media [PLAYER_HEX EXCLUDES_HEX]: JSON exact session MPRIS playback\n--media-action play-pause|next|previous PLAYER_HEX OWNER_HEX\n--apps / --search HEX / --launch HEX\n--controls / --action ACTION [VALUE] / --limits\n--version",env!("CARGO_PKG_VERSION")),
        _ => { eprintln!("Unknown option. See --help"); return ExitCode::from(2); }
    };
    let _ = result;
    ExitCode::SUCCESS
}
