// SPDX-License-Identifier: GPL-3.0-only
.pragma library

function tokens(s){
    return String(s||"").toLocaleLowerCase().replace(/ё/g,"е").replace(/[^a-z0-9_\u0400-\u04ff]+/g," ").trim().split(/\s+/).filter(Boolean)
}
function matches(query,entries){
    const words=tokens(String(query).slice(0,120))
    if(!words.length)return []
    return entries.map((e,i)=>{
        const title=tokens(e.label).join(" "),all=tokens([e.label,e.section,e.aliases].join(" ")).join(" ")
        return {entry:e,score:words.every(w=>all.includes(w))?words.filter(w=>title.includes(w)).length:-1,index:i}
    }).filter(e=>e.score>=0).sort((a,b)=>b.score-a.score||a.index-b.index).slice(0,18).map(e=>e.entry)
}
// Explicit Smooth-only defaults. No data stores, private opt-ins, account paths,
// custom names, session timers, pins, tray preferences, or OS values.
function defaults(group){
    const groups={
        appearance:{themeMode:"auto",autoAccent:false,accent:"#a88bff",glassOpacity:62,glassCorners:100,glassBorderMode:"normal",glassShadowStrength:0,animate:true,animationSpeed:"normal",calmMotion:false,wallpaperTint:false,glassMode:"live",macTypography:false,smoothTypeface:"",highContrast:false,respectPowerSaver:true},
        islands:{islandLayout:'["ai","cpu","ram","clock","layout","pill","dock","tray","disk"]',islandGroupMode:false,islandGroups:"{}",barWheelMode:"none",panelMeterMode:"full",gpuMeterMode:"load",gpuMeterDevice:""},
        clock:{clockDisplayMode:"24",clockSeconds:false,clockDateMode:"current",clockDateBelow:true,clockCalendarStandalone:false,idlePillMode:"current",statusBatteryPercent:"always",statusClock:true,statusWeather:true,statusNetwork:true,statusSound:true,statusBattery:true,statusBatteryWithWeather:false,statusMicrophone:false,statusCamera:false},
        dock:{dockTrashEnabled:false,dockMiddleClose:false,dockWheelCycle:true,dockSeparateWindows:false,desktopWheelSwitch:false,desktopClickOverview:false,dockWheelVolume:false,dockGroupCycle:false,tasksForScreen:false},
        quick:{mainTilePrefs:'["wifi","bluetooth","audio","power","quiet","focus","theme","screenshot"]',extraTilePrefs:'["vpn","hotspot","radio","nightlight","devices","keyboard","microphone"]'},
        capsule:{mediaPillProgress:true,mediaPillKeys:true,notifyPillApp:false,notifyPillSeconds:15,notifyPillPosition:"pill",notificationSuppressFullscreen:false},
        start:{appDisplayMode:"tiles",startSize:"normal",startBrowseMode:"categories",startButtonStyle:"squares",startButtonPicture:"",startPlacement:"middle"},
        calendar:{primaryCalendar:"gregorian",altCalendar:"off",calendarWeekStart:"monday",calendarLeadMinutes:5}
    }
    return Object.prototype.hasOwnProperty.call(groups,group)?groups[group]:null
}
function differs(config,group){
    const d=defaults(group)
    return !!d&&Object.keys(d).some(k=>config[k]!==d[k])
}
function restore(config,group){
    const d=defaults(group)
    if(!d)return false
    const keys=Object.keys(d),old={}
    for(const k of keys){if(typeof config[k]!==typeof d[k])return false;old[k]=config[k]}
    try{
        for(const k of keys)config[k]=d[k]
        if(keys.every(k=>config[k]===d[k]))return true
        for(const k of keys)config[k]=old[k]
        return false
    }catch(e){try{for(const k of keys)config[k]=old[k]}catch(ignored){};return false}
}
