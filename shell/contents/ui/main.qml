// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Window
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import QtQuick.Dialogs as QD
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as Plasma5Support
import org.kde.taskmanager as Tasks
import "VisualMath.js" as Visual
import "AiQuotaLogic.js" as Quota
import "StartMenuLogic.js" as StartMenu
import "ClockPillLogic.js" as ClockPill
import "MeterDisplayLogic.js" as Meter
import "BatteryRings.js" as BatteryRings
import "DockMetrics.js" as DockMetrics
import "IslandGroupLogic.js" as IslandGroups
import "BarWheelLogic.js" as BarWheel
import "SettingsSearchLogic.js" as SettingsSearch
import "ScreenTimeLogic.js" as ScreenTimeLogic
import "NotificationRules.js" as NotificationRules
import "NotificationDisplay.js" as NotificationDisplay
import "NotificationBannerLogic.js" as NotificationBannerLogic
import "CalendarReminderLogic.js" as CalendarReminderLogic
import "SmoothLanguage.js" as SmoothLanguage
import "CalendarWeekLogic.js" as CalendarWeek
import "WeatherData.js" as WeatherData
import "MusicSearch.js" as MusicSearch
import "LyricAssociation.js" as LyricAssociation
import "ScreenshotLogic.js" as ScreenshotLogic
import "PollDemand.js" as PollDemand

PlasmoidItem {
 id:root
 Plasmoid.backgroundHints:PlasmaCore.Types.NoBackground
 readonly property var islandDefaults:["ai","cpu","ram","clock","layout","pill","dock","tray","disk"]
 readonly property var islandCatalog:[
   {key:"ai",label:i18n("Лимиты ИИ")},{key:"cpu",label:"CPU"},{key:"ram",label:"RAM"},
   {key:"clock",label:i18n("Часы")},{key:"pill",label:i18n("Капсула")},{key:"dock",label:i18n("Приложения и Пуск")},
   {key:"disk",label:i18n("Свободное место")},{key:"gpu",label:"GPU"},{key:"network",label:i18n("Сеть")},
   {key:"battery",label:i18n("Батарея")},{key:"btbattery",label:i18n("Заряд Bluetooth")},{key:"weather",label:i18n("Погода")},{key:"wallpaper",label:i18n("Обои")},{key:"github",label:"GitHub"},
   {key:"screentime",label:i18n("Экранное время")},{key:"diskio",label:i18n("Скорость диска")},{key:"desktops",label:i18n("Рабочие столы")},{key:"tray",label:i18n("Системный трей")},{key:"showDesktop",label:i18n("Показ рабочего стола")},{key:"layout",label:i18n("Раскладка клавиатуры")}]
 readonly property var islandOrder:cleanIslands(Plasmoid.configuration.islandLayout)
 readonly property bool groupedPlacement:Plasmoid.configuration.islandGroupMode===true
 readonly property string barWheelMode:BarWheel.mode(Plasmoid.configuration.barWheelMode)
 readonly property var islandGroups:IslandGroups.clean(islandOrder,Plasmoid.configuration.islandGroups)
 function setIslandGroup(key,zone){
   if(!groupedPlacement||!islandOrder.includes(key)||!["start","middle","end"].includes(zone))return
   const next=IslandGroups.put(islandGroups,key,zone)
   if(JSON.stringify(next)!==JSON.stringify(islandGroups))Plasmoid.configuration.islandGroups=JSON.stringify(next)
 }
 function applyIslandPreset(mode){
   if(!groupedPlacement||!["windows","middle"].includes(mode))return
   Plasmoid.configuration.islandGroups=JSON.stringify(IslandGroups.preset(islandOrder,mode))
 }
 function dropGroupedIsland(key,x,entries,extent,gap){
   if(!groupedPlacement||!islandEditing||!islandOrder.includes(key))return
   const next=IslandGroups.dropAt(islandGroups,key,x,entries,extent,gap)
   if(JSON.stringify(next)!==JSON.stringify(islandGroups))Plasmoid.configuration.islandGroups=JSON.stringify(next)
 }
 readonly property bool dockTrashEnabled:Plasmoid.configuration.dockTrashEnabled===true
 property string nativePanelHideMode:""
 property bool islandEditing:false
 property bool islandConfigOpen:false
 property bool audioConfigOpen:false
 property bool devicesConfigOpen:false
 property bool extraConfigOpen:false
 property var taskData:({groups:[]})
 property var startupData:({items:[]})
 property string taskResult:""

 property bool mainTileConfigOpen:false
 property string connectivityMode:""
 function openConnectivity(mode){if(!["wifi","bluetooth"].includes(mode)||page!==2||!flyoutOpen)return;connectivityMode=connectivityMode===mode?"":mode;if(connectivityMode)settingsScrollTo(connectivityPaneLoader)}
 readonly property var mainTileCatalog:[{key:"wifi",label:"Wi-Fi"},{key:"bluetooth",label:"Bluetooth"},{key:"audio",label:i18n("Звук")},{key:"power",label:i18n("Питание")},{key:"quiet",label:i18n("Не беспокоить")},{key:"focus",label:i18n("Фокус")},{key:"theme",label:i18n("Тема")},{key:"screenshot",label:i18n("Снимок")},{key:"project",label:i18n("Дисплеи")}]
 readonly property var mainTileOrder:cleanMainTiles(Plasmoid.configuration.mainTilePrefs)
 function cleanMainTiles(raw){let a;try{a=JSON.parse(String(raw))}catch(e){a=null}if(!Array.isArray(a))a=mainTileCatalog.filter(x=>x.key!=="project").map(x=>x.key);return a.filter((k,i)=>mainTileCatalog.some(x=>x.key===k)&&a.indexOf(k)===i)}
 function mainTileToggle(k,on){let a=mainTileOrder.filter(x=>x!==k);if(on)a.push(k);Plasmoid.configuration.mainTilePrefs=JSON.stringify(a)}
 function mainTileMove(k,delta){let a=mainTileOrder.slice(),i=a.indexOf(k),j=i+delta;if(i>=0&&j>=0&&j<a.length){[a[i],a[j]]=[a[j],a[i]];Plasmoid.configuration.mainTilePrefs=JSON.stringify(a)}}

 property var keyboardStatus:({available:false,current:null,layouts:[]})
 readonly property var activeLayout:keyboardStatus.layouts.find(x=>x.index===keyboardStatus.current)??null
 function cycleLayout(step){
   if(!keyboardStatus.available||keyboardStatus.layouts.length<2)return
   const rows=keyboardStatus.layouts,pos=rows.findIndex(x=>x.index===keyboardStatus.current)
   const row=rows[(pos+step+rows.length)%rows.length]
   if(row&&Number.isInteger(row.index)&&row.index>=0&&row.index<64&&/^[a-f0-9]{16}$/.test(row.token))request("--quick-layout-set "+row.index+" "+row.token)
 }
 Timer{interval:3000;running:root.visible&&root.islandOrder.includes("layout");repeat:true;triggeredOnStart:true;onTriggered:root.request("--quick-layout")}

 property bool trayConfigOpen:false
 property var privacyStatus:({microphone:"unknown",camera:"unknown"})
 readonly property bool privacyActive:Plasmoid.configuration.privacyIndicators&&(privacyStatus.microphone==="active"||privacyStatus.camera==="active")
 property var lastVolume:null
 property double volumeUntil:0
 property string volumeLabel:""
 readonly property bool volumeActive:Plasmoid.configuration.volumePill&&volumeUntil>now.getTime()
 readonly property var nextPillEvent: {
   const t=now.getTime()
   const arr=events.map(e=>({at:e.at,title:e.title,link:""})).concat(reminderFeed.enabledFeed?reminderFeed.rows:externalEvents.filter(e=>!e.all_day).map(e=>({at:new Date(e.start).getTime(),title:e.title,link:CalendarReminderLogic.meeting(e.link)})))
   return arr.filter(e=>Number.isFinite(e.at)&&e.at>=(e.link?t-300000:t)&&e.at-t<=3600000).sort((a,b)=>a.at-b.at)[0]??null
 }
 readonly property bool meetingPillActive:!!nextPillEvent&&!!nextPillEvent.link&&!remaining&&!focusRemaining&&!focusBreakRemaining&&!privacyActive&&!volumeActive&&!notificationPillActive&&!screenshotActive&&!downloadActive
 function joinMeeting(uri){const safe=CalendarReminderLogic.meeting(uri);if(safe)Qt.openUrlExternally(safe)}
 CalendarReminderFeed{id:reminderFeed;binary:root.binary;enabledFeed:Plasmoid.configuration.calendarExternalReminders;file:root.calendarFile;remote:root.subscriptionEnabled;now:root.now}
 property var reminderSeen:({})
 function remindEvents(){
   const result=CalendarReminderLogic.collect(now.getTime(),Plasmoid.configuration.calendarLeadMinutes,events,reminderFeed.rows,reminderSeen,x=>Qt.md5(x))
   if(result.localChanged){events=result.local;saveEvents()}
   if(JSON.stringify(result.seen)!==JSON.stringify(reminderSeen)){
     reminderSeen=result.seen;Plasmoid.configuration.calendarReminderSeen=JSON.stringify(reminderSeen)
   }
   for(const event of result.due)request("--alert "+hex(event.title)+" "+event.key)
 }
 function volumeEvent(s){
   if(!s||!Number.isFinite(s.volume)||typeof s.muted!=="boolean"){lastVolume=null;return}
   if(lastVolume&&(Math.abs(lastVolume.volume-s.volume)>=.5||lastVolume.muted!==s.muted)){
      volumeLabel=s.muted?i18n("Без звука"):Math.round(s.volume)+"%";volumeUntil=Date.now()+4500
   }
   lastVolume={volume:s.volume,muted:s.muted}
 }
 Timer{interval:2000;running:root.visible&&Plasmoid.configuration.volumePill;repeat:true;triggeredOnStart:true;onTriggered:root.request("--volume-state")}
 Timer{interval:5000;running:root.visible&&Plasmoid.configuration.privacyIndicators;repeat:true;triggeredOnStart:true;onTriggered:root.request("--capsule-privacy")}
 // Match every higher-priority branch of pillIcon/pillTitle/pillDetail.
 readonly property bool mediaPillActive:media.available&&!remaining&&!focusRemaining&&!focusBreakRemaining&&!privacyActive&&!volumeActive&&!notificationPillActive&&!screenshotActive&&!downloadActive&&!nextPillEvent&&!meetingPillActive&&!updateActive&&aiWaiting===0&&!aiCompletionActive
 property double mediaSampledAt:0
 readonly property string clockMode:ClockPill.timeMode(Plasmoid.configuration.clockDisplayMode)
 readonly property string clockDateMode:ClockPill.dateMode(Plasmoid.configuration.clockDateMode)
 readonly property string clockTimeText:ClockPill.timeText(now,Qt.locale(),clockMode,Plasmoid.configuration.clockSeconds,Locale.ShortFormat)
 readonly property string clockDateText:ClockPill.dateText(now,Qt.locale(),clockDateMode,Locale.ShortFormat)
 readonly property string clockFullDate:now.toLocaleDateString(Qt.locale(),"dddd d MMMM yyyy")
 readonly property string panelMeterMode:Meter.mode(Plasmoid.configuration.panelMeterMode)
 readonly property string gpuMeterMode:Meter.gpuMode(Plasmoid.configuration.gpuMeterMode)
 readonly property string gpuMeterDevice:Plasmoid.configuration.gpuMeterDevice||""
 readonly property string statusBatteryMode:Meter.batteryMode(Plasmoid.configuration.statusBatteryPercent)
 readonly property bool batteryPercentVisible:Meter.batteryTextVisible(stats.battery,statusBatteryMode)
 readonly property var gpuMeter:Meter.gpu(stats,gpuMeterDevice,gpuMeterMode)
 readonly property string gpuMeterNumber:gpuMeterMode==="temperature"?Meter.degree(gpuMeter.temp):Meter.percentText(gpuMeter.value)
 readonly property string gpuMeterDetail:gpuMeterMode==="memory"&&gpuMeter.memory?Meter.gib(gpuMeter.memory.used)+" / "+Meter.gib(gpuMeter.memory.total)+" GiB":""
 readonly property string gpuMeterTip:"GPU · "+(gpuMeter.card?gpuMeter.card+" · ":"")+(gpuMeterMode==="temperature"?i18n("Температура"):gpuMeterMode==="memory"?i18n("Видеопамять"):i18n("Нагрузка"))+" · "+gpuMeterNumber+(gpuMeterDetail?" · "+gpuMeterDetail:"")
 readonly property string diskMeterText:Meter.bytes(ctl.disk_free_gib)===null?"—":Math.round(ctl.disk_free_gib)+" "+i18n("ГБ")
 readonly property bool clockHasWeather:Plasmoid.configuration.statusWeather!==false&&weather.available
 readonly property var clockBatteryData:Meter.clockBattery(stats)
 readonly property bool calendarHasBattery:Plasmoid.configuration.statusBattery!==false&&clockBatteryData.present
 readonly property bool clockHasBattery:calendarHasBattery&&(!clockHasWeather||Plasmoid.configuration.statusBatteryWithWeather!==false)
 readonly property string clockStatusText:clockHasWeather?WeatherData.degrees(weather.temperature,Plasmoid.configuration.weatherUnits,true):""
 readonly property string clockBatteryTip:i18n("Батарея")+" · "+Meter.percentText(clockBatteryData.value)+" · "+metricBatteryStatus(clockBatteryData.status)
 readonly property bool clockMicActive:Plasmoid.configuration.statusMicrophone===true&&Plasmoid.configuration.privacyIndicators&&privacyStatus.microphone==="active"
 readonly property bool clockCamActive:Plasmoid.configuration.statusCamera===true&&Plasmoid.configuration.privacyIndicators&&privacyStatus.camera==="active"
 readonly property int clockStatusExtra:(clockMicActive?26:0)+(clockCamActive?26:0)
 readonly property bool statusClock:Plasmoid.configuration.statusClock!==false
 function gpuMeterChoices(){const rows=[{key:"",label:i18n("По умолчанию")}];if(Array.isArray(stats.gpus))for(const g of stats.gpus){if(typeof g.id==="string")rows.push({key:g.id,label:(g.model||g.id)})}if(gpuMeterDevice&&!rows.some(v=>v.key===gpuMeterDevice))rows.push({key:gpuMeterDevice,label:gpuMeterDevice+" · "+i18n("Недоступно")});return rows}
 readonly property bool clockWide:statusClock&&(clockMode!=="24"||Plasmoid.configuration.clockSeconds||(!Plasmoid.configuration.clockDateBelow&&clockDateMode!=="off")||clockDateMode==="full")
 property bool clockCalendarOnly:false
 function openClock(){
   if(!Plasmoid.configuration.clockCalendarStandalone){openPage(1);return}
   if(flyoutOpen&&page===1&&clockCalendarOnly){flyoutOpen=false;return}
   page=1;clockCalendarOnly=true;message="";notificationOpen=false;flyoutOpen=true;Qt.callLater(()=>{if(clockCalendarOnly&&homeScroll.contentItem)homeScroll.contentItem.contentY=0})
 }
 readonly property string idleMode:ClockPill.restMode(Plasmoid.configuration.idlePillMode)
 // Mirror exactly the existing non-idle priority predicates below. Never hide active UI.
 readonly property bool pillBusy:ClockPill.active([remaining,focusRemaining,focusBreakRemaining,privacyActive,volumeActive,notificationEventActive,screenshotActive,downloadActive,nextPillEvent,updateActive,aiWaiting>0,aiCompletionActive,media.available])
 readonly property bool idlePillHidden:!pillBusy&&idleMode==="hidden"
 readonly property bool idlePillDot:!pillBusy&&idleMode==="dot"&&!islandEditing
 readonly property string idleGreeting:{const k=ClockPill.greetingKind(now);return k==="morning"?i18n("Доброе утро"):k==="day"?i18n("Добрый день"):k==="evening"?i18n("Добрый вечер"):i18n("Доброй ночи")}
 readonly property string idleWeatherDate:now.toLocaleDateString(Qt.locale(),"ddd d MMM")
 readonly property string idleTitle:idleMode==="greeting"?idleGreeting:idleMode==="words"?(ClockPill.words(Plasmoid.configuration.idlePillWords)||idleGreeting):idleMode==="date"?idleWeatherDate:idleMode==="weather"?(ClockPill.hasWeather(weather)?WeatherData.degrees(weather.temperature,Plasmoid.configuration.weatherUnits,true):idleWeatherDate):i18n("Smooth")
 readonly property string idleDetail:idleMode==="weather"&&ClockPill.hasWeather(weather)?idleWeatherDate:i18n("Домашняя панель")
 readonly property string idleIcon:idleMode==="date"||(idleMode==="weather"&&!ClockPill.hasWeather(weather))?"view-calendar":idleMode==="weather"?"weather-clear":"view-dashboard"
 readonly property string pillIcon:remaining||focusRemaining||focusBreakRemaining?"chronometer":privacyActive?(privacyStatus.camera==="active"?"camera-web":"audio-input-microphone"):volumeActive?"audio-volume-high":notificationPillActive?(Plasmoid.configuration.notifyPillApp?notificationIcon:"dialog-information"):screenshotActive?"image-x-generic":downloadActive?"folder-downloads":nextPillEvent?"view-calendar":updateActive?"system-software-update":aiWaiting>0?"dialog-question":aiCompletionActive?(aiCompletions.failed?"dialog-warning":"dialog-ok"):media.available?"audio-x-generic":idleIcon
 readonly property string pillTitle:remaining?countdown(remaining):focusRemaining?countdown(focusRemaining):focusBreakRemaining?countdown(focusBreakRemaining):privacyActive?(privacyStatus.camera==="active"?i18n("Камера активна"):i18n("Микрофон активен")):volumeActive?volumeLabel:notificationPillActive?(Plasmoid.configuration.notifyPillApp&&notificationApp?notificationApp+" · "+notificationCount:i18n("Уведомления · %1",notificationCount)):screenshotActive?screenshotNotice.name:downloadActive?downloadNotice.name:nextPillEvent?nextPillEvent.title:updateActive?i18n("Smooth %1",updateInfo.release_version):aiWaiting>0?i18n("ИИ: ожидают ответа %1",aiWaiting):aiCompletionActive?(aiCompletions.failed?i18n("ИИ: завершили %1, ошибок %2",aiCompletions.done,aiCompletions.failed):i18n("ИИ: завершили %1",aiCompletions.done)):media.available?media.title:idleTitle
 readonly property string pillDetail:remaining?i18n("Таймер"):focusRemaining?i18n("Фокус"):focusBreakRemaining?i18n("Перерыв"):privacyActive?i18n("Используется в локальном аудио/видеопотоке"):volumeActive?i18n("Громкость"):notificationPillActive?i18n("Новые уведомления KDE"):screenshotActive?i18n("Снимок готов · перетащить"):downloadActive?i18n("Загрузка завершена"):nextPillEvent?Qt.formatTime(new Date(nextPillEvent.at),"HH:mm"):updateActive?i18n("Локальное обновление доступно"):(aiWaiting>0||aiCompletionActive)?i18n("Локальные данные агентов"):media.available?(media.artist||i18n("Медиаплеер")):idleDetail

 property var btInfo:({available:false,devices:[]})
 readonly property var btRingsVisible:BatteryRings.visible(btInfo,Plasmoid.configuration.btRingSelection,4)
 property var usbInfo:({available:false,devices:[]})
 property bool wallpaperGalleryOpen:false
 function openWallpaperGallery(){
   if(root.flyoutOpen&&root.page===1&&root.wallpaperGalleryOpen){root.wallpaperGalleryOpen=false;return}
   root.clockCalendarOnly=false;root.page=1;root.flyoutOpen=true;root.wallpaperGalleryOpen=true;root.schedulePageRefresh(1)
   Qt.callLater(()=>{if(root.wallpaperGalleryOpen&&homeScroll.contentItem)homeScroll.contentItem.contentY=0})
 }
 readonly property bool wallpaperTintEnabled:Plasmoid.configuration.wallpaperTint
 readonly property string glassMode:Plasmoid.configuration.glassMode||"live"
 readonly property bool panelBlurActive:root.panelAnchor?.blurActive??false
 readonly property bool popupBlurActive:popupBlurLoader.status===Loader.Ready&&popupBlurLoader.item?.blurActive===true
 readonly property bool panelWallpaper:!colors.contrast&&glassMode!=="solid"&&(glassMode==="wallpaper"||powerSaving||!panelBlurActive)
 readonly property bool popupWallpaper:!colors.contrast&&glassMode!=="solid"&&(glassMode==="wallpaper"||powerSaving||(flyoutOpen&&!popupBlurActive))
 readonly property bool sampleWallpaper:wallpaperTintEnabled||panelWallpaper||popupWallpaper
 readonly property string wallpaperPreview:wallpaperSampler.preview

 property string wallpaperFile:""
 readonly property color wallpaperColor:wallpaperTintEnabled&&wallpaperSampler.available?wallpaperSampler.tint:"transparent"
 onWallpaperColorChanged:if(wallpaperTintEnabled)Plasmoid.configuration.wallpaperAccentCache=wallpaperSampler.available?Visual.hex(wallpaperSampler.tint):""
 WallpaperPalette{id:wallpaperSampler;outputAspect:root.screenGeometry.width>0&&root.screenGeometry.height>0?root.screenGeometry.width/root.screenGeometry.height:16/9;localImage:root.wallpaperFile?("file://"+root.wallpaperFile.split("/").map(encodeURIComponent).join("/")):""}
 Timer{interval:30000;running:root.sampleWallpaper;repeat:true;triggeredOnStart:true;onTriggered:root.request("--wallpaper "+root.screen)}
 Timer{interval:15000;running:root.devicesConfigOpen&&root.flyoutOpen&&root.page===2;repeat:true;triggeredOnStart:true;onTriggered:root.request("--removable")}
 Timer{interval:25000;running:(root.visible&&root.islandOrder.includes("btbattery"))||(root.devicesConfigOpen&&root.flyoutOpen&&root.page===2);repeat:true;triggeredOnStart:true;onTriggered:root.request("--bluetooth-battery")}
 onSampleWallpaperChanged:if(!sampleWallpaper)wallpaperFile=""

 function cleanIslands(raw){
   let a;try{a=JSON.parse(String(raw))}catch(e){a=islandDefaults}
   if(!Array.isArray(a))a=islandDefaults
   const allowed=islandCatalog.map(o=>o.key);const unique=[]
   for(const k of a)if(allowed.includes(k)&&!unique.includes(k))unique.push(k)
   if(!unique.includes("dock"))unique.push("dock")
   return unique
 }
 function setIsland(key,enabled){
   if(key==="dock"||!islandCatalog.some(x=>x.key===key))return
   let a=islandOrder.filter(k=>k!==key);if(enabled)a.push(key)
   Plasmoid.configuration.islandLayout=JSON.stringify(a)
 }
 function moveIsland(key,target){
   let a=islandOrder.slice();const from=a.indexOf(key),to=a.indexOf(target)
   if(from<0||to<0||from===to)return
   a.splice(from,1);a.splice(to,0,key);Plasmoid.configuration.islandLayout=JSON.stringify(a)
 }
 function resetIslands(){proposeSettingsReset("islands")}
 property var settingsJumpTarget:null
 function settingsScrollTo(target){
   if(!target||page!==2||!flyoutOpen)return
   settingsJumpTarget=target;settingsJumpTimer.restart()
 }
 Timer{id:settingsJumpTimer;interval:120;repeat:false;onTriggered:{
   const target=root.settingsJumpTarget;root.settingsJumpTarget=null
   if(!target||root.page!==2||!root.flyoutOpen||!target.visible)return
   const flick=settingsScroll.contentItem
   if(!flick||!flick.contentItem)return
   const y=target.mapToItem(flick.contentItem,0,0).y
   flick.contentY=Math.max(0,Math.min(y,Math.max(0,flick.contentHeight-flick.height)))
 }}
 function navigateSettings(key){
   if(page!==2||!flyoutOpen)return
   if(key==="home"||key==="ai"||key==="clipboard"){openPage(key==="home"?1:key==="ai"?3:4);return}
   if(key==="startmenu"){openPage(0);startMenuExpanded=true;return}
   if(key==="reset"){settingsScrollTo(settingsNavigator);return}
   const anchors={appearance:appearanceSettings,typeface:appearanceSettings,islands:settingsIslands,animation:settingsAnimation,clock:settingsClock,status:settingsStatus,panel:settingsPanel,dock:settingsDock,desktop:settingsDesktop,shortcuts:settingsShortcuts,quick:settingsQuick,extras:settingsExtra,audio:settingsAudio,tray:settingsTray,notifications:settingsNotifications,media:settingsMedia,devices:settingsDevices,metrics:settingsMetrics,system:settingsNative,updates:settingsUpdates,backup:settingsBackup,start:settingsStart,privacy:settingsPrivacy}
   if(!Object.prototype.hasOwnProperty.call(anchors,key))return
   if(["islands","animation","panel","dock","desktop","shortcuts"].includes(key))islandConfigOpen=true
   if(key==="status")settingsStatus.expanded=true
   if(key==="quick")mainTileConfigOpen=true
   if(key==="extras")extraConfigOpen=true
   if(key==="audio")audioConfigOpen=true
   if(key==="tray")trayConfigOpen=true
   if(key==="devices")devicesConfigOpen=true
   settingsScrollTo(anchors[key])
 }
 function proposeSettingsReset(group){
   if(page!==2||!flyoutOpen||!SettingsSearch.defaults(group))return
   settingsNavigator.beginReset(group);settingsScrollTo(settingsNavigator)
 }
 function confirmSettingsReset(group){
   if(page!==2||!flyoutOpen||!SettingsSearch.defaults(group))return
   message=SettingsSearch.restore(Plasmoid.configuration,group)?i18n("Настройки раздела восстановлены"):i18n("Не удалось восстановить настройки раздела")
 }

 // The containment may report only panel geometry in standalone/package viewers.
 // Prefer its real available screen, otherwise use the matching native Qt screen.
 readonly property rect popupScreenRect: {
   const area=root.availableScreenRect
   if(area.width>=240&&area.height>=240)return area
   const screens=Qt.application.screens||[]
   const screen=screens[root.screen]||screens[0]
   if(!screen)return area
   return Qt.rect(screen.virtualX||0,screen.virtualY||0,screen.desktopAvailableWidth||screen.width||area.width,screen.desktopAvailableHeight||screen.height||area.height)
 }
 readonly property real motionScale:colors.motionScale
 readonly property bool calmMotion:Plasmoid.configuration.calmMotion
 property var startInventory:[]
 property bool startMenuExpanded:false
 readonly property string startButtonStyle:StartMenu.buttonStyle(Plasmoid.configuration.startButtonStyle)
 readonly property string startButtonPicture:StartMenu.pictureUrl(Plasmoid.configuration.startButtonPicture)
 property string activeStartPlacement:"middle"
 property Item startButtonAnchor:null
 property Item startPillAnchor:null
 readonly property Item nativePopupAnchor:root.page===0?StartMenu.nativeAnchor(activeStartPlacement,panelAnchor,startButtonAnchor,startPillAnchor):panelAnchor
 property bool startPicturePickerActive:false
 QD.FileDialog{
   id:startPicturePicker;title:i18n("Выбрать рисунок кнопки Пуск");fileMode:QD.FileDialog.OpenFile
   nameFilters:["PNG, JPEG, WebP (*.png *.jpg *.jpeg *.webp)"]
   onAccepted:{
     const chosen=StartMenu.pictureUrl(selectedFile)
     if(root.startPicturePickerActive&&root.page===0&&chosen){
       Plasmoid.configuration.startButtonPicture=chosen;Plasmoid.configuration.startButtonStyle="picture"
     }
     root.startPicturePickerActive=false
   }
   onRejected:root.startPicturePickerActive=false
 }
 readonly property var startGeometry:StartMenu.geometry(Plasmoid.configuration.startSize)
 readonly property bool startAlphabet:Plasmoid.configuration.startBrowseMode==="alphabet"
 readonly property var startHiddenIds:StartMenu.hidden(Plasmoid.configuration.startHiddenApps)
 readonly property var startBrowseApps:startInventory.filter(a=>!startHiddenIds.includes(a.id))
 function hideStartApp(id){
   if(!StartMenu.id(id)||startHiddenIds.includes(id)||startHiddenIds.length>=128)return
   Plasmoid.configuration.startHiddenApps=JSON.stringify(StartMenu.setHidden(startHiddenIds,id,true))
   message=i18n("Приложение скрыто только в меню. Поиск и закрепления сохранены.")
 }
 function showStartApp(id){if(StartMenu.id(id)&&startHiddenIds.includes(id))Plasmoid.configuration.startHiddenApps=JSON.stringify(StartMenu.setHidden(startHiddenIds,id,false))}
 function startAppName(id){return startInventory.find(a=>a.id===id)?.name||id}
 function clearStartRecents(){recentApps=[];Plasmoid.configuration.recentApps="[]"}
 readonly property bool startListMode:Plasmoid.configuration.appDisplayMode==="list"
 readonly property bool transparentPanel:Plasmoid.configuration.transparentPanel
 readonly property bool dedicatedSmoothPanel: { const c=Plasmoid.containment;return !!(c&&c.applets&&c.applets.length===1&&c.applets[0].id===Plasmoid.id&&(Plasmoid.formFactor===PlasmaCore.Types.Horizontal||Plasmoid.formFactor===PlasmaCore.Types.Vertical)) }
 // Native Notifications applet is the one explicitly supported companion.
 // It owns KDE's standard banner service; arbitrary third-party applets do
 // not turn a shared panel into a Smooth-owned transparent surface.
 function smoothOwnsPanelBackground(c){
   if(!c||!c.applets||![PlasmaCore.Types.Horizontal,PlasmaCore.Types.Vertical].includes(Plasmoid.formFactor)||c.applets.length<1||c.applets.length>2)return false
   let own=0,nativeNotifications=0
   for(const a of c.applets){if(a.id===Plasmoid.id)own++;else if(a.metaData?.pluginId==="org.kde.plasma.notifications")nativeNotifications++;else return false}
   return own===1&&nativeNotifications===c.applets.length-1
 }
 property var smoothPanelOwner:null
 property int smoothPanelOriginalHints:-1
 function restorePanelBackground(){
   if(smoothPanelOwner&&smoothPanelOriginalHints>=0&&smoothPanelOwner.backgroundHints===PlasmaCore.Types.NoBackground)smoothPanelOwner.backgroundHints=smoothPanelOriginalHints
   smoothPanelOwner=null;smoothPanelOriginalHints=-1
 }
 function applyPanelBackground(){
   const c=Plasmoid.containment
   const dedicated=root.smoothOwnsPanelBackground(c)
   if(transparentPanel&&dedicated){
      if(smoothPanelOwner!==c){restorePanelBackground();smoothPanelOwner=c;smoothPanelOriginalHints=c.backgroundHints}
      c.backgroundHints=PlasmaCore.Types.NoBackground
   }else restorePanelBackground()
 }
 onTransparentPanelChanged:Qt.callLater(root.applyPanelBackground)
 Connections{target:Plasmoid.containment;ignoreUnknownSignals:true;function onAppletsChanged(){Qt.callLater(root.applyPanelBackground)}}
 Component.onDestruction:restorePanelBackground()
 ThemePalette{id:colors}
 preferredRepresentation:fullRepresentation
 toolTipMainText:""
 toolTipSubText:""
 Connections{target:Plasmoid;ignoreUnknownSignals:true;function onActivated(){root.openPage(0)}}
 property bool flyoutOpen:false
 property bool popupVisible:false
 // The Wayland popup may need a native first frame before the compositor
 // can show it. Start the decorative transition only after that frame.
 property bool popupVisualOpen:false
 function popupFirstFrame(){if(root.popupVisible&&root.flyoutOpen&&!root.popupVisualOpen){popupFirstFrameFallback.stop();root.popupVisualOpen=true}}
 Timer{id:popupFirstFrameFallback;interval:400;repeat:false;onTriggered:root.popupFirstFrame()}
 Connections{target:flyout.Window.window;ignoreUnknownSignals:true;function onFrameSwapped(){if(root.popupVisible&&root.flyoutOpen&&!root.popupVisualOpen)root.popupFirstFrame()}}
 // Keep opening feedback on the current frame; expensive refreshes follow it.
 readonly property int popupOpenMs:Math.round((calmMotion?180:250)*motionScale)
 readonly property int popupFadeMs:Math.round(105*motionScale)
 readonly property int responsiveHopMs:calmMotion?0:Math.round(Math.min(340,motion.hop*.68)*motionScale)
 Timer{id:pageRefreshTimer;interval:48;repeat:false;property int targetPage:-1;onTriggered:if(root.flyoutOpen&&root.page===targetPage)root.refreshOpenPage(targetPage)}
 // App inventory is only local installed desktop metadata already used by Start.
 // Prewarm once after shell startup; do not preload recents, clipboard or user files.
 Timer{id:appInventoryPrewarm;interval:850;running:root.visible;repeat:false;onTriggered:if(root.startInventory.length===0&&!root.query.trim())root.request("--apps")}

 property Item panelAnchor:null
 FontLoader{id:inter;source:Plasmoid.configuration.macTypography?Qt.resolvedUrl("../fonts/InterVariable.ttf"):""}
 readonly property color accent:colors.accentColor
 readonly property real alphaGlass:Math.min(.95,Math.max(.2,Plasmoid.configuration.glassOpacity/100))
 readonly property bool powerSaving:Plasmoid.configuration.respectPowerSaver&&ctl?.power==="power-saver"
 // Poll only features with an on-screen consumer. Full settings remains unchanged.
 readonly property string metricDemand:PollDemand.metrics(islandOrder,visible,flyoutOpen&&page===2,Plasmoid.configuration.statusBattery!==false,flyoutOpen&&page===1)
 readonly property string controlsDemand:PollDemand.controls(islandOrder,visible,flyoutOpen&&page===2,Plasmoid.configuration.statusSound!==false,Plasmoid.configuration.respectPowerSaver===true,barWheelMode)
 readonly property bool mediaDemand:PollDemand.media(islandOrder,visible,flyoutOpen&&page===1&&!clockCalendarOnly,Plasmoid.configuration.lyricCatalogAuto===true&&lyricCatalogDirectory.length>0)
 property int metricPollEpoch:0
 property int controlsPollEpoch:0
 property int mediaPollEpoch:0
 onMetricDemandChanged:{metricPollEpoch++;Qt.callLater(root.requestMetrics)}
 onControlsDemandChanged:{controlsPollEpoch++;Qt.callLater(root.requestControls)}
 onMediaDemandChanged:{mediaPollEpoch++;if(mediaDemand)Qt.callLater(root.requestMedia)}
 function requestMetrics(){if(metricDemand)request(metricDemand)}
 function requestControls(){if(controlsDemand)request(controlsDemand)}

 readonly property bool animated:Plasmoid.configuration.animate && Kirigami.Units.longDuration > 0&&!powerSaving
 property var updateInfo:({available:false})
 property double updateUntil:0
 readonly property bool updateActive:updateInfo.available&&updateInfo.update_available&&updateUntil>now.getTime()
 readonly property string updateCmd:{
   const path=decodeURIComponent(Qt.resolvedUrl("../tools/local-update.py").toString().replace(/^file:\/\//,""))
   return "/usr/bin/python3 '"+path.replace(/'/g,"'\\''")+"' check-config"
 }
 function checkLocalUpdate(){if(!updateEngine.connectedSources.includes(updateCmd))updateEngine.connectSource(updateCmd)}
 Plasma5Support.DataSource{id:updateEngine;engine:"executable";connectedSources:[];onNewData:function(source,data){
   updateEngine.disconnectSource(source);try{
     const v=JSON.parse(data.stdout);root.updateInfo=v
     if(v.available&&v.update_available&&v.checksum_verified&&v.release_version!==Plasmoid.configuration.lastNotifiedVersion){
       Plasmoid.configuration.lastNotifiedVersion=v.release_version;root.updateUntil=Date.now()+25000
     }
   }catch(e){root.updateInfo={available:false}}
 }}
 Timer{interval:900000;running:Plasmoid.configuration.checkLocalUpdates&&root.visible;repeat:true;triggeredOnStart:true;onTriggered:root.checkLocalUpdate()}

 property var motion:({popover:140,hop:520,bloom:420,content:150})
 property var stats:({cpu:null,ram:null,battery:null,gpu:null,temp:null})
 // A selected ID is never replaced by another device after unplug or polling.
 property string selectedNetworkDevice:""
 property string selectedDiskDevice:""
 readonly property var selectedNetworkStats:metricDevice(stats.network_devices,selectedNetworkDevice,{rx_bytes_sec:stats.rx_bytes_sec,tx_bytes_sec:stats.tx_bytes_sec})
 readonly property var selectedDiskStats:metricDevice(stats.disk_devices,selectedDiskDevice,{read_bytes_sec:stats.disk_read_bytes_sec,write_bytes_sec:stats.disk_write_bytes_sec})
 function metricDevice(items,id,aggregate){
   if(id==="")return aggregate
   return Array.isArray(items)?(items.find(v=>v.id===id)||{}):{}
 }
 function metricChoices(items,id){
   const choices=[{label:i18n("Сумма по умолчанию"),key:""}]
   if(Array.isArray(items))for(const v of items)choices.push({label:v.id,key:v.id})
   if(id!==""&&!choices.some(v=>v.key===id))choices.push({label:id+" · "+i18n("Недоступно"),key:id})
   return choices
 }
 function metricDuration(v){
   if(v===null||v===undefined||!Number.isFinite(v)||v<0)return "—"
   const x=Math.floor(v),days=Math.floor(x/86400),hours=Math.floor(x/3600)%24,minutes=Math.floor(x/60)%60
   return (days?i18n("%1 д. ",days):"")+i18n("%1 ч. %2 мин.",hours,minutes)
 }
 function metricBatteryStatus(v){
   switch(v){case "Charging":return i18n("Заряжается");case "Discharging":return i18n("Разряжается");case "Full":return i18n("Заряжена");case "Not charging":return i18n("Не заряжается");default:return i18n("Неизвестно")}
 }
 function metricBatteryTime(v){
   if(v.time_seconds===null||v.time_seconds===undefined)return "—"
   const d=v.time_direction==="full"?i18n("До полного заряда"):v.time_direction==="empty"?i18n("До разряда"):i18n("Оставшееся время")
   return d+": "+(v.time_estimated?"≈ ":"")+metricDuration(v.time_seconds)
 }
 function metricVram(v){return v===null||v===undefined||!Number.isFinite(v)?"—":(v/1073741824).toFixed(2)+" "+i18n("ГиБ")}

 property var waveBands:[]
 property bool waveAvailable:false
 readonly property bool waveEnabled:Plasmoid.configuration.waveEnabled
 onWaveEnabledChanged:if(!waveEnabled){waveBands=[];waveAvailable=false}
 Timer{interval:650;repeat:true;running:root.waveEnabled&&root.media.playing&&root.visible&&root.islandOrder.includes("pill")&&!root.powerSaving;onTriggered:root.request("--wave")}
 property int notificationCount:0
 property string notificationApp:""
 property string notificationIcon:"dialog-information"
 property bool notificationCritical:false

 property double notificationUntil:0
 property string notificationAppKey:""
 property int notificationGeneration:0
 property var notificationTarget:null
 readonly property bool notificationCanOpenNative:notificationEventActive&&Plasmoid.configuration.notifyPillApp&&!!notificationTarget
 readonly property string notificationPlacement:NotificationDisplay.position(Plasmoid.configuration.notifyPillPosition)
 readonly property string notificationFullscreenState:fullscreenNotificationProbe.item?.stateValue??"unknown"
 readonly property bool notificationFullscreenSuppressed:Plasmoid.configuration.notificationSuppressFullscreen===true&&notificationFullscreenState==="fullscreen"
 readonly property bool notificationEventActive:NotificationDisplay.active(Plasmoid.configuration.notifyPill,Plasmoid.configuration.notificationCapsuleQuiet,notificationFullscreenSuppressed?"fullscreen":"clear",notificationUntil,now.getTime())
 readonly property bool customBannerActive:notificationBanner.item?.showing===true
 onCustomBannerActiveChanged:if(customBannerActive)dismissNotification()
 readonly property bool notificationCardActive:!customBannerActive&&NotificationDisplay.cornerVisible(notificationPlacement,flyoutOpen,notificationEventActive)
 readonly property bool notificationPillActive:notificationEventActive&&!notificationCardActive&&!customBannerActive
 readonly property bool notificationCanMute:Plasmoid.configuration.notifyPillApp&&!!notificationApp&&NotificationRules.safeKey(notificationAppKey)
 function dismissNotification(generation){
   if(generation!==undefined&&generation!==notificationGeneration)return false
   notificationGeneration++;notificationTarget=null;notificationUntil=0;notificationCount=0;notificationApp="";notificationAppKey="";notificationIcon="dialog-information";notificationCritical=false;return true
 }
 function muteNotification(generation){
   if(generation!==notificationGeneration||!notificationEventActive||!notificationCanMute)return false
   const rules=NotificationRules.edit(Plasmoid.configuration.notificationAppRules,notificationAppKey,"mute")
   if(NotificationRules.mode(NotificationRules.clean(rules),notificationAppKey)!=="mute")return false
   Plasmoid.configuration.notificationAppRules=rules;dismissNotification();return true
 }
 function openNotificationHistory(){
   clockCalendarOnly=false;page=1;message="";flyoutOpen=true;notificationOpen=true
   Qt.callLater(()=>{if(!root.flyoutOpen||!root.notificationOpen||root.page!==1)return;const f=homeScroll.contentItem;if(f&&f.contentItem){const target=notificationHomeSection.mapToItem(f.contentItem,0,0);f.contentY=Math.max(0,Math.min(target.y,Math.max(0,f.contentHeight-f.height)))} })
 }
 function clickNotification(generation,activationWindow){
   if(generation!==notificationGeneration||!notificationEventActive)return false
   if(notificationCanOpenNative&&notificationBadgeLoader.item&&notificationBadgeLoader.item.invokeDefault(notificationTarget,activationWindow)){
     dismissNotification(generation);return true
   }
   openNotificationHistory();return false
 }
 function acceptNotification(n,app,icon,critical,key,target){
   if(customBannerActive||notificationFullscreenSuppressed||Plasmoid.configuration.notificationCapsuleQuiet||!Plasmoid.configuration.notifyPill)return
   notificationGeneration++;notificationTarget=Plasmoid.configuration.notifyPillApp&&n===1&&!!app?(target??null):null;notificationCount=n;notificationApp=app;notificationIcon=icon;notificationCritical=critical
   notificationAppKey=Plasmoid.configuration.notifyPillApp&&NotificationRules.safeKey(key)?key:""
   notificationUntil=Date.now()+1000*NotificationDisplay.seconds(Plasmoid.configuration.notifyPillSeconds)
 }
 onNotificationEventActiveChanged:if(!notificationEventActive&&notificationUntil>0&&(!Plasmoid.configuration.notifyPill||notificationUntil<=now.getTime()))dismissNotification()
 onNotificationFullscreenSuppressedChanged:if(notificationFullscreenSuppressed)dismissNotification()
 Loader{
   id:notificationBanner
   active:Plasmoid.configuration.notificationBannerEnabled===true
   source:"NotificationBannerController.qml"
   onLoaded:{
     item.appRules=Qt.binding(()=>Plasmoid.configuration.notificationAppRules);item.bannerRules=Qt.binding(()=>Plasmoid.configuration.notificationBannerRules)
     item.compositorEvidence=Qt.binding(()=>Plasmoid.configuration.notificationCompositorEvidence)
     item.quiet=Qt.binding(()=>Plasmoid.configuration.notificationCapsuleQuiet);item.animated=Qt.binding(()=>root.animated)
     item.durationSeconds=Qt.binding(()=>Plasmoid.configuration.notifyPillSeconds)
     item.placement=Qt.binding(()=>root.notificationPlacement==="pill"?"top-right":root.notificationPlacement)
     item.screenGeometry=Qt.binding(()=>root.screenGeometry)
     item.availableArea=Qt.binding(()=>{const a=root.availableScreenRect,g=root.screenGeometry;return a.width>=240&&a.height>=240?Qt.rect(g.x+a.x,g.y+a.y,a.width,a.height):root.popupScreenRect})
     item.openHistory.connect(()=>root.openNotificationHistory())
   }
 }
 Loader{id:fullscreenNotificationProbe;active:Plasmoid.configuration.notifyPill&&Plasmoid.configuration.notificationSuppressFullscreen;source:"NotificationFullscreen.qml";onLoaded:item.ownScreen=Qt.binding(()=>root.screenGeometry)}
 Loader{id:notificationBadgeLoader;active:Plasmoid.configuration.notifyPill;source:"NotificationBadge.qml";onLoaded:{item.includeMetadata=Qt.binding(()=>Plasmoid.configuration.notifyPillApp);item.appRules=Qt.binding(()=>Plasmoid.configuration.notificationAppRules);item.quiet=Qt.binding(()=>Plasmoid.configuration.notificationCapsuleQuiet||root.notificationFullscreenSuppressed);item.suppress.connect(()=>root.dismissNotification());item.increase.connect((n,app,icon,critical,key,target)=>root.acceptNotification(n,app,icon,critical,key,target))}}
 property bool hotkeysEnabled:Plasmoid.configuration.originalHotkeys
 property var hotkeyRegistered:hotkeyLoader.status===Loader.Ready?hotkeyLoader.item.registered:[]
 property var hotkeyUnavailable:hotkeyLoader.status===Loader.Ready?hotkeyLoader.item.unavailable:[]
 function handleHotkey(action){
   if(action==="quick")openPage(2)
   else if(action==="notifications"){openNotificationHistory()}
   else if(action==="clipboard"){openPage(4);request("--clipboard-history")}
   else if(action==="tray"){trayConfigOpen=true;openPage(2)}
   else if(action==="sound"){audioConfigOpen=true;openPage(2)}
   else if(action==="system")openPage(2)
   else if(action==="task-manager")openPage(5)
   else if(/^task-(new-)?[1-9]$/.test(action)){const n=Number(action.slice(-1))-1;if(n>=0&&n<kdeTaskModel.count){const i=kdeTaskModel.makeModelIndex(n);if(action.startsWith("task-new-"))kdeTaskModel.requestNewInstance(i);else kdeTaskModel.requestActivate(i)}}
 }
 Loader{id:hotkeyLoader;active:root.hotkeysEnabled;source:"HotkeyBridge.qml";onLoaded:{item.hotkeysEnabled=true;item.invoked.connect(root.handleHotkey)}}
 property bool notificationOpen:false
 property var media:({available:false,playing:false,title:"",artist:"",players:[]})
 readonly property string mediaSelection:Plasmoid.configuration.mediaPlayer
 readonly property string mediaExcludesJson:Plasmoid.configuration.mediaExcludes
 readonly property var mediaExcludes:{try{const v=JSON.parse(mediaExcludesJson);return Array.isArray(v)?v.filter(x=>validMediaName(x)).slice(0,16):[]}catch(_){return []}}
 property int mediaGeneration:0
 property int lyricsGeneration:0
 readonly property real mediaElapsed:{
   if(!Number.isFinite(media.position))return 0
   const dt=!powerSaving&&media.playing&&mediaSampledAt>0?Math.min(7.5,Math.max(0,(now.getTime()-mediaSampledAt)/1000)):0
   return Math.min(Number.isFinite(media.duration)?media.duration:Number.MAX_SAFE_INTEGER,Math.max(0,media.position+dt))
 }
 function validMediaName(name){return typeof name==="string"&&name.length<=255&&/^org\.mpris\.MediaPlayer2\.[A-Za-z_-][A-Za-z0-9_-]*(\.[A-Za-z_-][A-Za-z0-9_-]*)*$/.test(name)&&!/^org\.mpris\.MediaPlayer2\.playerctld(\.|$)/.test(name)}
 function mediaCommand(){return "--media "+hex(mediaSelection||"invalid")+" "+hex(mediaExcludesJson||"invalid")}
 function requestMedia(){if(mediaDemand)request(mediaCommand())}
 function resetMediaForChoice(){
   mediaGeneration++;lyricsGeneration++;resetLyricCatalog();media={available:false,playing:false,title:"",artist:"",players:media.players||[],reason:"loading"};currentTrack="";lyricLines=[];lyricAssociations=[];mediaSampledAt=0
   waveBands=[];waveAvailable=false;requestMedia()
 }
 onMediaSelectionChanged:Qt.callLater(()=>root.resetMediaForChoice())
 onMediaExcludesJsonChanged:Qt.callLater(()=>root.resetMediaForChoice())
 function selectMedia(player){if(player==="auto"||validMediaName(player)){Plasmoid.configuration.mediaPlayer=player}}
 function excludeMedia(player,exclude){
   if(!validMediaName(player))return
   let names=mediaExcludes.filter(x=>x!==player)
   if(exclude&&names.length<16)names.push(player)
   Plasmoid.configuration.mediaExcludes=JSON.stringify(names)
 }
 function mediaControl(action,value,player,owner,track){
   if(!media.available||player!==media.player||owner!==media.owner||!validMediaName(player)||typeof owner!=="string")return
   // Exact selection cannot be bypassed by stale controls while settings change.
   if(mediaSelection!=="auto"&&mediaSelection!==player||mediaExcludes.includes(player))return
   const identity=hex(player)+" "+hex(owner)
   if(action==="previous"&&media.can_previous===true||action==="play-pause"&&media.can_toggle===true||action==="next"&&media.can_next===true)
      request("--media-action "+action+" "+identity)
   else if(action==="seek"&&media.can_seek===true&&typeof track==="string"&&track===media.track&&Number.isFinite(value)&&value>=0&&value<=media.duration)
      request("--media-seek "+value.toFixed(2)+" "+identity+" "+hex(track))
   else if(action==="volume"&&media.can_volume===true&&Number.isFinite(value)&&value>=0&&value<=100)
      request("--media-volume "+Math.round(value)+" "+identity)
 }
 property var ctl:({volume:null,brightness:null,wifi:null,bluetooth:null,muted:null,disk:null,power:""})
 property var apps:[]
 property var aiStatusAccounts:[]
 AgentCompletionTracker{id:aiCompletions;enabled:Plasmoid.configuration.aiCompletionPill}
 readonly property bool aiCompletionActive:aiCompletions.enabled&&aiCompletions.until>now.getTime()
 property var aiTargetData:null
 property string aiTargetFile:""
 property bool aiTargetLoading:false
 property string aiTargetResult:""
 property int aiTargetGeneration:0
 property bool aiPickerActive:false
 function clearAgentTargets(){aiTargetGeneration++;aiTargetData=null;aiTargetFile="";aiTargetLoading=false;aiTargetResult="";aiPickerActive=false;if(typeof aiAgentPane!=="undefined"&&aiAgentPane)aiAgentPane.clear()}
 function loadAgentTargets(){if(aiTargetFile){aiTargetLoading=true;aiTargetResult="";request("--ai-targets "+hex(aiTargetFile)+" "+String(aiTargetGeneration))}}
 QD.FileDialog{id:aiTargetPicker;title:i18n("Выбрать локальный экспорт задач ИИ");fileMode:QD.FileDialog.OpenFile;nameFilters:["JSON (*.json)"];onAccepted:{if(root.page===3&&root.aiPickerActive){root.clearAgentTargets();root.flyoutOpen=true;root.aiTargetFile=root.localPath(selectedFile);root.loadAgentTargets()}root.aiPickerActive=false} onRejected:root.aiPickerActive=false}
 QD.FileDialog{id:aiTargetExportPicker;title:i18n("Сохранить итоги задач ИИ");fileMode:QD.FileDialog.SaveFile;defaultSuffix:"json";nameFilters:["JSON (*.json)"];onAccepted:{if(root.page===3&&root.aiPickerActive&&root.aiTargetFile){root.flyoutOpen=true;root.request("--ai-target-export "+root.hex(root.aiTargetFile)+" "+root.hex(root.localPath(selectedFile)))}root.aiPickerActive=false} onRejected:root.aiPickerActive=false}
 property var aiCatalogCandidates:[]
 property var discoveredAccounts:[]
 property var discoveredProfiles:[]
 property string aiDiscoveryRequest:""
 property string aiSampleRequest:""
 property int aiCatalogSerial:0
 property bool catalogPickerActive:false
 readonly property string aiCatalogDirectory:Plasmoid.configuration.aiCatalogDirectory
 readonly property var aiApproved:{try{const a=JSON.parse(Plasmoid.configuration.aiCatalogApproved);return Array.isArray(a)?a.filter(x=>typeof x==="string"&&/^[a-f0-9]{2,256}$/.test(x)).slice(0,16):[]}catch(_){return []}}
 onAiCatalogDirectoryChanged:{aiDiscoveryRequest="";aiSampleRequest="";aiCatalogCandidates=[];discoveredAccounts=[];discoveredProfiles=[]}
 function clearAiCatalog(){aiCatalogSerial++;aiCatalogCandidates=[];discoveredAccounts=[];discoveredProfiles=[];aiDiscoveryRequest="";aiSampleRequest="";Plasmoid.configuration.aiCatalogApproved="[]";Plasmoid.configuration.aiCatalogDirectory=""}
 function discoverAi(){if(!aiCatalogDirectory)return;aiDiscoveryRequest="--ai-discover "+hex(aiCatalogDirectory)+" "+(++aiCatalogSerial);request(aiDiscoveryRequest)}
 function sampleDiscovered(){if(!aiCatalogDirectory||!aiApproved.length){discoveredAccounts=[];discoveredProfiles=[];aiSampleRequest="";return}aiSampleRequest="--ai-discovered-sample "+hex(aiCatalogDirectory)+" "+aiApproved.join(",")+" "+(++aiCatalogSerial);request(aiSampleRequest)}
 function approveAi(id,enabled){if(!aiCatalogCandidates.some(x=>x.id===id)||!/^[a-f0-9]{2,256}$/.test(id))return;let a=aiApproved.filter(x=>x!==id);if(enabled&&a.length<16)a.push(id);if(!enabled){discoveredAccounts=[];discoveredProfiles=[]}Plasmoid.configuration.aiCatalogApproved=JSON.stringify(a);sampleDiscovered()}
 QD.FolderDialog{id:aiCatalogPicker;title:i18n("Папка локальных экспортов лимитов ИИ");onAccepted:{root.clearAiCatalog();Plasmoid.configuration.aiCatalogDirectory=root.localPath(selectedFolder);root.catalogPickerActive=false;root.discoverAi()}onRejected:root.catalogPickerActive=false}
 Timer{interval:30000;running:root.visible&&root.aiCatalogDirectory.length>0&&root.aiApproved.length>0;repeat:true;triggeredOnStart:true;onTriggered:root.sampleDiscovered()}
 readonly property int aiWaiting:aiStatusAccounts.reduce((n,a)=>n+(a.sessions?.available&&!a.sessions.stale?Number(a.sessions.waiting||0):0),0)
 readonly property int aiWorking:aiStatusAccounts.reduce((n,a)=>n+(a.sessions?.available&&!a.sessions.stale?Number(a.sessions.working||0):0),0)
 readonly property string aiQuotaDetail:Quota.detail(Plasmoid.configuration.aiQuotaDetail)
 readonly property string aiQuotaWindow:Quota.selection(Plasmoid.configuration.aiQuotaWindow)
 readonly property string aiQuotaCount:Quota.count(Plasmoid.configuration.aiQuotaCount)
 readonly property real aiQuotaMinute:Math.floor(now.getTime()/60000)*60
 readonly property var aiPlans:Quota.plans(aiStatusAccounts.concat(discoveredAccounts.filter(a=>!aiStatusAccounts.some(b=>a.provider===b.provider&&a.account_label===b.account_label))),exportedLimits,limits,Quota.seats(Plasmoid.configuration.aiQuotaSeats),aiQuotaMinute,s=>Qt.md5(s))
 readonly property var aiBarRows:Quota.barRows(aiPlans,aiQuotaWindow,Plasmoid.configuration.aiQuotaBoth,aiQuotaCount,aiQuotaDetail)
 Timer{interval:30000;running:root.visible;repeat:true;triggeredOnStart:true;onTriggered:root.request("--ai-status")}
 property var limits:[]
 property var exportedLimits:[]
 property var weather:({available:false})
 property var github:({available:false})
 property var githubCalendar:({available:false})
 property var calcResult:null
 property var dateResult:null
 property var webResult:null
 property var recentApps:[]
 property var pinFolders:[]
 property string expandedFolder:""
 property string selectedFolderApp:""
 property var importedPrefs:null
 function pinnedItems(){return String(Plasmoid.configuration.pinList).split(";").map(id=>startInventory.find(a=>"applications:"+a.id===id)).filter(x=>!!x&&!pinFolders.some(f=>f.apps.includes(x.id)))}
 function folderItems(f){return (f?.apps||[]).map(id=>startInventory.find(a=>a.id===id)).filter(x=>!!x)}
 function saveFolders(){Plasmoid.configuration.pinFolders=JSON.stringify(pinFolders)}
 function cleanFolders(rows){
   const names=new Set(),ids=new Set(),pins=String(Plasmoid.configuration.pinList).split(";")
   if(!Array.isArray(rows))return []
   const out=[]
   for(const f of rows.slice(0,12)){const name=String(f?.name||"").trim().slice(0,40);if(!name||names.has(name)||!Array.isArray(f.apps))continue;names.add(name)
     const a=f.apps.filter(id=>{if(typeof id!=="string"||!pins.includes("applications:"+id)||ids.has(id))return false;ids.add(id);return true}).slice(0,24);out.push({name:name,apps:a})}
   return out
 }
 function addFolder(name,id){
   name=String(name).trim().slice(0,40);if(!name||name.includes("\n"))return false
   let all=pinFolders.map(f=>({name:f.name,apps:f.apps.filter(x=>x!==id)}));let at=all.findIndex(f=>f.name===name)
   if(at<0){if(all.length>=12)return false;at=all.length;all.push({name:name,apps:[]})}
   if(id){if(!pinned(id))togglePin(id);if(!pinned(id))return false;all[at].apps.push(id)}
   pinFolders=cleanFolders(all);saveFolders();expandedFolder=name;return true
 }
 function removeFolder(name){pinFolders=pinFolders.filter(f=>f.name!==name);if(expandedFolder===name)expandedFolder="";saveFolders()}
 function removeFromFolder(id){pinFolders=pinFolders.map(f=>({name:f.name,apps:f.apps.filter(x=>x!==id)}));saveFolders()}
 signal folderEditorRequested()
 function editFolder(id){selectedFolderApp=id;folderEditorRequested()}
 function portablePrefs(){return {schema:1,themeMode:Plasmoid.configuration.themeMode,accent:Plasmoid.configuration.accent,glassOpacity:Plasmoid.configuration.glassOpacity,autoAccent:Plasmoid.configuration.autoAccent,animate:Plasmoid.configuration.animate,pinList:Plasmoid.configuration.pinList,pinFolders:pinFolders,altCalendar:Plasmoid.configuration.altCalendar,islandLayout:JSON.stringify(root.islandOrder),transparentPanel:Plasmoid.configuration.transparentPanel,wallpaperTint:Plasmoid.configuration.wallpaperTint,animationSpeed:Plasmoid.configuration.animationSpeed,calmMotion:Plasmoid.configuration.calmMotion,appDisplayMode:Plasmoid.configuration.appDisplayMode,dockMiddleClose:Plasmoid.configuration.dockMiddleClose,dockWheelCycle:Plasmoid.configuration.dockWheelCycle,dockGroupCycle:Plasmoid.configuration.dockGroupCycle,dockSeparateWindows:Plasmoid.configuration.dockSeparateWindows,dockWheelVolume:Plasmoid.configuration.dockWheelVolume,desktopWheelSwitch:Plasmoid.configuration.desktopWheelSwitch,desktopClickOverview:Plasmoid.configuration.desktopClickOverview,primaryCalendar:Plasmoid.configuration.primaryCalendar,mainTilePrefs:Plasmoid.configuration.mainTilePrefs,extraTilePrefs:Plasmoid.configuration.extraTilePrefs,glassMode:Plasmoid.configuration.glassMode,macTypography:Plasmoid.configuration.macTypography,tasksForScreen:Plasmoid.configuration.tasksForScreen,respectPowerSaver:Plasmoid.configuration.respectPowerSaver,mediaPillProgress:Plasmoid.configuration.mediaPillProgress,mediaPillKeys:Plasmoid.configuration.mediaPillKeys,highContrast:Plasmoid.configuration.highContrast,islandGroupMode:root.groupedPlacement,islandGroups:JSON.stringify(root.islandGroups),glassCorners:Plasmoid.configuration.glassCorners,glassBorderMode:Plasmoid.configuration.glassBorderMode,glassShadowStrength:Plasmoid.configuration.glassShadowStrength,startSize:Plasmoid.configuration.startSize,startBrowseMode:Plasmoid.configuration.startBrowseMode,weatherUnits:Plasmoid.configuration.weatherUnits,calendarWeekStart:Plasmoid.configuration.calendarWeekStart,panelMeterMode:root.panelMeterMode,gpuMeterMode:root.gpuMeterMode,statusBatteryPercent:root.statusBatteryMode,statusClock:root.statusClock,statusWeather:Plasmoid.configuration.statusWeather!==false,statusNetwork:Plasmoid.configuration.statusNetwork!==false,statusSound:Plasmoid.configuration.statusSound!==false,statusBattery:Plasmoid.configuration.statusBattery!==false,statusBatteryWithWeather:Plasmoid.configuration.statusBatteryWithWeather===true,statusMicrophone:Plasmoid.configuration.statusMicrophone===true,statusCamera:Plasmoid.configuration.statusCamera===true,startPlacement:StartMenu.placement(Plasmoid.configuration.startPlacement),startButtonStyle:root.startButtonStyle==="smooth"?"smooth":"squares"}}
 function applyPrefs(){
   const p=importedPrefs;if(!p)return
   for(const key of ["themeMode","accent","glassOpacity","autoAccent","animate","pinList","altCalendar","islandLayout","wallpaperTint","transparentPanel","animationSpeed","calmMotion","appDisplayMode","dockMiddleClose","dockWheelCycle","dockGroupCycle","dockSeparateWindows","dockWheelVolume","desktopWheelSwitch","desktopClickOverview","primaryCalendar","mainTilePrefs","extraTilePrefs","glassMode","macTypography","tasksForScreen","respectPowerSaver","mediaPillProgress","mediaPillKeys","highContrast","glassCorners","glassBorderMode","glassShadowStrength","startSize","startBrowseMode","weatherUnits","calendarWeekStart","islandGroups","islandGroupMode","panelMeterMode","gpuMeterMode","statusBatteryPercent","statusClock","statusWeather","statusNetwork","statusSound","statusBattery","statusBatteryWithWeather","statusMicrophone","statusCamera","startPlacement","startButtonStyle"])if(p[key]!==undefined)Plasmoid.configuration[key]=p[key]
   kdeTaskModel.launcherList=String(p.pinList).split(";").filter(Boolean)
   pinFolders=cleanFolders(p.pinFolders);saveFolders();importedPrefs=null;message=i18n("Оформление и закрепления импортированы")
 }
 QD.FileDialog{id:exportPrefs;title:i18n("Сохранить настройки Smooth");fileMode:QD.FileDialog.SaveFile;defaultSuffix:"json";nameFilters:["JSON (*.json)"];onAccepted:root.request("--prefs-export "+root.hex(root.localPath(selectedFile))+" "+root.hex(JSON.stringify(root.portablePrefs())))}
 QD.FileDialog{id:importPrefs;title:i18n("Импорт настроек Smooth");fileMode:QD.FileDialog.OpenFile;nameFilters:["JSON (*.json)"];onAccepted:{root.importedPrefs=null;root.request("--prefs-import "+root.hex(root.localPath(selectedFile)))}}

 property var steamGames:[]
 readonly property bool learnSearch:Plasmoid.configuration.learnSearch
 onLearnSearchChanged:if(page===0&&flyoutOpen)refreshSearch()
 readonly property bool steamSearch:Plasmoid.configuration.steamSearch
 onSteamSearchChanged:if(!steamSearch)steamGames=[];else if(page===0&&flyoutOpen)refreshSearch()
 readonly property string uiLanguage:SmoothLanguage.mode(Plasmoid.configuration.smoothLanguage)
 onUiLanguageChanged:Qt.callLater(()=>{
   if(typeof calendarView==="undefined"||!calendarView)return
   if(primaryMode==="gregorian")readAlt(calendarView.year,calendarView.month)
   else readPrimary(calendarView.selected,0)
   quickPreview=null;quickRequest="";timerRequest="";dateResult=null;message=""
 })
 property var altDays:({})
 property bool altAvailable:false
 property string altRequest:""
 readonly property string calendarWeekMode:Plasmoid.configuration.calendarWeekStart
 readonly property int calendarWeekStart:CalendarWeek.first(calendarWeekMode,Qt.locale().firstDayOfWeek)
 readonly property string primaryMode:Plasmoid.configuration.primaryCalendar
 property var primaryData:null
 property string primaryRequest:""
 function localDate(key){const a=String(key).split("-").map(Number);return a.length===3&&a.every(Number.isFinite)?new Date(a[0],a[1]-1,a[2]):new Date()}
 function readPrimary(anchor,delta){
   if(primaryMode==="gregorian"){primaryData=null;primaryRequest="";return}
   if(!["persian","islamic","hebrew"].includes(primaryMode)||![-1,0,1].includes(delta))return
   primaryRequest="--primary-calendar "+primaryMode+" "+Qt.formatDate(anchor,"yyyy-MM-dd")+" "+delta+" "+calendarWeekStart
   request(primaryRequest)
 }
 onPrimaryModeChanged:Qt.callLater(()=>{
   if(typeof calendarView==="undefined"||!calendarView)return
   if(primaryMode==="gregorian"){primaryData=null;primaryRequest="";calendarView.year=calendarView.selected.getFullYear();calendarView.month=calendarView.selected.getMonth();readCalendar(calendarView.year,calendarView.month);readAlt(calendarView.year,calendarView.month)}
   else readPrimary(calendarView.selected,0)
 })
 onCalendarWeekStartChanged:Qt.callLater(()=>{
   if(typeof calendarView==="undefined"||!calendarView)return
   if(primaryMode==="gregorian"){readCalendar(calendarView.year,calendarView.month);readAlt(calendarView.year,calendarView.month)}
   else readPrimary(calendarView.selected,0)
 })
 readonly property string altCalendar:Plasmoid.configuration.altCalendar
 function readAlt(year,month){
   altDays={};altAvailable=false;altRequest=""
   if(!["gregorian","persian","islamic","hebrew","chinese","vietnamese","korean"].includes(altCalendar))return
   altRequest="--alt-calendar "+altCalendar+" "+Qt.formatDate(new Date(year,month,1),"yyyy-MM-dd")+" "+calendarWeekStart;request(altRequest)
 }
 function recentItems(){return Plasmoid.configuration.startShowRecentApps?recentApps.map(token=>startInventory.find(a=>a.token===token)).filter(x=>!!x).slice(0,5):[]}
 function rememberLaunch(token){if(!Plasmoid.configuration.startShowRecentApps||!/^[a-f0-9]{2,2048}$/.test(token))return;recentApps=[token].concat(recentApps.filter(x=>x!==token)).slice(0,15);Plasmoid.configuration.recentApps=JSON.stringify(recentApps)}
 function openWeb(){const w=webResult;if(w&&/^https?:\/\//i.test(w.url)){Qt.openUrlExternally(w.url);root.flyoutOpen=false}}
 readonly property string searchEngine:Plasmoid.configuration.webSearchEngine
 function webSearchUrl(q){
   const text=String(q).trim().slice(0,200);if(!text)return ""
   const map={duckduckgo:"https://duckduckgo.com/?q={q}",google:"https://www.google.com/search?q={q}",yandex:"https://yandex.ru/search/?text={q}",bing:"https://www.bing.com/search?q={q}"}
   const url=searchEngine==="custom"?String(Plasmoid.configuration.customSearchTemplate):map[searchEngine]
   if(!url||!/^https:\/\/[A-Za-z0-9._-]+(?::[0-9]+)?\//.test(url)||/[@\s]/.test(url)||url.split("{q}").length!==2||url.length>500)return ""
   return url.replace("{q}",encodeURIComponent(text))
 }
 function openWebSearch(){const url=webSearchUrl(query);if(url){Qt.openUrlExternally(url);flyoutOpen=false}}


 property var quickPreview:null
 property string quickRequest:""
 property string timerRequest:""
 property var history:[]
 property var pending:({})
 property string message:""
 property string query:""
 property int page:0
 property date now:new Date()
 property real stopwatchStart:0
 property real stopwatchElapsed:0
 property var todos:[]
 property var events:[]
 property var stash:[]
 property var clipboardItems:[]
 property string clipboardCloseRequest:""
 property var clipboardPins:[]
 property var walletPins:[]
 property bool walletPinsAvailable:false
 property string walletPinMessage:""
 property int walletGeneration:0
 function requestClipboardSelection(mode,index,fp,serial){
   if(page!==4||!flyoutOpen||!["preview","qr"].includes(mode)||!Number.isInteger(index)||index<0||index>=100||!(/^[0-9a-f]{16}$/.test(fp))||!Number.isInteger(serial)||serial<0)return
   request("--clipboard-"+mode+" "+index+" "+fp+" "+serial)
 }
 function clearWalletPins(){walletGeneration++;walletPins=[];walletPinsAvailable=false;walletPinMessage="";if(typeof clipPane!=="undefined"&&clipPane)clipPane.walletClosed()}
 function walletUnavailable(){walletGeneration++;walletPins=[];walletPinsAvailable=false;if(typeof clipPane!=="undefined"&&clipPane)clipPane.walletClosed();walletPinMessage=i18n("KWallet недоступен или закрыт; записи скрыты. Открой SmoothClipboard вручную. Сохранение без шифрования не выполняется.")}
 property bool clipboardPinsAvailable:false
 property bool clipboardAvailable:false
 property var qrData:null
 property var ocrResult:null
 property var downloads:[]
 property var watchedDownloads:({})
 property var waitingDownloads:({})
 property bool watchBaseline:false
 property var screenshotNotice:null
 property double screenshotUntil:0
 property bool screenshotBaseline:false
 property var screenshotSeen:({})
 property var screenshotWaiting:({})
 readonly property bool screenshotWatch:Plasmoid.configuration.screenshotWatch
 readonly property string screenshotDir:Plasmoid.configuration.screenshotDirectory
 readonly property bool screenshotScopeReady:screenshotWatch&&screenshotDir.startsWith("/")&&screenshotDir!=="/"
 readonly property bool screenshotActive:screenshotScopeReady&&screenshotNotice!==null&&screenshotUntil>now.getTime()
 readonly property bool screenshotPillActive:screenshotActive&&!remaining&&!focusRemaining&&!focusBreakRemaining&&!privacyActive&&!volumeActive&&!notificationPillActive
 property int screenshotGeneration:0
 function resetScreenshotWatch(){screenshotGeneration++;screenshotExpiry.stop();screenshotBaseline=false;screenshotNotice=null;screenshotUntil=0;screenshotSeen={};screenshotWaiting={}}
 onScreenshotWatchChanged:resetScreenshotWatch()
 onScreenshotDirChanged:resetScreenshotWatch()
 QD.FolderDialog{id:screenshotFolderPicker;title:i18n("Папка снимков экрана");onAccepted:Plasmoid.configuration.screenshotDirectory=root.localPath(selectedFolder)}
 Timer{interval:4000;running:root.screenshotScopeReady;repeat:true;triggeredOnStart:true;onTriggered:root.request("--screenshots "+root.hex(root.screenshotDir))}
 Timer{id:screenshotExpiry;interval:25000;repeat:false;onTriggered:{root.screenshotNotice=null;root.screenshotUntil=0}}
 function processScreenshots(v){
   if(!screenshotScopeReady||!v.available)return
   const result=ScreenshotLogic.observe(v.items,screenshotDir,screenshotSeen,screenshotWaiting,screenshotBaseline,Date.now()/1000)
   screenshotBaseline=true;screenshotSeen=result.seen;screenshotWaiting=result.waiting
   if(result.notice){screenshotNotice=result.notice;screenshotUntil=Date.now()+25000;screenshotExpiry.restart()}
 }
 function openScreenshot(url){
   if(!screenshotPillActive||!screenshotNotice||url!==screenshotNotice.url)return
   if(!flyoutOpen||page!==4)openPage(4)
   markupPane.select(url)
 }
 property var downloadNotice:null
 property double downloadUntil:0
 property bool watchDownloads:Plasmoid.configuration.watchDownloads
 property string calendarRequest:""
 property bool calendarAvailable:false
 property var localCalendarEvents:[]
 property var subscriptionEvents:[]
 readonly property var externalEvents:localCalendarEvents.concat(subscriptionEvents).sort((a,b)=>String(a.start).localeCompare(String(b.start)))
 property bool calendarLoading:false
 readonly property string calendarFile:Plasmoid.configuration.calendarFile
 readonly property bool subscriptionEnabled:Plasmoid.configuration.calendarSubscriptionsEnabled
 property var subscriptionStatus:({available:false,sources:[]})
 property bool subscriptionBusy:false
 property bool subscriptionCheckedOnce:false
 property string subscriptionFrom:""
 property string subscriptionTo:""
 readonly property string subscriptionInstanceNonce:String(Date.now())+String(Math.floor(100000000+Math.random()*900000000))
 property int subscriptionSerial:0
 property int subscriptionActiveSerial:-1
 property bool subscriptionPending:false
 property string subscriptionActiveCommand:""
 readonly property bool downloadActive:watchDownloads&&downloadNotice!==null&&downloadUntil>now.getTime()
 function readCalendar(year,month,fromKey,toKey){
   localCalendarEvents=[];calendarAvailable=false;calendarLoading=false
   const first=fromKey||Qt.formatDate(new Date(year,month,1),"yyyy-MM-dd"),last=toKey||Qt.formatDate(new Date(year,month+1,1),"yyyy-MM-dd")
   // Alternate calendar already passes actual Gregorian ISO grid bounds. Gregorian
   // grid follows the displayed first weekday and has 42 civil days; local file keeps its previous month range.
   const gridStart=CalendarWeek.gridStart(year,month,calendarWeekStart)
   const gridEnd=new Date(gridStart);gridEnd.setDate(gridEnd.getDate()+42)
   queueSubscription(fromKey||Qt.formatDate(gridStart,"yyyy-MM-dd"),toKey||Qt.formatDate(gridEnd,"yyyy-MM-dd"),false)
   if(!calendarFile){calendarRequest="";return}
   calendarRequest="--calendar-file "+hex(calendarFile)+" "+first+" "+last;calendarLoading=true;request(calendarRequest)
 }
 function setSubscriptionEnabled(v){Plasmoid.configuration.calendarSubscriptionsEnabled=v===true}
 onSubscriptionEnabledChanged:{
   if(!subscriptionEnabled){
     subscriptionSerial++;subscriptionPending=false;subscriptionDebounce.stop()
     subscriptionEvents=[];subscriptionStatus={available:false,sources:[]};subscriptionBusy=false;subscriptionCheckedOnce=false
   }else refreshSubscriptionRange()
 }
 function refreshSubscriptionRange(){queueSubscription(subscriptionFrom,subscriptionTo,true)}
 function queueSubscription(first,last,force){
   // Date strings are generated locally, but validate before composing a command.
   if(!/^\d{4}-\d{2}-\d{2}$/.test(first)||!/^\d{4}-\d{2}-\d{2}$/.test(last)||first>=last)return
   const changed=first!==subscriptionFrom||last!==subscriptionTo
   subscriptionFrom=first;subscriptionTo=last
   if(!subscriptionEnabled||(!changed&&!force))return
   subscriptionSerial++;subscriptionPending=true;subscriptionBusy=true
   subscriptionEvents=[];subscriptionStatus={available:false,sources:[]};subscriptionCheckedOnce=false
   subscriptionDebounce.restart()
 }
 function startSubscription(){
   if(!subscriptionEnabled||!subscriptionPending||subscriptionActiveCommand.length>0)return
   subscriptionPending=false;subscriptionActiveSerial=subscriptionSerial
   // Unique source key prevents Plasma executable engine's cached same-command result
   // from masquerading as a fresh completion when revisiting a range.
   subscriptionActiveCommand=binary+" --calendar-subscriptions "+subscriptionFrom+" "+subscriptionTo+" "+subscriptionInstanceNonce+subscriptionActiveSerial
   subscriptionEngine.connectSource(subscriptionActiveCommand)
 }
 function acceptSubscription(v){
   if(!v||typeof v.available!=="boolean"||!Array.isArray(v.events)||!Array.isArray(v.sources)||
      (v.available&&(!Number.isInteger(v.total)||v.total<0))){
     subscriptionStatus={available:false,sources:[],reason:"invalid_response"};subscriptionEvents=[];return
   }
   subscriptionStatus=v
   const stamp=/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}$/
   subscriptionEvents=v.available?v.events.filter(e=>e&&typeof e.title==="string"&&typeof e.place==="string"&&typeof e.source==="string"&&
      typeof e.start==="string"&&stamp.test(e.start)&&typeof e.end==="string"&&stamp.test(e.end)&&typeof e.all_day==="boolean").slice(0,500):[]
 }
 Timer{id:subscriptionDebounce;interval:180;repeat:false;onTriggered:root.startSubscription()}
 Timer{interval:1800000;repeat:true;running:root.subscriptionEnabled;triggeredOnStart:false;onTriggered:if(!root.subscriptionBusy)root.refreshSubscriptionRange()}
 Plasma5Support.DataSource{
   id:subscriptionEngine;engine:"executable";connectedSources:[]
   onNewData:function(source,data){
     subscriptionEngine.disconnectSource(source)
     if(source!==root.subscriptionActiveCommand)return
     const serial=root.subscriptionActiveSerial;root.subscriptionActiveCommand=""
     // Single in-flight command, coalesced latest range. Discard if disabled or superseded,
     // including A→B→A navigation and re-enable while old same-range result is in flight.
     if(root.subscriptionEnabled&&serial===root.subscriptionSerial){
       let v=null
       try{if(data["exit code"]===0)v=JSON.parse(data.stdout)}catch(e){}
       root.acceptSubscription(v);root.subscriptionCheckedOnce=true;root.subscriptionBusy=false
     }
     if(root.subscriptionPending)Qt.callLater(root.startSubscription)
   }
 }
 function externalOn(date){
   const start=Qt.formatDate(date,"yyyy-MM-dd")+"T00:00:00"
   const end=Qt.formatDate(new Date(date.getFullYear(),date.getMonth(),date.getDate()+1),"yyyy-MM-dd")+"T00:00:00"
   return externalEvents.filter(e=>e.start<end&&(e.end>start||e.start>=start)).slice(0,100)
 }
 function resetDownloadWatch(){
   watchedDownloads={};waitingDownloads={};watchBaseline=false;downloadNotice=null;downloadUntil=0
 }
 function processDownloadWatch(v){
   if(!watchDownloads||!v.available)return
   const rows=v.items||[], updated={}, waiting={};let newest=null
   for(const row of rows){
      const fingerprint=row.modified+":"+row.bytes
      updated[row.url]=fingerprint
      if(!watchBaseline)continue
      if(watchedDownloads[row.url]===fingerprint){
         if(waitingDownloads[row.url]===fingerprint&&now.getTime()/1000-row.modified<180&&!newest)newest=row
      }else if(now.getTime()/1000-row.modified<180)waiting[row.url]=fingerprint
   }
   watchBaseline=true;watchedDownloads=updated;waitingDownloads=waiting
   if(newest){downloadNotice=newest;downloadUntil=Date.now()+25000}
 }
 onWatchDownloadsChanged:if(!watchDownloads)resetDownloadWatch()
 Timer{interval:12000;running:root.watchDownloads;repeat:true;triggeredOnStart:true;onTriggered:root.request("--downloads-watch")}
 QD.FileDialog{id:calendarPicker;title:i18n("Подключить локальный календарь iCalendar");fileMode:QD.FileDialog.OpenFile;nameFilters:["iCalendar (*.ics)"];onAccepted:Plasmoid.configuration.calendarFile=root.localPath(selectedFile)}

 property var lyricLines:[]
 // Deliberately session only: no path persistence, media files or provider queries.
 property var lyricAssociations:[]
 function clearLyrics(){lyricsGeneration++;lyricLines=[];resetLyricCatalog()}
 function forgetCurrentLyrics(){lyricAssociations=LyricAssociation.forget(lyricAssociations,LyricAssociation.key(media));clearLyrics()}
 function restoreLyrics(value){lyricLines=LyricAssociation.recall(lyricAssociations,LyricAssociation.key(value))}
 function acceptLyrics(value){
   lyricLines=Array.isArray(value)?value:[]
   lyricAssociations=LyricAssociation.remember(lyricAssociations,LyricAssociation.key(media),lyricLines)
 }
 property string lyricSearchTrack:""
 readonly property string lyricSearchUrl:media.available&&currentTrack?MusicSearch.spotify(media.title,media.artist):""
 function prepareLyricSearch(){if(lyricSearchUrl)lyricSearchTrack=currentTrack}
 function confirmLyricSearch(){if(lyricSearchTrack&&lyricSearchTrack===currentTrack&&lyricSearchUrl){const url=lyricSearchUrl;lyricSearchTrack="";Qt.openUrlExternally(url)}else lyricSearchTrack=""}
 function aiCatalogKind(kind){switch(kind){case "codex_account":return i18n("Профиль Codex");case "codex_limits":return i18n("Лимиты Codex");case "claude_statusline":return i18n("Лимиты Claude");default:return i18n("Сводка Smooth")}}
 function aiProfileMode(mode){switch(mode){case "chatgpt":return "ChatGPT";case "apiKey":return "API";case "amazonBedrock":return "Amazon Bedrock";case "gcp":return "Google Cloud";default:return i18n("Аккаунт не указан")}}
 property var lyricCatalogCandidates:[]
 property int lyricCatalogSerial:0
 property string lyricDiscoveryRequest:""
 property string lyricLoadRequest:""
 readonly property string lyricCatalogDirectory:Plasmoid.configuration.lyricCatalogDirectory
 onLyricCatalogDirectoryChanged:resetLyricCatalog()
 function resetLyricCatalog(){lyricSearchTrack="";lyricCatalogSerial++;lyricCatalogCandidates=[];lyricDiscoveryRequest="";lyricLoadRequest=""}
 function lyricSongArgs(){if(!media.available||!currentTrack||!media.title||!media.artist)return "";return hex(media.title)+" "+hex(media.artist)+" "+(Number.isFinite(media.duration)?String(media.duration):"unknown")}
 function discoverLyrics(){resetLyricCatalog();const args=lyricSongArgs();if(!lyricCatalogDirectory||!args)return;lyricDiscoveryRequest="--lyric-discover "+hex(lyricCatalogDirectory)+" "+args+" "+(++lyricCatalogSerial);request(lyricDiscoveryRequest)}
 function loadCatalogLyrics(id){if(!lyricCatalogCandidates.some(x=>x.id===id)||typeof id!=="string"||!/^[a-f0-9]{2,510}$/.test(id))return;const args=lyricSongArgs();if(!args||!lyricCatalogDirectory)return;lyricLoadRequest="--lyric-catalog-load "+hex(lyricCatalogDirectory)+" "+id+" "+args+" "+(++lyricCatalogSerial);request(lyricLoadRequest)}
 QD.FolderDialog{id:lyricCatalogPicker;title:i18n("Папка локальных LRC");onAccepted:{root.resetLyricCatalog();Plasmoid.configuration.lyricCatalogAuto=false;Plasmoid.configuration.lyricCatalogDirectory=root.localPath(selectedFolder);root.catalogPickerActive=false;root.discoverLyrics()}onRejected:root.catalogPickerActive=false}
 property var screenTime:({})
 property var currentTrack:""
 property bool screenTracking:Plasmoid.configuration.screenTracking
 property int clipGeneration:0
 function secureClear(){clipboardCloseRequest="";if(typeof clipPane!=="undefined"&&clipPane)clipPane.clear();if(typeof markupPane!=="undefined"&&markupPane)markupPane.clear();clipboardItems=[];clipboardAvailable=false;clipboardPins=[];clipboardPinsAvailable=false;clearWalletPins();clipGeneration++;qrData=null;ocrResult=null;downloads=[];hiddenCopy.text=""}
 readonly property var todayScreen:screenTracking?ScreenTimeLogic.day(screenTime,ScreenTimeLogic.dateKey(now)):({known:false,total:null,rows:[]})
 function trackIdle(v){
     if(!screenTracking||v.idle_seconds===null||v.idle_seconds>60)return
     const name=kdeTaskModel.data(kdeTaskModel.activeTask,Tasks.AbstractTasksModel.AppName)
     if(typeof name!=="string"||!name||name.length>100)return
     const key=Qt.formatDate(now,"yyyy-MM-dd")
     let a=Object.assign({},screenTime);let day=Object.assign({},a[key]||{})
     if(Object.keys(day).length>45&&!day[name])return
     day[name]=Math.min(86400,(day[name]||0)+30);a[key]=day
     for(const k of Object.keys(a).sort().slice(0,-7))delete a[k]
     screenTime=a;Plasmoid.configuration.screenTime=JSON.stringify(a)
 }
 function showTime(n){return !Number.isFinite(n)?"—":n>0&&n<60?i18n("<1м"):i18n("%1ч %2м",Math.floor(n/3600),Math.floor(n/60)%60)}
 function lyricAt(){const pos=mediaElapsed;let lo=0,hi=lyricLines.length;while(lo<hi){const m=(lo+hi)>>1;if(lyricLines[m].at<=pos)lo=m+1;else hi=m}return lo>0?lyricLines[lo-1].text:""}
 function localPath(url){return decodeURIComponent(String(url).replace(/^file:\/\//,""))}
 TextEdit{id:hiddenCopy;visible:false}
 QD.FileDialog{id:ocrPicker;title:i18n("Выбрать изображение для OCR");fileMode:QD.FileDialog.OpenFile;nameFilters:["Images (*.png *.jpg *.jpeg *.bmp *.tiff *.webp)"];onAccepted:root.request("--ocr "+root.hex(root.localPath(selectedFile)))}
 QD.FileDialog{id:lrcPicker;title:i18n("Выбрать локальный текст LRC");fileMode:QD.FileDialog.OpenFile;nameFilters:["Lyrics (*.lrc)"]
   property string trackAtOpen:"";property int generationAtOpen:0
   onAccepted:if(trackAtOpen===root.currentTrack&&generationAtOpen===root.mediaGeneration&&root.media.available){root.forgetCurrentLyrics();root.request("--lyrics "+root.hex(root.localPath(selectedFile))+" "+root.lyricsGeneration)}
 }
 function openLyrics(){if(media.available&&currentTrack){lrcPicker.trackAtOpen=currentTrack;lrcPicker.generationAtOpen=mediaGeneration;lrcPicker.open()}}
 onFlyoutOpenChanged:{
   if(!root.flyoutOpen){root.lyricSearchTrack="";root.connectivityMode="";if(typeof wallpaperGallery==="undefined"||!wallpaperGallery||!wallpaperGallery.picking)root.wallpaperGalleryOpen=false}
   if(root.flyoutOpen){root.popupVisualOpen=!root.animated||root.popupVisible;root.popupVisible=true;if(!root.popupVisualOpen)popupFirstFrameFallback.restart();else popupFirstFrameFallback.stop();root.schedulePageRefresh(root.page)}
   else{if(root.startPicturePickerActive){root.startPicturePickerActive=false;startPicturePicker.close()}popupFirstFrameFallback.stop();root.popupVisualOpen=false;pageRefreshTimer.stop();root.clockCalendarOnly=false;root.startMenuExpanded=false;if(typeof settingsNavigator!=="undefined"&&settingsNavigator)settingsNavigator.clear();if(typeof startPins!=="undefined"&&startPins)startPins.cancelProposal();root.secureClear();root.clearAgentTargets();root.quickPreview=null;root.quickRequest="";root.timerRequest="";root.notificationOpen=false;/* Close the native Plasma dialog directly: no second fade/blur rectangle after its contents disappear. */root.popupVisible=false}
 }
 onPageChanged:{if(root.flyoutOpen)root.schedulePageRefresh(page);if(page!==2)root.connectivityMode="";if(page!==0&&root.startPicturePickerActive){root.startPicturePickerActive=false;startPicturePicker.close()}if(page!==2&&typeof settingsNavigator!=="undefined"&&settingsNavigator)settingsNavigator.clear();if(page!==1){clockCalendarOnly=false;root.wallpaperGalleryOpen=false}if(page!==3)root.clearAgentTargets();if(page!==0&&typeof startPins!=="undefined"&&startPins)startPins.cancelProposal();if(page!==4)root.secureClear();if(page!==1){root.quickPreview=null;root.quickRequest="";root.timerRequest="";root.notificationOpen=false}}
 Timer{interval:30000;running:root.screenTracking;repeat:true;onTriggered:root.request("--idle")}

 readonly property double focusEnd:Number(Plasmoid.configuration.focusEnd)||0
 readonly property int focusRemaining:Math.max(0,Math.ceil((focusEnd-now.getTime())/1000))
 readonly property double focusBreakEnd:Number(Plasmoid.configuration.focusBreakEnd)||0
 readonly property int focusBreakRemaining:Math.max(0,Math.ceil((focusBreakEnd-now.getTime())/1000))
 function beginFocus(end){
   Plasmoid.configuration.focusEnd=String(end)
   Plasmoid.configuration.focusStart=end>0?String(Date.now()):"0"
   if(end>0)Plasmoid.configuration.focusBreakEnd="0"
 }
 function finishFocus(){
   const start=Number(Plasmoid.configuration.focusStart)||0
   const elapsed=start>0?Math.max(1,Math.round((focusEnd-start)/60000)):0
   const finishedAt=focusEnd
   Plasmoid.configuration.focusEnd="0";Plasmoid.configuration.focusStart="0";Plasmoid.configuration.focusOwnedDnd="0";Plasmoid.configuration.focusPreviousDnd="0"
   root.message=i18n("Фокус завершён")
   if(Plasmoid.configuration.focusSummary)request("--alert "+hex(elapsed?i18n("Фокус завершён: %1 мин.",elapsed):root.message))
   if(Plasmoid.configuration.focusAutoBreak){const end=finishedAt+Math.max(1,Math.min(60,Plasmoid.configuration.focusBreakMinutes))*60000;Plasmoid.configuration.focusBreakEnd=end>Date.now()?String(end):"0"}
 }
 readonly property double timerEnd:Number(Plasmoid.configuration.timerEnd)||0
 property bool timerWasRunning:false
 readonly property int remaining:Math.max(0,Math.ceil((timerEnd-now.getTime())/1000))
 readonly property string binary: {
   const path=decodeURIComponent(Qt.resolvedUrl("../bin/smooth-kde-core").toString().replace(/^file:\/\//,""))
   return "'" + path.replace(/'/g,"'\\''")+"'"
 }
 function hex(s) { return encodeURIComponent(s).replace(/%([0-9A-Fa-f]{2})|./g,function(m,h){return h?h.toLowerCase():("0"+m.charCodeAt(0).toString(16)).slice(-2)}) }
 function pct(v){return v===null||v===undefined?"—":Math.round(v)+"%"}
 function countdown(v){const h=Math.floor(v/3600),m=Math.floor(v/60)%60,s=v%60;return (h?h+":":"")+("0"+m).slice(-2)+":"+("0"+s).slice(-2)}
 function speed(v){if(v===null||v===undefined)return "—";return v>=1048576?(v/1048576).toFixed(1)+" МБ/с":Math.round(v/1024)+" КБ/с"}
 function request(cmd){
   const localized=/^--(?:alt-calendar|primary-calendar|quickadd|timer-text|datesum)(?: |$)/.test(cmd),lang=localized?uiLanguage:"auto"
   const source=(lang==="auto"?"":"env SMOOTH_LANGUAGE="+lang+" ")+binary+" "+cmd
   if(pending[source])return
   pending[source]={command:cmd,localized:localized,language:lang,generation:clipGeneration,walletGeneration:walletGeneration,aiGeneration:aiTargetGeneration,mediaGeneration:mediaGeneration,lyricsGeneration:lyricsGeneration,track:currentTrack,screenshotGeneration:screenshotGeneration,metricPollEpoch:metricPollEpoch,controlsPollEpoch:controlsPollEpoch,mediaPollEpoch:mediaPollEpoch,query:query.trim()}
   engine.connectSource(source)
 }
 function schedulePageRefresh(index){pageRefreshTimer.targetPage=index;pageRefreshTimer.restart()}
 function refreshOpenPage(index){if(!flyoutOpen||page!==index)return;if(index===0)refreshSearch();if(index===2)requestControls();if(index===3){request("--limits");request("--quotas");request("--ai-status")}if(index===5){request("--taskmanager");request("--startups")}}
 function openPage(index){if(root.flyoutOpen&&page===index&&!clockCalendarOnly){root.flyoutOpen=false;return}clockCalendarOnly=false;if(index===0){query="";activeStartPlacement=StartMenu.placement(Plasmoid.configuration.startPlacement)}page=index;root.message="";if(index===4)secureClear();root.flyoutOpen=true;schedulePageRefresh(index)}
 function perform(a,v){root.message="";request("--action "+a+(v===undefined?"":" "+Math.round(v)))}

 function saveEvents(){Plasmoid.configuration.events=JSON.stringify(events)}
 function addEvent(date,time,title){
   const parts=time.match(/^([01]?[0-9]|2[0-3]):([0-5][0-9])$/)
   if(!parts||!title.trim()){message=i18n("Укажи название и время ЧЧ:ММ");return false}
   const d=new Date(date.getFullYear(),date.getMonth(),date.getDate(),Number(parts[1]),Number(parts[2]))
   events=events.concat([{at:d.getTime(),title:title.trim().slice(0,200),notified:false}]).sort((a,b)=>a.at-b.at).slice(0,100);saveEvents();return true
 }
 function addStash(urls){
   const a=stash.slice()
   for(let i=0;i<urls.length&&a.length<30;i++){const u=String(urls[i]);if(u.startsWith("file:///")&&a.indexOf(u)<0)a.push(u)}
   stash=a;Plasmoid.configuration.stash=JSON.stringify(a);message=i18n("Файлы добавлены в закладки")
 }
 function saveTodo(){Plasmoid.configuration.todo=JSON.stringify(todos)}
 function addTodo(s,day){s=s.trim().slice(0,250);if(!s)return;todos=todos.concat([{text:s,done:false,day:day||""}]).slice(-50);saveTodo()}
 function parseQuick(text,day){
   quickPreview=null;quickRequest="--quickadd "+hex(text.slice(0,300))+" "+Qt.formatDate(now,"yyyy-MM-dd")+" "+Qt.formatDate(day,"yyyy-MM-dd")
   request(quickRequest)
 }
 function confirmQuick(){
   const p=quickPreview;if(!p||!p.title)return false
   if(p.minutes===null)addTodo(p.title,p.day)
   else {const v=p.day.split("-").map(Number);const d=new Date(v[0],v[1]-1,v[2]);if(!addEvent(d,("0"+Math.floor(p.minutes/60)).slice(-2)+":"+("0"+(p.minutes%60)).slice(-2),p.title))return false}
   quickPreview=null;quickRequest="";return true
 }
 function parseTimer(s){timerRequest="--timer-text "+hex(s.slice(0,100));request(timerRequest)}
 function setTimerSeconds(s){if(!Number.isFinite(s)||s<1||s>86400)return;Plasmoid.configuration.timerEnd=String(Date.now()+s*1000);timerWasRunning=true}
 function setTimer(minutes){setTimerSeconds(Math.max(1,Math.min(720,minutes))*60)}
 function extendTimer(){const t=Date.now();Plasmoid.configuration.timerEnd=String(Math.min(t+86400000,Math.max(t,timerEnd)+300000));timerWasRunning=true}

 function togglePin(id){
   const link="applications:"+id
   const items=String(Plasmoid.configuration.pinList).split(";").filter(Boolean)
   const pos=items.indexOf(link)
   if(pos>=0)items.splice(pos,1);else if(items.length<16)items.push(link)
   Plasmoid.configuration.pinList=items.join(";");kdeTaskModel.launcherList=items;if(pos>=0)removeFromFolder(id)
 }
 function pinned(id){return String(Plasmoid.configuration.pinList).split(";").indexOf("applications:"+id)>=0}
 Connections{target:root;function onQueryChanged(){if(root.nativeSearchScope&&root.nativeSearchTerm!==root.query.trim())root.clearNativeSearch()}function onFlyoutOpenChanged(){if(!root.flyoutOpen)root.clearNativeSearch()}function onPageChanged(){if(root.page!==0)root.clearNativeSearch()}}
 property int nativeSearchGeneration:0
 property string nativeSearchScope:""
 property string nativeSearchTerm:""
 function clearNativeSearch(){nativeSearchGeneration++;nativeSearchScope="";nativeSearchTerm="";if(typeof nativeRunnerLoader!=="undefined"&&nativeRunnerLoader){nativeRunnerLoader.active=false;nativeRunnerLoader.setSource("")}}
 function chooseNativeSearch(scope){const term=query.trim();if(!["settings","files","tools"].includes(scope)||((scope!=="tools")&&(term.length<3||term.length>200||/[\x00-\x1f\x7f]/.test(term))))return;clearNativeSearch();nativeSearchTerm=term;nativeSearchScope=scope;if(scope!=="tools"){const generation=nativeSearchGeneration;nativeRunnerLoader.setSource("NativeRunnerSearch.qml",{scope:scope,submitted:term,appletInterface:root,isCurrent:()=>root.nativeSearchGeneration===generation&&root.flyoutOpen&&root.page===0&&root.nativeSearchScope===scope&&root.nativeSearchTerm===term&&root.query.trim()===term});nativeRunnerLoader.active=true}}
 function handoffNativeSearch(){if(["settings","files"].includes(nativeSearchScope)&&nativeSearchTerm===query.trim())request("--krunner-query "+nativeSearchScope+" "+hex(nativeSearchTerm)+" "+nativeSearchGeneration)}
 function nativeStep(n){if(nativeSearchScope==="tools")return systemSearchTools.step(n);if(nativeSearchScope&&nativeRunnerLoader.item)return nativeRunnerLoader.item.step(n);return false}
 function nativeActivate(){if(nativeSearchScope==="tools")return systemSearchTools.activateSelected();if(nativeSearchScope&&nativeRunnerLoader.item)return nativeRunnerLoader.item.activateSelected();return false}
 function refreshSearch(){const q=query.trim();if(!q){calcResult=null;dateResult=null;webResult=null;request("--apps");if(steamSearch)request("--steam");return}const h=hex(q.slice(0,200));calcResult=null;dateResult=null;webResult=null;request("--search-web "+h);if(steamSearch)request("--steam-search "+h);request((learnSearch?"--search-learned ":"--search ")+h);request("--calc "+h);request("--datesum "+h+" "+Qt.formatDate(now,"yyyy-MM-dd"))}
 onQueryChanged: searchDelay.restart()
 Timer{id:searchDelay;interval:180;repeat:false;onTriggered:root.refreshSearch()}
 Timer{interval:1000;running:true;repeat:true;onTriggered:{
   root.now=new Date()
   root.remindEvents()
   if(root.focusEnd>0 && root.focusRemaining===0)root.finishFocus()
   if(root.focusBreakEnd>0&&root.focusBreakRemaining===0){Plasmoid.configuration.focusBreakEnd="0";root.message=i18n("Перерыв завершён")}
   if(root.remaining>0)root.timerWasRunning=true
   else if(root.timerWasRunning){root.timerWasRunning=false;Plasmoid.configuration.timerEnd="0";root.openPage(1);root.message=i18n("Таймер завершён");root.request("--alert "+root.hex("Таймер завершён"))}
 }}
 Timer{interval:root.powerSaving?5000:2500;running:!!root.metricDemand;repeat:true;triggeredOnStart:true;onTriggered:root.requestMetrics()}
 Timer{interval:root.powerSaving?5000:2500;running:root.mediaDemand;repeat:true;triggeredOnStart:true;onTriggered:root.requestMedia()}
 Timer{interval:6000;running:root.controlsDemand==="--controls";repeat:true;triggeredOnStart:true;onTriggered:root.requestControls()}
 Timer{interval:30000;running:root.controlsDemand.startsWith("--controls-panel ");repeat:true;triggeredOnStart:true;onTriggered:root.requestControls()}
 Timer{interval:900000;running:root.visible;repeat:true;triggeredOnStart:true;onTriggered:{root.request("--weather");root.request("--github");root.request("--github-calendar");root.request("--quotas")}}
 Component.onCompleted:{
   try{const data=JSON.parse(Plasmoid.configuration.todo);if(Array.isArray(data))todos=data}catch(e){}
   try{const a=JSON.parse(Plasmoid.configuration.calendarReminderSeen);if(a&&typeof a==="object"&&!Array.isArray(a))reminderSeen=a}catch(e){}
   try{const a=JSON.parse(Plasmoid.configuration.events);if(Array.isArray(a))events=a.filter(x=>x&&Number.isFinite(x.at)&&typeof x.title==="string")}catch(e){}
   try{const a=JSON.parse(Plasmoid.configuration.stash);if(Array.isArray(a))stash=a.filter(x=>typeof x==="string"&&x.startsWith("file:///"))}catch(e){}
   try{pinFolders=cleanFolders(JSON.parse(Plasmoid.configuration.pinFolders))}catch(e){}
   try{const a=JSON.parse(Plasmoid.configuration.recentApps);if(Array.isArray(a))recentApps=a.filter(x=>typeof x==="string"&&/^[a-f0-9]{2,2048}$/.test(x)).slice(0,15)}catch(e){}
   try{const a=JSON.parse(Plasmoid.configuration.screenTime);if(a&&typeof a==="object"&&!Array.isArray(a))screenTime=a}catch(e){}
   request("--motion");Qt.callLater(root.applyPanelBackground)
 }
 Plasma5Support.DataSource {
   id:engine;engine:"executable";connectedSources:[]
   onNewData:function(source,data){
     const requestState=root.pending[source];const generation=requestState?.generation;const walletGeneration=root.pending[source]?.walletGeneration;const targetGeneration=root.pending[source]?.aiGeneration;const typedQuery=root.pending[source]?.query;const mediaGeneration=root.pending[source]?.mediaGeneration;const lyricsGeneration=root.pending[source]?.lyricsGeneration;const lyricTrack=root.pending[source]?.track;delete root.pending[source];engine.disconnectSource(source)
     if(!requestState||requestState.localized&&requestState.language!==root.uiLanguage)return
     const cmd=requestState.command
     // Reject a response from an earlier visibility/demand epoch, including a fast
     // hide/show ABA. Retry only when the current request has the same source.
     if((cmd==="--metrics"||cmd.startsWith("--metrics-panel "))&&!PollDemand.current(cmd,requestState.metricPollEpoch,root.metricDemand,root.metricPollEpoch)){if(cmd===root.metricDemand)Qt.callLater(root.requestMetrics);return}
     if((cmd==="--controls"||cmd.startsWith("--controls-panel "))&&!PollDemand.current(cmd,requestState.controlsPollEpoch,root.controlsDemand,root.controlsPollEpoch)){if(cmd===root.controlsDemand)Qt.callLater(root.requestControls);return}
     if(cmd.startsWith("--media ")&&(!root.mediaDemand||requestState.mediaPollEpoch!==root.mediaPollEpoch)){if(root.mediaDemand&&cmd===root.mediaCommand())Qt.callLater(root.requestMedia);return}

     const clipSelection=cmd.match(/^--clipboard-(preview|qr) ([0-9]+) ([0-9a-f]{16}) ([0-9]+)$/)
     if(clipSelection){
       if(root.page===4&&root.flyoutOpen&&generation===root.clipGeneration){
         let v=null
         try{if(data["exit code"]===0)v=JSON.parse(data.stdout)}catch(e){}
         clipPane.acceptPreview(Number(clipSelection[4]),Number(clipSelection[2]),clipSelection[3],v,clipSelection[1])
       }
       return
     }
     if(data["exit code"]!==0){if(cmd===root.mediaCommand()&&mediaGeneration===root.mediaGeneration){root.media={available:false,playing:false,title:"",artist:"",players:root.media.players||[],reason:"bus_unavailable"};root.currentTrack="";root.lyricAssociations=[];root.clearLyrics()}if(cmd.startsWith("--clipboard-wallet")&&root.page===4&&root.flyoutOpen&&generation===root.clipGeneration&&walletGeneration===root.walletGeneration)root.walletUnavailable();if(cmd.startsWith("--ai-target")&&root.page===3&&root.flyoutOpen&&targetGeneration===root.aiTargetGeneration){root.aiTargetLoading=false;root.aiTargetResult=i18n("Действие с экспортом задач не подтверждено")}if(cmd==="--bluetooth-battery")root.btInfo={available:false,devices:[]};if(cmd.startsWith("--action ")||cmd.startsWith("--launch ")||cmd.startsWith("--media-action ")||cmd.startsWith("--media-seek ")||cmd.startsWith("--media-volume ")||cmd.startsWith("--steam-launch "))root.message=i18n("Команда недоступна на этой системе");return}
     if(cmd.startsWith("--alert "))return
     if(cmd.startsWith("--action ")){root.requestControls();return}
     if(cmd.startsWith("--media-action ")||cmd.startsWith("--media-seek ")||cmd.startsWith("--media-volume ")){root.requestMedia();return}
     if(cmd.startsWith("--steam-launch ")){root.flyoutOpen=false;return}
     if(cmd.startsWith("--launch ")){root.rememberLaunch(cmd.slice(9));if(root.learnSearch&&typedQuery)root.request("--habit-learn "+cmd.slice(9)+" "+root.hex(typedQuery.slice(0,100)));root.flyoutOpen=false;return}
     try{
       const value=JSON.parse(data["stdout"])
       if(cmd==="--metrics"||cmd.startsWith("--metrics-panel ")){root.stats=value;if(value.cpu!==null)root.history=root.history.concat([value.cpu]).slice(-32)}
       else if(cmd.startsWith("--wallpaper ")){if(root.sampleWallpaper)root.wallpaperFile=typeof value==="string"&&value.startsWith("/")?value:""}
       else if(cmd.startsWith("--app-pin-drop ")){if(value.ok&&Plasmoid.immutability!==PlasmaCore.Types.SystemImmutable){for(const id of value.ids){if(kdeTaskModel.launcherPosition("applications:"+id)===-1&&kdeTaskModel.launcherList.length<16)kdeTaskModel.requestAddLauncher("applications:"+id)}kdeTaskModel.syncLaunchers();Qt.callLater(()=>{Plasmoid.configuration.pinList=Array.from(kdeTaskModel.launcherList).map(String).join(";");root.pinFolders=root.cleanFolders(root.pinFolders);root.saveFolders()})}}
       else if(cmd.startsWith("--window-move "))root.message=value.ok?(value.status==="moved"?i18n("Окно перемещено"):i18n("Окно уже на экране")):i18n("Перемещение окна не подтверждено")
       else if(cmd==="--taskmanager"&&!taskManagerLoader.item?.resourceEnabled)root.taskData=value
       else if(cmd==="--taskmanager-resources"&&taskManagerLoader.item?.resourceEnabled)root.taskData=value
       else if(cmd==="--startups")root.startupData=value
       else if(cmd.startsWith("--taskmanager-terminate ")||cmd.startsWith("--startup-set ")||cmd==="--startups-native"){root.taskResult=value.message|| (value.ok?i18n("Операция выполнена"):i18n("Операция не подтверждена"));if(cmd.startsWith("--startup-set "))root.request("--startups");if(cmd.startsWith("--taskmanager-terminate ")&&taskManagerLoader.item)taskManagerLoader.item.refreshList()}
       else if(cmd==="--quick-layout")root.keyboardStatus=value
       else if(cmd.startsWith("--quick-layout-set ")){if(!value.ok)root.message=i18n("Смена раскладки не подтверждена");root.request("--quick-layout")}
       else if(cmd==="--volume-state")root.volumeEvent(value)
       else if(cmd==="--capsule-privacy")root.privacyStatus=value
       else if(cmd==="--removable")root.usbInfo=value
       else if(cmd==="--bluetooth-battery")root.btInfo=value&&Array.isArray(value.devices)?value:{available:false,devices:[]}
       else if(cmd==="--app-manager"||cmd.startsWith("--app-reveal ")){if(!value.ok)root.message=i18n("Действие недоступно")}
       else if(cmd==="--habit-clear"){root.message=value.ok?i18n("История выбора удалена"):i18n("Не удалось удалить историю")}
       else if(cmd.startsWith("--prefs-import ")){root.importedPrefs=value.ok?value.prefs:null;root.message=value.ok?i18n("Проверь импортируемые настройки"):i18n("Файл настроек не подходит")}
       else if(cmd.startsWith("--prefs-export "))root.message=value.ok?i18n("Настройки сохранены"):i18n("Не удалось сохранить; выбери новый файл .json")
       else if(cmd==="--wave"){if(root.waveEnabled&&root.media.playing){root.waveAvailable=value.available;root.waveBands=value.bands||[]}}
       else if(cmd===root.mediaCommand()&&mediaGeneration===root.mediaGeneration){
         const track=LyricAssociation.identity(value);const changed=track!==root.currentTrack
         if(!value.available||!track)root.lyricAssociations=[]
         if(track!==root.currentTrack){root.currentTrack=track;root.clearLyrics();root.restoreLyrics(value);root.waveBands=[];root.waveAvailable=false}
         root.mediaSampledAt=Date.now();root.media=value
         if(changed&&Plasmoid.configuration.lyricCatalogAuto&&root.lyricLines.length===0)root.discoverLyrics()
       }
       else if(cmd===root.lyricDiscoveryRequest&&mediaGeneration===root.mediaGeneration&&lyricsGeneration===root.lyricsGeneration&&lyricTrack===root.currentTrack&&root.media.available){root.lyricCatalogCandidates=value.available?value.candidates||[]:[];if(Plasmoid.configuration.lyricCatalogAuto&&root.lyricCatalogCandidates.length===1&&root.lyricLines.length===0)root.loadCatalogLyrics(root.lyricCatalogCandidates[0].id)}
       else if(cmd===root.lyricLoadRequest&&mediaGeneration===root.mediaGeneration&&lyricsGeneration===root.lyricsGeneration&&lyricTrack===root.currentTrack&&root.media.available&&value.available)root.acceptLyrics(value.lines)
       else if(cmd.startsWith("--lyrics ")&&mediaGeneration===root.mediaGeneration&&lyricsGeneration===root.lyricsGeneration&&lyricTrack===root.currentTrack&&root.media.available)root.acceptLyrics(value)
       else if(cmd==="--idle")root.trackIdle(value)
       else if(cmd==="--clipboard-history"&&root.page===4&&root.flyoutOpen&&generation===root.clipGeneration){root.clipboardItems=value.items||[];root.clipboardAvailable=value.available}
       else if((cmd==="--clipboard-wallet-status"||cmd.startsWith("--clipboard-wallet-status "))&&root.page===4&&root.flyoutOpen&&generation===root.clipGeneration&&walletGeneration===root.walletGeneration){if(value.open!==true)root.walletUnavailable()}
       else if((cmd.startsWith("--clipboard-wallet-pins ")||cmd.startsWith("--clipboard-wallet-pin ")||cmd.startsWith("--clipboard-wallet-unpin "))&&root.page===4&&root.flyoutOpen&&generation===root.clipGeneration&&walletGeneration===root.walletGeneration){
         if(value.ok===true){if(clipPane.showingPins&&clipPane.walletMode){root.walletPins=value.items||[];root.walletPinsAvailable=true}root.walletPinMessage=i18n("Закреплённые записи KWallet обновлены");root.message=root.walletPinMessage}else{root.walletUnavailable();if(value.reason==="limit")root.walletPinMessage=i18n("Достигнут лимит KWallet: 20 записей / 64 КиБ");else if(value.reason==="wallet_changed")root.walletPinMessage=i18n("Записи изменились; обнови список KWallet");else if(value.reason==="protected_or_changed")root.walletPinMessage=i18n("Запись изменилась или защищена");root.message=root.walletPinMessage}}
       else if(cmd.startsWith("--clipboard-wallet-text ")&&root.page===4&&root.flyoutOpen&&generation===root.clipGeneration&&walletGeneration===root.walletGeneration){if(value.available&&clipPane.showingPins&&clipPane.walletMode&&root.walletPinsAvailable){hiddenCopy.text=value.text;hiddenCopy.selectAll();hiddenCopy.copy();hiddenCopy.text="";root.message=i18n("Текст скопирован")}else root.walletUnavailable()}
       else if((cmd==="--clipboard-pins"||cmd.startsWith("--clipboard-pin ")||cmd.startsWith("--clipboard-unpin "))&&root.page===4&&root.flyoutOpen&&generation===root.clipGeneration){root.clipboardPins=value.ok?(value.items||[]):[];root.clipboardPinsAvailable=value.ok===true;root.message=value.ok?i18n("Закреплённые записи обновлены"):i18n("Не удалось открыть или изменить закреплённые записи")}
       else if((cmd.startsWith("--clipboard-text ")||cmd.startsWith("--clipboard-pinned-text "))&&root.page===4&&root.flyoutOpen&&generation===root.clipGeneration){const closeAfter=cmd===root.clipboardCloseRequest;if(closeAfter)root.clipboardCloseRequest="";if(value.available){hiddenCopy.text=value.text;hiddenCopy.selectAll();hiddenCopy.copy();hiddenCopy.text="";root.message=i18n("Текст скопирован");if(closeAfter)root.flyoutOpen=false}else root.message=i18n("История изменилась или запись защищена")}
       else if(cmd.startsWith("--markup-save ")&&root.page===4&&root.flyoutOpen&&generation===root.clipGeneration){markupPane.busy=false;markupPane.status=value.ok?i18n("Копия сохранена"):i18n("Не удалось сохранить: выбери новое имя SVG")}
       else if(cmd.startsWith("--qr ")&&root.page===4&&root.flyoutOpen&&generation===root.clipGeneration)root.qrData=value
       else if(cmd.startsWith("--ocr ")&&root.page===4&&root.flyoutOpen&&generation===root.clipGeneration)root.ocrResult=value
       else if(cmd==="--downloads"&&root.page===4&&root.flyoutOpen&&generation===root.clipGeneration)root.downloads=value.items||[]

       else if(cmd==="--screenshots "+root.hex(root.screenshotDir)&&requestState.screenshotGeneration===root.screenshotGeneration)root.processScreenshots(value)
       else if(cmd==="--downloads-watch")root.processDownloadWatch(value)
       else if(cmd===root.primaryRequest&&cmd.startsWith("--primary-calendar ")){
         root.primaryData=value.available&&value.week_start===root.calendarWeekStart&&value.days?.length===42?value:({available:false})
         if(root.primaryData.available){const last=root.localDate(value.days[41].date);last.setDate(last.getDate()+1);root.readCalendar(calendarView.year,calendarView.month,value.days[0].date,Qt.formatDate(last,"yyyy-MM-dd"));calendarView.selected=root.localDate(value.anchor)}
       }
       else if(cmd===root.altRequest&&cmd.startsWith("--alt-calendar ")){root.altDays=value.days||{};root.altAvailable=value.available}
       else if(cmd===root.calendarRequest&&cmd.startsWith("--calendar-file ")&&root.calendarFile){root.calendarAvailable=value.available;root.calendarLoading=false;root.localCalendarEvents=value.events||[]}
       else if(cmd==="--controls"||cmd.startsWith("--controls-panel "))root.ctl=value
       else if(cmd===root.quickRequest&&cmd.startsWith("--quickadd ")&&root.page===1&&root.flyoutOpen)root.quickPreview=value
       else if(cmd===root.timerRequest&&cmd.startsWith("--timer-text ")&&root.page===1&&root.flyoutOpen){root.timerRequest="";if(value!==null)root.setTimerSeconds(value);else root.message=i18n("Не удалось распознать длительность")}
       else if(root.steamSearch&&((cmd==="--steam"&&!root.query.trim())||cmd==="--steam-search "+root.hex(root.query.trim().slice(0,200))))root.steamGames=value
       else if(cmd.startsWith("--krunner-query ")){if(cmd==="--krunner-query "+root.nativeSearchScope+" "+root.hex(root.nativeSearchTerm)+" "+root.nativeSearchGeneration&&value.ok){root.clearNativeSearch();root.flyoutOpen=false}else if(cmd==="--krunner-query "+root.nativeSearchScope+" "+root.hex(root.nativeSearchTerm)+" "+root.nativeSearchGeneration&&!value.ok)root.message=i18n("Не удалось открыть выбранный поиск KDE")}
       else if(cmd==="--search-web "+root.hex(root.query.trim().slice(0,200)))root.webResult=value
       else if(cmd==="--datesum "+root.hex(root.query.trim().slice(0,200))+" "+Qt.formatDate(root.now,"yyyy-MM-dd"))root.dateResult=value
       else if(cmd==="--motion")root.motion=value
       else if(cmd==="--weather")root.weather=value
       else if(cmd==="--github")root.github=value
       else if(cmd==="--github-calendar")root.githubCalendar=value&&value.mode==="contribution_calendar"?value:({available:false})
       else if(cmd===root.aiDiscoveryRequest)root.aiCatalogCandidates=value.available?value.candidates||[]:[]
       else if(cmd===root.aiSampleRequest){root.discoveredAccounts=value.available?value.accounts||[]:[];root.discoveredProfiles=value.available?value.profiles||[]:[]}
       else if(cmd==="--ai-status"){root.aiStatusAccounts=value.accounts||[];aiCompletions.sample(value.completion_sources||[],Date.now())}
       else if(cmd.startsWith("--ai-targets ")&&root.page===3&&root.flyoutOpen&&targetGeneration===root.aiTargetGeneration){root.aiTargetData=value;root.aiTargetLoading=false}
       else if(cmd.startsWith("--ai-target-open ")&&root.page===3&&root.flyoutOpen&&targetGeneration===root.aiTargetGeneration){root.aiTargetResult=value.ok?i18n("Запрошено открытие в локальном приложении"):i18n("Открытие не подтверждено: обнови экспорт или проверь приложение")}
       else if(cmd.startsWith("--ai-target-export ")&&root.page===3&&root.flyoutOpen&&targetGeneration===root.aiTargetGeneration){root.aiTargetResult=value.ok?i18n("Итоги сохранены без ID и путей"):i18n("Не удалось сохранить итоги; выбери новый JSON-файл")}
       else if(cmd==="--quotas")root.exportedLimits=(value.providers||[]).filter(x=>x.available).map(x=>({name:x.provider,provider:x.provider,balance:x.balance,observed_at:x.observed_at,windows:(x.windows||[]).map(w=>({label:w.label,used_percent:w.used_percent,remaining_percent:w.remaining_percent,window_minutes:w.window_minutes,resets_at:w.resets_at,observed_at:x.observed_at}))}))
       else if(cmd==="--limits") {const a=Array.isArray(value)?value:(value.accounts||[]);root.limits=a.filter(x=>x&&typeof x.name==="string"&&Array.isArray(x.windows))}
       else if(cmd==="--apps"&&!root.query.trim()){root.startInventory=Array.isArray(value)?value:[];root.apps=root.startInventory}
       else if(cmd===(root.learnSearch?"--search-learned ":"--search ")+root.hex(root.query.trim().slice(0,200)))root.apps=value
       else if(cmd==="--calc "+root.hex(root.query.trim().slice(0,200)))root.calcResult=value
     }catch(e){if(cmd.startsWith("--clipboard-wallet")&&root.page===4&&root.flyoutOpen&&generation===root.clipGeneration&&walletGeneration===root.walletGeneration)root.walletUnavailable();else if(cmd.startsWith("--ai-target")&&root.page===3&&root.flyoutOpen&&targetGeneration===root.aiTargetGeneration){root.aiTargetLoading=false;root.aiTargetResult=i18n("Действие с экспортом задач не подтверждено")}else if(cmd==="--bluetooth-battery")root.btInfo={available:false,devices:[]};else if(cmd==="--limits")root.message=i18n("Некорректный файл лимитов");else root.message=i18n("Некорректный ответ ядра")}
   }
 }
 Tasks.TasksModel{
   id:kdeTaskModel
   groupMode:Plasmoid.configuration.dockSeparateWindows?Tasks.TasksModel.GroupDisabled:Tasks.TasksModel.GroupApplications
   filterByScreen:Plasmoid.configuration.tasksForScreen===true
   screenGeometry:root.screenGeometry
   groupingWindowTasksThreshold:0
   taskReorderingEnabled:true
   sortMode:Tasks.TasksModel.SortManual
   launchInPlace:true
   hideActivatedLaunchers:true
   launcherList:String(Plasmoid.configuration.pinList).split(";").filter(Boolean)
 }
 fullRepresentation: Item {
   id:bar
   Component.onCompleted:root.panelAnchor=bar
   Component.onDestruction:if(root.panelAnchor===bar)root.panelAnchor=null
   readonly property bool vertical:Plasmoid.formFactor===PlasmaCore.Types.Vertical
   readonly property string nativeEdge:Plasmoid.location===PlasmaCore.Types.TopEdge?"top":Plasmoid.location===PlasmaCore.Types.LeftEdge?"left":Plasmoid.location===PlasmaCore.Types.RightEdge?"right":"bottom"
   function ownRanges(){let a=[];const rep=bar.vertical?vRepeater:islandRepeater;const row=bar.vertical?verticalBar:islandsRow;if(!rep||!row)return a;for(let i=0;i<rep.count;i++){const o=rep.itemAt(i);if(o&&!o.isSpacer&&o.visible){const q=bar.mapFromItem(row,o.x,o.y);a.push({start:bar.vertical?q.y:q.x,size:bar.vertical?o.height:o.width})}}return a}
   PanelReveal{
     id:panelReveal
     motionEnabled:Plasmoid.configuration.panelRevealWave&&root.animated&&!root.calmMotion&&!root.islandEditing&&root.dedicatedSmoothPanel
     pointerFallback:Plasmoid.configuration.panelRevealHoverFallback||root.nativePanelHideMode==="autohide"||root.nativePanelHideMode==="dodgewindows"
     nativeShown:bar.visible&&(bar.Window.window?.visible??false)
     departureEnabled:Plasmoid.configuration.panelRevealDepartureHint&&panelPresenceLoader.status===Loader.Ready&&panelPresenceLoader.item?.nativeAutoHide===true&&panelPresenceLoader.item?.exposed===true&&!root.flyoutOpen
     vertical:bar.vertical;edge:bar.nativeEdge;extent:bar.vertical?bar.height:bar.width;depth:bar.vertical?bar.width:bar.height;motionScale:root.motionScale
     rangeProvider:()=>bar.ownRanges()
   }
   Loader{
     id:panelPresenceLoader
     active:Plasmoid.configuration.panelRevealWave&&Plasmoid.configuration.panelRevealDepartureHint&&root.animated&&!root.calmMotion&&!root.islandEditing&&root.dedicatedSmoothPanel
     source:"PanelPresenceBridge.qml"
     onLoaded:{item.anchorItem=bar;item.watchEnabled=true}
   }
   Connections{
     target:panelPresenceLoader.item;ignoreUnknownSignals:true
     function onLocalLeft(position){if(!root.flyoutOpen&&panelReveal.departureEnabled)panelReveal.beginDeparture(bar.vertical?position.y:position.x)}
     function onLocalEntered(position){panelReveal.cancelDeparture()}
     function onSuspended(){panelReveal.cancelDeparture()}
   }
   Connections{target:root;function onFlyoutOpenChanged(){if(root.flyoutOpen)panelReveal.cancelDeparture()}}
   function revealFrom(row,point){const pos=bar.mapFromItem(row,point.x,point.y);panelReveal.enter(bar.vertical?pos.y:pos.x)}
   property var glassItems:[]
   readonly property bool dedicatedBlur:root.smoothPanelOwner!==null&&root.transparentPanel&&root.glassMode==="live"&&!colors.contrast&&!root.powerSaving
   readonly property bool blurActive:barBlurLoader.status===Loader.Ready&&barBlurLoader.item?.blurActive===true
   function collectGlass(){let a=[];const rep=bar.vertical?vRepeater:islandRepeater;for(let i=0;i<rep.count;i++){const o=rep.itemAt(i);if(o?.glassItem)a.push(o.glassItem)}glassItems=a}
   Loader{id:barBlurLoader;active:bar.dedicatedBlur;source:"BlurBridge.qml";onLoaded:{item.blurAnchor=bar;item.blurIslands=Qt.binding(()=>bar.glassItems);item.blurEnabled=Qt.binding(()=>bar.dedicatedBlur);item.shapeRevision=Qt.binding(()=>Plasmoid.configuration.glassCorners);bar.collectGlass()}}

   Layout.minimumWidth:vertical?42:Math.min(640,Layout.preferredWidth)
   Layout.preferredWidth:vertical?52:1050
   Layout.fillWidth:true
   Layout.minimumHeight:vertical?160:38
   Layout.preferredHeight:vertical?780:52
   readonly property var islandComponents:({ai:islandai,cpu:islandcpu,ram:islandram,clock:islandclock,pill:islandpill,dock:islanddock,disk:islanddisk,gpu:islandgpu,network:islandnetwork,battery:islandbattery,btbattery:islandbtbattery,weather:islandweather,wallpaper:islandwallpaper,github:islandgithub,screentime:islandscreentime,diskio:islanddiskio,desktops:islanddesktops,tray:islandtray,showDesktop:islandshowDesktop,layout:islandlayout})
   readonly property var displayedIslands:root.islandOrder.filter(k=>root.islandEditing||(!(bar.width<colors.unit(850)&&k==="ram"&&root.islandOrder.includes("cpu"))&&!(bar.width<colors.unit(950)&&k==="disk")&&!(k==="layout"&&root.keyboardStatus.available&&root.keyboardStatus.layouts.length<2)&&!(k==="btbattery"&&root.btRingsVisible.length===0)&&!(k==="pill"&&root.idlePillHidden)))
   readonly property var displayedVertical:root.islandOrder.filter(k=>root.islandEditing||(!(k==="layout"&&root.keyboardStatus.available&&root.keyboardStatus.layouts.length<2)&&!(k==="btbattery"&&root.btRingsVisible.length===0)&&!(k==="pill"&&root.idlePillHidden)))
   property int groupEpoch:0
   function measureGroups(rep,verticalKeys){
     const epoch=groupEpoch
     const keys=verticalKeys?displayedVertical:displayedIslands
     const lookup={}
     if(rep)for(let i=0;i<rep.count;i++){const o=rep.itemAt(i);if(o&&!o.isSpacer)lookup[o.modelData]=o}
     return keys.map(k=>({key:k,preferred:lookup[k]?.groupDesired??(verticalKeys?42:90),minimum:lookup[k]?.groupMinimum??(verticalKeys?30:44)}))
   }
   readonly property int verticalDoneHeight:Math.max(34,colors.unit(34))
   readonly property real horizontalGroupExtent:Math.max(0,islandsRow.width-(root.islandEditing?83:0))
   readonly property real verticalGroupExtent:Math.max(0,verticalBar.height-(root.islandEditing?verticalDoneHeight+5:0))
   readonly property var horizontalGroupSizes:root.groupedPlacement&&!bar.vertical?measureGroups(islandRepeater,false):[]
   readonly property var verticalGroupSizes:root.groupedPlacement&&bar.vertical?measureGroups(vRepeater,true):[]
   readonly property var horizontalPlan:root.groupedPlacement&&!bar.vertical?IslandGroups.plan(horizontalGroupSizes,root.islandGroups,horizontalGroupExtent,8):IslandGroups.empty()
   readonly property var verticalPlan:root.groupedPlacement&&bar.vertical?IslandGroups.plan(verticalGroupSizes,root.islandGroups,verticalGroupExtent,5):IslandGroups.empty()

   // Under the existing island delegates. The handler rejects every occupied
   // tile range, even if its own child did not consume the wheel event.
   Loader{id:barWheelLoader;anchors.fill:parent;z:-1;active:root.barWheelMode!=="none";sourceComponent:BarWheelArea{mode:root.barWheelMode;vertical:bar.vertical;binary:root.binary;rangeProvider:()=>bar.ownRanges();blocked:root.flyoutOpen||root.popupVisible||root.islandEditing||panelReveal.running||!bar.visible;onVolumeChanged:state=>{if(Plasmoid.configuration.volumePill)root.volumeEvent(state)}}}
   RowLayout {
     id:islandsRow
     HoverHandler{id:barHover;onHoveredChanged:if(hovered)Qt.callLater(()=>bar.revealFrom(islandsRow,barHover.point.position))}
     visible:!bar.vertical
     anchors.centerIn:parent
     width:Math.max(1,root.groupedPlacement?parent.width-6:Math.min(parent.width-6,implicitWidth))
     height:Math.max(1,parent.height-4)
     spacing:root.groupedPlacement?0:8
     Repeater {
       id:islandRepeater
       onItemAdded:Qt.callLater(()=>{bar.collectGlass();bar.groupEpoch++})
       onItemRemoved:Qt.callLater(()=>{bar.collectGlass();bar.groupEpoch++})
       model:bar.vertical?[]:root.groupedPlacement?IslandGroups.model(root.islandGroups,bar.displayedIslands):bar.displayedIslands
       delegate:Item {
         id:tile
         required property string modelData
         required property int index
         readonly property Item glassItem:widget.item
         readonly property bool isSpacer:modelData.startsWith("@")
         property real widthWanted:widget.item?Math.max(44,widget.item.Layout.preferredWidth):90
         Behavior on widthWanted{enabled:tile.modelData==="dock"&&root.animated&&!root.calmMotion&&!root.islandEditing;NumberAnimation{duration:Math.round(190*root.motionScale);easing.type:Easing.OutCubic}}
         readonly property real groupDesired:widthWanted
         readonly property real groupMinimum:Math.min(widthWanted,modelData==="dock"?DockMetrics.minimumIsland(kdeTaskModel.count,Math.max(1,islandsRow.height),root.dockTrashEnabled):(modelData==="tray"||(modelData==="clock"&&root.clockHasBattery))?(widget.item?.Layout.minimumWidth??44):44)
         readonly property real plannedWidth:root.groupedPlacement?((isSpacer?bar.horizontalPlan.gaps[modelData]:bar.horizontalPlan.widths[modelData])??0):widthWanted
         visible:!root.groupedPlacement||isSpacer||plannedWidth>0
         Layout.preferredWidth:plannedWidth
         Layout.minimumWidth:root.groupedPlacement?plannedWidth:groupMinimum
         Layout.maximumWidth:root.groupedPlacement?plannedWidth:Number.POSITIVE_INFINITY
         Layout.fillHeight:true
         Layout.fillWidth:!root.groupedPlacement
         Loader{id:widget;width:tile.width;height:tile.height;active:!tile.isSpacer;onItemChanged:Qt.callLater(bar.collectGlass);sourceComponent:tile.isSpacer?null:bar.islandComponents[tile.modelData]
           readonly property var wave:panelReveal.state(bar.mapFromItem(islandsRow,tile.x,tile.y).x,tile.width)
           property real hoverLift:root.animated&&!root.calmMotion&&!root.islandEditing&&barHover.hovered?-3*Math.exp(-Math.abs(barHover.point.position.x-(tile.x+tile.width/2))/100):0
           Behavior on hoverLift{enabled:root.animated;NumberAnimation{duration:Math.round(160*root.motionScale);easing.type:Easing.OutCubic}}
           x:wave.along;y:wave.perp+(panelReveal.running?0:hoverLift);opacity:wave.opacity;scale:wave.scale;transformOrigin:Item.Center
         }
         Rectangle{anchors.fill:parent;visible:root.islandEditing&&!tile.isSpacer;radius:height/2;color:dragArea.pressed?"#55805cf6":"#22805cf6";border.width:1;border.color:root.accent}
         MouseArea{
           id:dragArea;anchors.fill:parent;enabled:root.islandEditing&&!tile.isSpacer;hoverEnabled:enabled;visible:enabled;cursorShape:!enabled?Qt.ArrowCursor:pressed?Qt.ClosedHandCursor:Qt.OpenHandCursor
           onReleased:function(event){
             const local=mapToItem(islandsRow,event.x,event.y)
             if(root.groupedPlacement){root.dropGroupedIsland(tile.modelData,local.x,bar.horizontalGroupSizes,bar.horizontalGroupExtent,8);return}
             let best=null,dist=Infinity
             for(let i=0;i<islandRepeater.count;i++){const o=islandRepeater.itemAt(i);if(!o)continue;const d=Math.abs(local.x-(o.x+o.width/2));if(d<dist){dist=d;best=o}}
             if(best)root.moveIsland(tile.modelData,best.modelData)
           }
         }
       }
     }
     GlassButton{visible:root.islandEditing;text:i18n("Готово");Layout.preferredWidth:75;Layout.minimumWidth:root.groupedPlacement?75:Math.min(implicitWidth,colors.unit(34));Layout.maximumWidth:root.groupedPlacement?75:Number.POSITIVE_INFINITY;Layout.leftMargin:root.groupedPlacement?8:0;Layout.fillHeight:true;onClicked:root.islandEditing=false}
   }
   Component{id:islandai;Glass{
       Layout.preferredWidth:root.aiBarRows.length>0?(root.aiQuotaDetail==="current"?Math.min(156,38+root.aiBarRows.length*28):quotaIsland.naturalWidth):(bar.width<colors.unit(850)?42:92)
       Layout.fillHeight:true;alphaGlass:root.alphaGlass;accent:root.accent;wallpaperTint:root.wallpaperColor;wallpaperBackdrop:root.panelWallpaper;wallpaperPreview:root.wallpaperPreview;wallpaperScreen:root.screenGeometry;animated:root.animated
       AiQuotaIsland{id:quotaIsland;anchors.fill:parent;rows:root.aiBarRows;detailMode:root.aiQuotaDetail;countMode:root.aiQuotaCount;accountCount:root.aiPlans.filter(p=>p.seat!=="hidden").length;accent:root.accent}
       MouseArea{anchors.fill:parent;hoverEnabled:true;cursorShape:Qt.ArrowCursor;QQC2.ToolTip.visible:containsMouse&&!root.flyoutOpen;QQC2.ToolTip.delay:550;QQC2.ToolTip.text:i18n("Лимиты ИИ")+(quotaIsland.fullSummary?" · "+(root.aiQuotaCount==="used"?i18n("Израсходовано"):i18n("Остаток"))+"\n"+quotaIsland.fullSummary:"");onClicked:root.openPage(3)}
     }}
   Component{id:islandcpu;Glass {
       id:sys;readonly property bool combined:bar.width<colors.unit(850)&&root.islandOrder.includes("ram");Layout.preferredWidth:root.panelMeterMode==="full"?(bar.width<colors.unit(850)?118:112):(combined?90:52);Layout.minimumWidth:root.panelMeterMode==="full"?105:44;Layout.fillHeight:true;alphaGlass:root.alphaGlass;accent:root.accent;wallpaperTint:root.wallpaperColor;wallpaperBackdrop:root.panelWallpaper;wallpaperPreview:root.wallpaperPreview;wallpaperScreen:root.screenGeometry;animated:root.animated;highlighted:sysMouse.containsMouse
       RowLayout{visible:root.panelMeterMode==="full";anchors.fill:parent;anchors.leftMargin:Math.min(sys.width*.25,Math.max(10,sys.height*.25));anchors.rightMargin:anchors.leftMargin;anchors.topMargin:Math.min(5,sys.height*.10);anchors.bottomMargin:anchors.topMargin;spacing:Math.min(9,sys.width*.04)
         MetricBar{label:"CPU";value:root.stats.cpu;accent:root.accent;animated:root.animated;Layout.fillWidth:true;Layout.fillHeight:true;compact:true}
         MetricBar{visible:bar.width<colors.unit(850)&&root.islandOrder.includes("ram");label:"RAM";value:root.stats.ram;accent:"#75d9e3";animated:root.animated;Layout.fillWidth:true;Layout.fillHeight:true;compact:true}
       }
       Loader{active:root.panelMeterMode!=="full";visible:active;anchors.fill:parent;anchors.margins:2;sourceComponent:RowLayout{spacing:2
         PanelMeter{Layout.fillWidth:true;Layout.fillHeight:true;form:root.panelMeterMode;label:"CPU";percent:Meter.percent(root.stats.cpu);accent:root.accent}
         PanelMeter{visible:sys.combined;Layout.fillWidth:true;Layout.fillHeight:true;form:root.panelMeterMode;label:"RAM";percent:Meter.percent(root.stats.ram);accent:"#75d9e3"}
       }}
       MouseArea{id:sysMouse;anchors.fill:parent;hoverEnabled:true;cursorShape:Qt.ArrowCursor;QQC2.ToolTip.visible:containsMouse&&!root.flyoutOpen;QQC2.ToolTip.delay:550;QQC2.ToolTip.text:i18n("Системные показатели")+" · CPU "+root.pct(root.stats.cpu)+" · RAM "+root.pct(root.stats.ram);onClicked:root.openPage(2)}
     }}
   Component{id:islandram;Glass{id:ramCapsule;Layout.preferredWidth:root.panelMeterMode==="full"?114:52;Layout.fillHeight:true;alphaGlass:root.alphaGlass;accent:root.accent;wallpaperTint:root.wallpaperColor;wallpaperBackdrop:root.panelWallpaper;wallpaperPreview:root.wallpaperPreview;wallpaperScreen:root.screenGeometry;animated:root.animated
       MetricBar{visible:root.panelMeterMode==="full";anchors.fill:parent;anchors.leftMargin:Math.min(ramCapsule.width*.25,Math.max(10,ramCapsule.height*.25));anchors.rightMargin:anchors.leftMargin;anchors.topMargin:Math.min(5,ramCapsule.height*.10);anchors.bottomMargin:anchors.topMargin;compact:true;label:"RAM";value:root.stats.ram;accent:"#75c4d2";animated:root.animated}
       Loader{active:root.panelMeterMode!=="full";visible:active;anchors.fill:parent;anchors.margins:2;sourceComponent:PanelMeter{form:root.panelMeterMode;label:"RAM";percent:Meter.percent(root.stats.ram);accent:"#75c4d2"}}
       MouseArea{anchors.fill:parent;hoverEnabled:true;cursorShape:Qt.ArrowCursor;onClicked:root.openPage(2)}
     }}
   Component{id:islandclock;Glass {
       id:clock;readonly property bool expanded:width>=colors.unit(100);readonly property bool showDate:root.statusClock&&root.clockDateMode!=="off"&&Plasmoid.configuration.clockDateBelow&&width>=colors.unit(65)&&height>=colors.line(15)+colors.line(10)+4;readonly property bool inlineDate:root.statusClock&&root.clockDateMode!=="off"&&!Plasmoid.configuration.clockDateBelow&&width>=colors.unit(115);readonly property real batteryReserve:root.clockHasBattery?clockBatteryBadge.implicitWidth+colors.unit(8):0
       readonly property real optionalReserve:colors.unit(22)+batteryReserve+colors.unit(root.clockWide?112:64)
       readonly property real weatherReserve:clockWeather.text?clockWeather.implicitWidth+colors.unit(8):0
       readonly property real privacyReserve:colors.unit(root.clockStatusExtra)
       readonly property bool spareStatusRoom:!root.clockHasBattery||clock.width>=clock.optionalReserve+clock.weatherReserve+clock.privacyReserve+colors.unit(50)
       Layout.preferredWidth:(bar.width<colors.unit(850)?colors.unit(120):colors.unit(165))+(root.clockWide?colors.unit(55):0)+colors.unit(root.clockStatusExtra)+batteryReserve;Layout.minimumWidth:root.clockHasBattery?Math.min(Layout.preferredWidth,colors.unit(88)+batteryReserve):100;Layout.fillHeight:true;alphaGlass:root.alphaGlass;accent:root.accent;wallpaperTint:root.wallpaperColor;wallpaperBackdrop:root.panelWallpaper;wallpaperPreview:root.wallpaperPreview;wallpaperScreen:root.screenGeometry;animated:root.animated;highlighted:clockMouse.containsMouse
       RowLayout{anchors.fill:parent;anchors.leftMargin:clock.expanded?colors.unit(11):4;anchors.rightMargin:clock.expanded?colors.unit(11):4;spacing:clock.expanded?colors.unit(8):2
         SystemGlyph{source:"network-wireless";ink:colors.fg;fallbackMask:true;Layout.preferredWidth:17;Layout.preferredHeight:17;visible:Plasmoid.configuration.statusNetwork!==false&&(!root.clockWide||clock.width>=colors.unit(215))&&bar.width>=colors.unit(850)&&clock.expanded&&clock.width>=colors.unit(145)&&clock.spareStatusRoom}
         SystemGlyph{source:root.ctl.muted?"audio-volume-muted":"audio-volume-medium";ink:colors.fg;fallbackMask:true;Layout.preferredWidth:17;Layout.preferredHeight:17;visible:Plasmoid.configuration.statusSound!==false&&(!root.clockWide||clock.width>=colors.unit(215))&&bar.width>=colors.unit(850)&&clock.expanded&&clock.width>=colors.unit(145)&&clock.spareStatusRoom}
         Text{id:clockWeather; font.family:colors.fontFamily;text:root.clockStatusText;color:colors.muted;font.pixelSize:colors.panelPx(11,clock.height,1,6);visible:!!text&&clock.expanded&&clock.width>=colors.unit(115)&&(root.clockHasBattery?clock.width>=clock.optionalReserve+clock.weatherReserve+clock.privacyReserve:(!root.clockWide||clock.width>=colors.unit(245)))}
         ClockBattery{id:clockBatteryBadge; batteryData:root.clockBatteryData;shown:root.clockHasBattery&&clock.width>=clockBatteryBadge.implicitWidth+colors.unit(38);showPercent:root.batteryPercentVisible;ink:colors.fg;typeface:colors.fontFamily;pixelSize:colors.panelPx(11,clock.height,1,6);description:root.clockBatteryTip;Layout.alignment:Qt.AlignVCenter}
         SystemGlyph{source:"audio-input-microphone";ink:colors.fg;Layout.preferredWidth:17;Layout.preferredHeight:17;visible:root.clockMicActive&&clock.width>=colors.unit(root.clockWide?240:185)+clock.batteryReserve}
         SystemGlyph{source:"camera-web";ink:colors.fg;Layout.preferredWidth:17;Layout.preferredHeight:17;visible:root.clockCamActive&&clock.width>=colors.unit((root.clockWide?240:185)+(root.clockMicActive?25:0))+clock.batteryReserve}
         ColumnLayout{spacing:0;Layout.fillWidth:true;Layout.minimumWidth:0
           Text{font.family:colors.fontFamily;text:(root.statusClock?root.clockTimeText:root.clockDateMode!=="off"?root.clockDateText:"")+(clock.inlineDate?" · "+root.clockDateText:"");color:colors.fg;font.pixelSize:colors.panelPx(15,clock.height,clock.showDate?2:1,4);font.bold:true;visible:!!text;Layout.fillWidth:true;Layout.minimumWidth:0;horizontalAlignment:Text.AlignHCenter;fontSizeMode:Text.HorizontalFit;minimumPixelSize:8}
           SystemGlyph{visible:!root.statusClock&&root.clockDateMode==="off";source:"view-calendar";ink:colors.fg;Layout.alignment:Qt.AlignHCenter;Layout.preferredWidth:17;Layout.preferredHeight:17}
           Text{font.family:colors.fontFamily;visible:clock.showDate;text:root.clockDateText;color:colors.muted;font.pixelSize:colors.panelPx(10,clock.height,2,4);Layout.fillWidth:true;Layout.minimumWidth:0;horizontalAlignment:Text.AlignHCenter;fontSizeMode:Text.HorizontalFit;minimumPixelSize:8}
         }
       }
       MouseArea{id:clockMouse;anchors.fill:parent;hoverEnabled:true;cursorShape:Qt.ArrowCursor;QQC2.ToolTip.visible:containsMouse&&!root.flyoutOpen;QQC2.ToolTip.delay:550;QQC2.ToolTip.text:i18n("Часы и календарь")+" · "+root.clockTimeText+" · "+root.clockFullDate+(root.calendarHasBattery?" · "+root.clockBatteryTip:"");onClicked:root.openClock()}
     }}
   Component{id:islandpill;Glass {
       id:dynamic;Component.onCompleted:root.startPillAnchor=dynamic;Component.onDestruction:if(root.startPillAnchor===dynamic)root.startPillAnchor=null;readonly property bool showTitle:!root.idlePillDot&&width>=colors.unit(84);readonly property bool showDetail:showTitle&&height>=colors.line(13)+colors.line(10)+4;Layout.preferredWidth:root.idlePillDot?44:(bar.width<colors.unit(850)?145:220);Layout.minimumWidth:root.idlePillDot?44:120;Layout.fillHeight:true;alphaGlass:root.alphaGlass;accent:root.accent;wallpaperTint:root.wallpaperColor;wallpaperBackdrop:root.panelWallpaper;wallpaperPreview:root.wallpaperPreview;wallpaperScreen:root.screenGeometry;animated:root.animated;highlighted:dynMouse.containsMouse||mediaPill.hovered
       RowLayout{visible:!root.mediaPillActive&&!shotPill.visible;anchors.fill:parent;anchors.leftMargin:dynamic.showTitle?colors.unit(10):4;anchors.rightMargin:root.meetingPillActive?colors.unit(36):(dynamic.showTitle?colors.unit(10):4);spacing:colors.unit(6)
         SystemGlyph{source:root.pillIcon;ink:colors.fg;useVector:!(root.notificationPillActive&&Plasmoid.configuration.notifyPillApp);fallbackColor:root.accent;visible:!root.idlePillDot;Layout.preferredWidth:22;Layout.preferredHeight:22}
         Item{visible:root.idlePillDot;Layout.fillWidth:true;Layout.fillHeight:true;Rectangle{anchors.centerIn:parent;width:9;height:9;radius:width/2;color:root.accent}}
         ColumnLayout{spacing:0;Layout.fillWidth:true;Layout.minimumWidth:0;visible:dynamic.showTitle
           AdaptiveText{font.family:colors.fontFamily;text:root.pillTitle;textFormat:Text.PlainText;color:colors.fg;font.pixelSize:colors.panelPx(13,dynamic.height,dynamic.showDetail?2:1,4);font.bold:true;elide:Text.ElideRight;Layout.fillWidth:true;Layout.minimumWidth:0}
           AdaptiveText{font.family:colors.fontFamily;text:root.pillDetail;textFormat:Text.PlainText;visible:dynamic.showDetail;color:colors.muted;font.pixelSize:colors.panelPx(10,dynamic.height,2,4);elide:Text.ElideRight;Layout.fillWidth:true;Layout.minimumWidth:0}
         }
       }
       MediaPill{
         id:mediaPill;anchors.fill:parent;z:2;visible:root.mediaPillActive
         media:root.media;fallbackArtist:i18n("Медиаплеер");sampledAt:root.mediaSampledAt;clockMs:root.now.getTime()
         progressEnabled:Plasmoid.configuration.mediaPillProgress;keysEnabled:Plasmoid.configuration.mediaPillKeys
         animated:root.animated&&!root.calmMotion;extrapolate:!root.powerSaving
         waveAvailable:root.waveEnabled&&root.waveAvailable&&!root.powerSaving;waveBands:root.waveBands
         accent:root.accent;interactionEnabled:!root.islandEditing
         onActionRequested:(action,player,owner)=>{if(root.mediaPillActive)root.mediaControl(action,0,player,owner,"")}
       }
       ScreenshotPill{
         id:shotPill;anchors.fill:parent;z:3;active:root.screenshotPillActive
         imageUrl:root.screenshotNotice?.url??"";title:root.screenshotNotice?.name??"";detail:i18n("Снимок готов · перетащить")
         animated:root.animated;calmMotion:root.calmMotion;motionScale:root.motionScale;textScale:colors.textScale
         interactionEnabled:!root.islandEditing;flyoutOpen:root.flyoutOpen;ink:colors.fg;muted:colors.muted;background:colors.surface;border:colors.border
         onAnnotateRequested:url=>root.openScreenshot(url)
       }
       DropArea{anchors.fill:parent;enabled:!shotPill.dragging;onDropped:function(drop){if(drop.hasUrls){root.addStash(drop.urls);drop.acceptProposedAction()}}}
       MouseArea{id:dynMouse;visible:!shotPill.visible;anchors.fill:parent;hoverEnabled:true;cursorShape:Qt.ArrowCursor;onWheel:function(e){if(root.ctl.volume===null||root.ctl.volume===undefined){e.accepted=false;return}const delta=e.angleDelta.y||e.angleDelta.x;if(delta!==0)root.perform("volume",Math.max(0,Math.min(100,root.ctl.volume+(delta>0?5:-5))))} QQC2.ToolTip.visible:containsMouse&&!root.flyoutOpen&&!mediaPill.showingKeys;QQC2.ToolTip.delay:550;QQC2.ToolTip.text:root.pillTitle+" · "+(root.mediaPillActive?mediaPill.fullDetail:root.pillDetail);onClicked:{if(root.notificationPillActive){root.clickNotification(root.notificationGeneration,dynMouse.Window.window);}else if(root.screenshotPillActive){root.openScreenshot(root.screenshotNotice.url)}else if(root.downloadActive){root.openPage(4);root.request("--downloads")}else if(root.updateActive){root.openPage(2);root.checkLocalUpdate()}else if((root.aiWaiting>0||root.aiCompletionActive)&&!root.remaining&&!root.focusRemaining&&!root.focusBreakRemaining&&!root.privacyActive&&!root.volumeActive&&!root.notificationPillActive&&!root.nextPillEvent)root.openPage(3);else root.openPage(1)}}
       QQC2.ToolButton {
         visible:root.meetingPillActive
         anchors.right:parent.right;anchors.rightMargin:3;anchors.verticalCenter:parent.verticalCenter
         width:colors.unit(31);height:Math.min(parent.height,colors.unit(32))
         icon.name:"camera-web";icon.color:colors.fg
         Accessible.name:i18n("Встреча")
         QQC2.ToolTip.visible:hovered;QQC2.ToolTip.text:i18n("Присоединиться к встрече")
         onClicked:root.joinMeeting(root.nextPillEvent?.link)
       }
     }}
   Component{id:islanddock;Glass {
       id:dock;Layout.preferredWidth:DockMetrics.preferredIsland(kdeTaskModel.count,Math.max(1,height),bar.width,root.dockTrashEnabled);Layout.minimumWidth:DockMetrics.minimumIsland(kdeTaskModel.count,Math.max(1,height),root.dockTrashEnabled);Layout.fillWidth:true;Layout.fillHeight:true;alphaGlass:root.alphaGlass;accent:root.accent;wallpaperTint:root.wallpaperColor;wallpaperBackdrop:root.panelWallpaper;wallpaperPreview:root.wallpaperPreview;wallpaperScreen:root.screenGeometry;animated:root.animated
       RowLayout {
         anchors.fill:parent;anchors.leftMargin:4;anchors.rightMargin:4;spacing:3
         IslandButton{id:horizontalStartButton;Component.onCompleted:root.startButtonAnchor=horizontalStartButton;Component.onDestruction:if(root.startButtonAnchor===horizontalStartButton)root.startButtonAnchor=null;iconSource:"start-here-kde";startStyle:root.startButtonStyle;startPicture:root.startButtonPicture;label:i18n("Приложения");accent:root.accent;animated:root.animated;hopMs:root.responsiveHopMs;selected:root.flyoutOpen&&root.page===0;onClicked:root.openPage(0);Layout.preferredWidth:38;Layout.fillHeight:true}
         Rectangle{visible:kdeTaskModel.count>0;Layout.preferredWidth:1;Layout.preferredHeight:23;color:"#41ffffff"}
         TaskDock{
           id:taskDock;visible:true;Layout.fillWidth:true;Layout.fillHeight:true;Layout.minimumWidth:0
           taskModel:kdeTaskModel;accent:root.accent;animated:root.animated;calmMotion:root.calmMotion;motionScale:root.motionScale;hopMs:root.responsiveHopMs;titleUnreadBadges:Plasmoid.configuration.dockTitleUnread;typeface:colors.fontFamily;fontScale:colors.textScale;maxPopupWidth:Math.max(180,root.popupScreenRect.width-16);panelLocation:Plasmoid.location;middleClickCloses:Plasmoid.configuration.dockMiddleClose;wheelCycles:Plasmoid.configuration.dockWheelCycle;groupClickCycles:Plasmoid.configuration.dockGroupCycle;wheelVolume:Plasmoid.configuration.dockWheelVolume;allowPinDrop:Plasmoid.immutability!==PlasmaCore.Types.SystemImmutable;onLauncherDropRequested:urls=>root.request("--app-pin-drop "+root.hex(JSON.stringify(urls)));onRevealAppRequested:id=>root.request("--app-reveal "+root.hex(id))
           onWindowMoveRequested:(uuid,pid,output)=>root.request("--window-move "+root.hex(uuid)+" "+pid+" "+root.hex(output))
           onLaunchersUpdated:function(urls){Plasmoid.configuration.pinList=Array.from(urls).map(String).join(";");root.pinFolders=root.cleanFolders(root.pinFolders);root.saveFolders()}
         }
         Loader{
           active:root.dockTrashEnabled;visible:active;Layout.preferredWidth:38;Layout.minimumWidth:38;Layout.fillHeight:true
           sourceComponent:TrashDock{optedIn:root.dockTrashEnabled;interactionEnabled:!root.islandEditing;accent:root.accent;panelLocation:Plasmoid.location}
         }
         IslandButton{iconSource:"configure";symbolic:true;label:i18n("Быстрые настройки");accent:root.accent;animated:root.animated;hopMs:root.responsiveHopMs;selected:root.flyoutOpen&&root.page===2;onClicked:root.openPage(2);Layout.preferredWidth:38;Layout.fillHeight:true}
       }
     }}
   Component{id:islanddisk;Glass{Layout.preferredWidth:root.panelMeterMode==="full"?84:60;Layout.fillHeight:true;alphaGlass:root.alphaGlass;accent:root.accent;wallpaperTint:root.wallpaperColor;wallpaperBackdrop:root.panelWallpaper;wallpaperPreview:root.wallpaperPreview;wallpaperScreen:root.screenGeometry;animated:root.animated
       RowLayout{visible:root.panelMeterMode==="full";anchors.fill:parent;anchors.leftMargin:10;anchors.rightMargin:10;spacing:5
         SystemGlyph{source:"drive-harddisk";ink:colors.fg;fallbackMask:true;Layout.preferredWidth:17;Layout.preferredHeight:17}
         AdaptiveText{Layout.minimumWidth:0;font.family:colors.fontFamily;text:root.ctl.disk_free_gib===null||root.ctl.disk_free_gib===undefined?"—":Math.round(root.ctl.disk_free_gib)+" "+i18n("ГБ");Layout.fillWidth:true;color:colors.fg;font.pixelSize:colors.px(11);font.bold:true;elide:Text.ElideRight}
       }
       Loader{active:root.panelMeterMode!=="full";visible:active;anchors.fill:parent;anchors.margins:2;sourceComponent:PanelMeter{form:root.panelMeterMode;label:i18n("Диск");percent:Meter.percent(root.ctl.disk);numberText:root.diskMeterText;ringText:Meter.bytes(root.ctl.disk_free_gib)===null?"—":Math.round(root.ctl.disk_free_gib)+"G";accent:root.accent}}
       MouseArea{anchors.fill:parent;hoverEnabled:true;cursorShape:Qt.ArrowCursor;QQC2.ToolTip.visible:root.panelMeterMode!=="full"&&containsMouse&&!root.flyoutOpen;QQC2.ToolTip.text:i18n("Диск: свободно %1, занято %2",root.diskMeterText,Meter.percentText(root.ctl.disk));onClicked:root.openPage(2)}
     }}
   Component{id:islandgpu;Glass{Layout.preferredWidth:root.panelMeterMode==="full"?(root.gpuMeterMode==="memory"?145:98):60;alphaGlass:root.alphaGlass;accent:root.accent;wallpaperTint:root.wallpaperColor;wallpaperBackdrop:root.panelWallpaper;wallpaperPreview:root.wallpaperPreview;wallpaperScreen:root.screenGeometry;animated:root.animated
       RowLayout{visible:root.panelMeterMode==="full";anchors.fill:parent;anchors.margins:9;spacing:5;SystemGlyph{source:"video-display";ink:colors.fg;Layout.preferredWidth:17;Layout.preferredHeight:17} AdaptiveText{Layout.minimumWidth:0;font.family:colors.fontFamily;Layout.fillWidth:true;elide:Text.ElideRight;text:root.gpuMeterNumber+(root.gpuMeterDetail?" · "+root.gpuMeterDetail:"");font.pixelSize:colors.px(11);color:colors.fg}}
       Loader{active:root.panelMeterMode!=="full";visible:active;anchors.fill:parent;anchors.margins:2;sourceComponent:PanelMeter{form:root.panelMeterMode;label:"GPU";percent:root.gpuMeter.value;numberText:root.gpuMeterNumber;ringAllowed:root.gpuMeterMode!=="temperature";accent:"#ffacbf"}}
       MouseArea{anchors.fill:parent;hoverEnabled:true;cursorShape:Qt.ArrowCursor;QQC2.ToolTip.visible:containsMouse&&!root.flyoutOpen;QQC2.ToolTip.delay:550;QQC2.ToolTip.text:root.gpuMeterTip;onClicked:root.openPage(2)}
   }}
   Component{id:islandnetwork;Glass{id:network;Layout.preferredWidth:networkRates.implicitWidth;Layout.fillHeight:true;alphaGlass:root.alphaGlass;accent:root.accent;wallpaperTint:root.wallpaperColor;wallpaperBackdrop:root.panelWallpaper;wallpaperPreview:root.wallpaperPreview;wallpaperScreen:root.screenGeometry;animated:root.animated
       NetworkRates{id:networkRates;anchors.fill:parent;glyphEnabled:root.panelMeterMode==="full";receive:root.speed(root.selectedNetworkStats.rx_bytes_sec);transmit:root.speed(root.selectedNetworkStats.tx_bytes_sec)}
       MouseArea{anchors.fill:parent;hoverEnabled:true;cursorShape:Qt.ArrowCursor;QQC2.ToolTip.visible:containsMouse&&!root.flyoutOpen;QQC2.ToolTip.delay:550;QQC2.ToolTip.text:i18n("Сеть")+" · "+networkRates.combinedText;onClicked:root.openPage(2)}
     }}
   Component{id:islandbattery;Glass{Layout.preferredWidth:root.batteryPercentVisible?100:44;alphaGlass:root.alphaGlass;accent:root.accent;wallpaperTint:root.wallpaperColor;wallpaperBackdrop:root.panelWallpaper;wallpaperPreview:root.wallpaperPreview;wallpaperScreen:root.screenGeometry;animated:root.animated;RowLayout{anchors.fill:parent;anchors.margins:9;spacing:5;Item{visible:!root.batteryPercentVisible;Layout.fillWidth:true} SystemGlyph{source:"battery";ink:colors.fg;Layout.preferredWidth:17;Layout.preferredHeight:17} AdaptiveText{visible:root.batteryPercentVisible;Layout.minimumWidth:0;font.family:colors.fontFamily;Layout.fillWidth:true;elide:Text.ElideRight;text:root.pct(root.stats.battery);font.pixelSize:colors.px(11);color:colors.fg} Item{visible:!root.batteryPercentVisible;Layout.fillWidth:true}} MouseArea{anchors.fill:parent;hoverEnabled:true;cursorShape:Qt.ArrowCursor;QQC2.ToolTip.visible:containsMouse&&!root.flyoutOpen;QQC2.ToolTip.delay:550;QQC2.ToolTip.text:i18n("Батарея");onClicked:root.openPage(2)}}}
   Component{id:islandwallpaper;Glass{Layout.preferredWidth:50;Layout.minimumWidth:44;alphaGlass:root.alphaGlass;accent:root.accent;wallpaperTint:root.wallpaperColor;wallpaperBackdrop:root.panelWallpaper;wallpaperPreview:root.wallpaperPreview;wallpaperScreen:root.screenGeometry;animated:root.animated;IslandButton{anchors.fill:parent;iconSource:"preferences-desktop-wallpaper";symbolic:true;label:i18n("Обои");accent:root.accent;animated:root.animated;onClicked:root.openWallpaperGallery()}}}
   Component{id:islandweather;Glass{Layout.preferredWidth:95;alphaGlass:root.alphaGlass;accent:root.accent;wallpaperTint:root.wallpaperColor;wallpaperBackdrop:root.panelWallpaper;wallpaperPreview:root.wallpaperPreview;wallpaperScreen:root.screenGeometry;animated:root.animated;RowLayout{anchors.fill:parent;anchors.margins:9;spacing:5;SystemGlyph{source:"weather-clear";ink:colors.fg;Layout.preferredWidth:17;Layout.preferredHeight:17} AdaptiveText{Layout.minimumWidth:0;font.family:colors.fontFamily;Layout.fillWidth:true;elide:Text.ElideRight;text:root.weather.available?WeatherData.degrees(root.weather.temperature,Plasmoid.configuration.weatherUnits,true):"—";font.pixelSize:colors.px(11);color:colors.fg}} MouseArea{anchors.fill:parent;hoverEnabled:true;cursorShape:Qt.ArrowCursor;QQC2.ToolTip.visible:containsMouse&&!root.flyoutOpen;QQC2.ToolTip.delay:550;QQC2.ToolTip.text:i18n("Погода");onClicked:root.openPage(1)}}}
   Component{id:islandgithub;Glass{Layout.preferredWidth:95;alphaGlass:root.alphaGlass;accent:root.accent;wallpaperTint:root.wallpaperColor;wallpaperBackdrop:root.panelWallpaper;wallpaperPreview:root.wallpaperPreview;wallpaperScreen:root.screenGeometry;animated:root.animated;RowLayout{anchors.fill:parent;anchors.margins:9;spacing:5;Kirigami.Icon{source:"vcs-normal";Layout.preferredWidth:17;Layout.preferredHeight:17} AdaptiveText{Layout.minimumWidth:0;font.family:colors.fontFamily;Layout.fillWidth:true;elide:Text.ElideRight;text:root.githubCalendar.available?String(root.githubCalendar.total):root.github.available?String(root.github.count??0):"—";font.pixelSize:colors.px(11);color:colors.fg}} MouseArea{anchors.fill:parent;hoverEnabled:true;cursorShape:Qt.ArrowCursor;QQC2.ToolTip.visible:containsMouse&&!root.flyoutOpen;QQC2.ToolTip.delay:550;QQC2.ToolTip.text:root.githubCalendar.available?i18n("GitHub · вклады: %1",root.githubCalendar.total):root.github.available?i18n("GitHub · %1 публичных событий",root.github.count??0):"GitHub";onClicked:root.openPage(1)}}}
   Component{id:islandscreentime;Glass{Layout.preferredWidth:110;alphaGlass:root.alphaGlass;accent:root.accent;wallpaperTint:root.wallpaperColor;wallpaperBackdrop:root.panelWallpaper;wallpaperPreview:root.wallpaperPreview;wallpaperScreen:root.screenGeometry;animated:root.animated;RowLayout{anchors.fill:parent;anchors.margins:9;spacing:5;SystemGlyph{source:"chronometer";ink:colors.fg;Layout.preferredWidth:17;Layout.preferredHeight:17} AdaptiveText{Layout.minimumWidth:0;font.family:colors.fontFamily;Layout.fillWidth:true;elide:Text.ElideRight;text:root.todayScreen.known?root.showTime(root.todayScreen.total):"—";font.pixelSize:colors.px(11);color:colors.fg}} MouseArea{anchors.fill:parent;hoverEnabled:true;cursorShape:Qt.ArrowCursor;QQC2.ToolTip.visible:containsMouse&&!root.flyoutOpen;QQC2.ToolTip.delay:550;QQC2.ToolTip.text:i18n("Экранное время");onClicked:root.openPage(1)}}}
   Component{id:islandbtbattery;Glass{Layout.preferredWidth:Math.max(44,root.btRingsVisible.length*(Math.min(colors.unit(27),Math.max(16,bar.height-10))+colors.unit(4))+12);alphaGlass:root.alphaGlass;accent:root.accent;wallpaperTint:root.wallpaperColor;wallpaperBackdrop:root.panelWallpaper;wallpaperPreview:root.wallpaperPreview;wallpaperScreen:root.screenGeometry;animated:root.animated
       BluetoothRings{anchors.fill:parent;anchors.margins:4;info:root.btInfo;preferences:Plasmoid.configuration.btRingSelection;accent:root.accent;ringSize:Math.min(colors.unit(27),Math.max(16,height-2));maxRings:Math.min(4,Math.max(0,Math.floor((width+gap)/(ringSize+gap))));onClicked:{root.devicesConfigOpen=true;root.openPage(2)}}
       SystemGlyph{anchors.centerIn:parent;visible:root.islandEditing&&root.btRingsVisible.length===0;source:"bluetooth";ink:colors.fg;width:18;height:18}
   }}
   Component{id:islanddiskio;Glass{Layout.preferredWidth:130;alphaGlass:root.alphaGlass;accent:root.accent;wallpaperTint:root.wallpaperColor;wallpaperBackdrop:root.panelWallpaper;wallpaperPreview:root.wallpaperPreview;wallpaperScreen:root.screenGeometry;animated:root.animated;RowLayout{anchors.fill:parent;anchors.margins:9;spacing:5;SystemGlyph{source:"drive-harddisk";ink:colors.fg;fallbackMask:true;Layout.preferredWidth:17;Layout.preferredHeight:17} AdaptiveText{Layout.minimumWidth:0;font.family:colors.fontFamily;Layout.fillWidth:true;elide:Text.ElideRight;text:"← "+root.speed(root.selectedDiskStats.read_bytes_sec)+"  → "+root.speed(root.selectedDiskStats.write_bytes_sec);font.pixelSize:colors.px(11);color:colors.fg}} MouseArea{anchors.fill:parent;hoverEnabled:true;cursorShape:Qt.ArrowCursor;QQC2.ToolTip.visible:containsMouse&&!root.flyoutOpen;QQC2.ToolTip.delay:550;QQC2.ToolTip.text:i18n("Диск")+" · ← "+root.speed(root.selectedDiskStats.read_bytes_sec)+" · → "+root.speed(root.selectedDiskStats.write_bytes_sec);onClicked:root.openPage(2)}}}
   ColumnLayout{
     id:verticalBar
     HoverHandler{id:verticalHover;onHoveredChanged:if(hovered)Qt.callLater(()=>bar.revealFrom(verticalBar,verticalHover.point.position))}
     visible:bar.vertical
     anchors.fill:parent;anchors.margins:3;spacing:root.groupedPlacement?0:5
     Repeater{
       id:vRepeater;onItemAdded:Qt.callLater(()=>{bar.collectGlass();bar.groupEpoch++});onItemRemoved:Qt.callLater(()=>{bar.collectGlass();bar.groupEpoch++});model:bar.vertical?(root.groupedPlacement?IslandGroups.model(root.islandGroups,bar.displayedVertical):bar.displayedVertical):[]
       delegate:Item{
         id:vCell;required property string modelData;readonly property Item glassItem:vWidget.item
         readonly property bool isSpacer:modelData.startsWith("@")
         Layout.fillWidth:true
         readonly property real groupDesired:modelData==="dock"?Math.min(Math.max(110+DockMetrics.trashReserve(root.dockTrashEnabled),bar.height*.60),Math.max(110+DockMetrics.trashReserve(root.dockTrashEnabled),76+DockMetrics.trashReserve(root.dockTrashEnabled)+kdeTaskModel.count*(DockMetrics.preferredCell(bar.width-6)+1))):modelData==="btbattery"?Math.max(42,root.btRingsVisible.length*(Math.min(colors.unit(27),Math.max(16,bar.width-12))+colors.unit(4))+8):modelData==="clock"&&root.clockHasBattery?Math.max(60,colors.unit(68)):42
         readonly property real groupMinimum:modelData==="dock"?110+DockMetrics.trashReserve(root.dockTrashEnabled):modelData==="clock"&&root.clockHasBattery?Math.max(50,colors.unit(55)):30
         readonly property real plannedHeight:root.groupedPlacement?((isSpacer?bar.verticalPlan.gaps[modelData]:bar.verticalPlan.widths[modelData])??0):groupDesired
         visible:!root.groupedPlacement||isSpacer||plannedHeight>0
         Layout.preferredHeight:plannedHeight
         Layout.minimumHeight:root.groupedPlacement?plannedHeight:groupMinimum
         Layout.maximumHeight:root.groupedPlacement?plannedHeight:Number.POSITIVE_INFINITY
         Layout.fillHeight:!root.groupedPlacement&&modelData==="dock"
         Loader{id:vWidget;width:vCell.width;height:vCell.height;active:!vCell.isSpacer;onItemChanged:Qt.callLater(bar.collectGlass);sourceComponent:vCell.isSpacer?null:vCell.modelData==="dock"?verticalDock:vCell.modelData==="btbattery"?verticalBtBattery:verticalIcon
           readonly property var wave:panelReveal.state(bar.mapFromItem(verticalBar,vCell.x,vCell.y).y,vCell.height)
           x:wave.perp;y:wave.along;opacity:wave.opacity;scale:wave.scale;transformOrigin:Item.Center
         }
         Rectangle{anchors.fill:parent;visible:root.islandEditing&&!vCell.isSpacer;radius:12;color:vDrag.pressed?"#55805cf6":"#22805cf6";border.width:1;border.color:root.accent}
         MouseArea{id:vDrag;anchors.fill:parent;enabled:root.islandEditing&&!vCell.isSpacer;visible:enabled;cursorShape:!enabled?Qt.ArrowCursor:pressed?Qt.ClosedHandCursor:Qt.OpenHandCursor
           onReleased:function(event){const pos=mapToItem(verticalBar,event.x,event.y);if(root.groupedPlacement){root.dropGroupedIsland(vCell.modelData,pos.y,bar.verticalGroupSizes,bar.verticalGroupExtent,5);return}let target=null,d=Infinity;for(let i=0;i<vRepeater.count;i++){const it=vRepeater.itemAt(i);if(!it)continue;const n=Math.abs(pos.y-(it.y+it.height/2));if(n<d){d=n;target=it}}if(target)root.moveIsland(vCell.modelData,target.modelData)}
         }
         Component{id:verticalBtBattery;Glass{shapeBaseRadius:12;alphaGlass:root.alphaGlass;accent:root.accent;wallpaperTint:root.wallpaperColor;wallpaperBackdrop:root.panelWallpaper;wallpaperPreview:root.wallpaperPreview;wallpaperScreen:root.screenGeometry;animated:root.animated
           BluetoothRings{anchors.fill:parent;anchors.margins:3;vertical:true;info:root.btInfo;preferences:Plasmoid.configuration.btRingSelection;accent:root.accent;ringSize:Math.min(colors.unit(27),Math.max(16,width-2));maxRings:Math.min(4,Math.max(0,Math.floor((height+gap)/(ringSize+gap))));onClicked:{root.devicesConfigOpen=true;root.openPage(2)}}
           SystemGlyph{anchors.centerIn:parent;visible:root.islandEditing&&root.btRingsVisible.length===0;source:"bluetooth";ink:colors.fg;width:18;height:18}
         }}
         Component{id:verticalIcon;Glass{id:verticalIconShell;Component.onCompleted:if(k==="pill")root.startPillAnchor=verticalIconShell;Component.onDestruction:if(root.startPillAnchor===verticalIconShell)root.startPillAnchor=null;shapeBaseRadius:12;alphaGlass:root.alphaGlass;accent:root.accent;wallpaperTint:root.wallpaperColor;wallpaperBackdrop:root.panelWallpaper;wallpaperPreview:root.wallpaperPreview;wallpaperScreen:root.screenGeometry;animated:root.animated
           readonly property string k:vCell.modelData
           readonly property string metric:k==="cpu"?root.pct(root.stats.cpu):k==="ram"?root.pct(root.stats.ram):k==="gpu"?root.gpuMeterNumber:k==="battery"?(root.batteryPercentVisible?Meter.percentText(root.stats.battery):""):k==="disk"?(Meter.bytes(root.ctl.disk_free_gib)===null?"—":Math.round(root.ctl.disk_free_gib)+"G"):k==="clock"?(root.statusClock?root.clockTimeText:root.clockDateMode!=="off"?root.clockDateText:""):k==="layout"?String(root.activeLayout?.short??"—").toUpperCase():k==="weather"&&root.weather.available?WeatherData.degrees(root.weather.temperature,Plasmoid.configuration.weatherUnits,true):""
           readonly property bool specialMeter:root.panelMeterMode!=="full"&&["cpu","ram","gpu","disk","network"].includes(k)
           Column{visible:!specialMeter&&!(k==="pill"&&(root.mediaPillActive||verticalShot.visible));anchors.centerIn:parent;spacing:0
             SystemGlyph{anchors.horizontalCenter:parent.horizontalCenter;width:18;height:18;visible:(k!=="clock"||!metric)&&!(k==="pill"&&root.idlePillDot);ink:colors.fg;useVector:!(k==="pill"&&root.notificationPillActive&&Plasmoid.configuration.notifyPillApp);fallbackMask:["disk","diskio","network"].includes(k);source:({ai:"applications-science",cpu:"cpu",ram:"media-memory",clock:"clock",pill:root.pillIcon,disk:"drive-harddisk",gpu:"video-display",battery:"battery",network:"network-wireless",weather:"weather-clear",wallpaper:"preferences-desktop-wallpaper",github:"vcs-normal",screentime:"chronometer",diskio:"drive-harddisk",desktops:"virtual-desktops",tray:"system-tray",showDesktop:"user-desktop",layout:"input-keyboard"})[k]||"configure"}
             Rectangle{anchors.horizontalCenter:parent.horizontalCenter;visible:k==="pill"&&root.idlePillDot;width:9;height:9;radius:width/2;color:root.accent}
             Text{font.family:colors.fontFamily;anchors.horizontalCenter:parent.horizontalCenter;width:Math.max(1,parent.parent.width-4);horizontalAlignment:Text.AlignHCenter;fontSizeMode:Text.HorizontalFit;minimumPixelSize:8;text:metric;color:colors.fg;font.pixelSize:colors.px(10);visible:!!text}
             ClockBattery{id:verticalBattery;anchors.horizontalCenter:parent.horizontalCenter;batteryData:root.clockBatteryData;shown:k==="clock"&&root.clockHasBattery&&verticalIconShell.height>=colors.unit(48)&&verticalIconShell.width>=verticalBattery.implicitWidth+4;showPercent:root.batteryPercentVisible;vertical:true;ink:colors.fg;typeface:colors.fontFamily;pixelSize:colors.px(9);description:root.clockBatteryTip}
           }
           Loader{active:specialMeter&&k!=="network";visible:active;anchors.fill:parent;anchors.margins:2;sourceComponent:PanelMeter{form:root.panelMeterMode;label:k.toUpperCase();percent:k==="cpu"?Meter.percent(root.stats.cpu):k==="ram"?Meter.percent(root.stats.ram):k==="gpu"?root.gpuMeter.value:Meter.percent(root.ctl.disk);numberText:metric;ringAllowed:k!=="gpu"||root.gpuMeterMode!=="temperature";accent:k==="gpu"?"#ffacbf":k==="ram"?"#75c4d2":root.accent}}
           Loader{active:specialMeter&&k==="network";visible:active;anchors.fill:parent;anchors.margins:2;sourceComponent:NetworkRates{glyphEnabled:false;receive:Meter.compactRate(root.selectedNetworkStats.rx_bytes_sec);transmit:Meter.compactRate(root.selectedNetworkStats.tx_bytes_sec)}}
           MediaPill{
             id:verticalMedia;anchors.fill:parent;visible:k==="pill"&&root.mediaPillActive
             media:root.media;fallbackArtist:i18n("Медиаплеер");sampledAt:root.mediaSampledAt;clockMs:root.now.getTime()
             progressEnabled:Plasmoid.configuration.mediaPillProgress;keysEnabled:false;animated:false;extrapolate:!root.powerSaving;accent:root.accent
           }
           ScreenshotPill{
             id:verticalShot;anchors.fill:parent;z:3;compact:true;active:k==="pill"&&root.screenshotPillActive
             imageUrl:root.screenshotNotice?.url??"";title:root.screenshotNotice?.name??"";detail:i18n("Снимок готов · перетащить")
             animated:root.animated;calmMotion:root.calmMotion;motionScale:root.motionScale;textScale:colors.textScale
             interactionEnabled:!root.islandEditing;flyoutOpen:root.flyoutOpen;ink:colors.fg;muted:colors.muted;background:colors.surface;border:colors.border
             onAnnotateRequested:url=>root.openScreenshot(url)
           }
           MouseArea{id:verticalIslandMouse;visible:!verticalShot.visible;anchors.fill:parent;hoverEnabled:true;cursorShape:Qt.ArrowCursor;QQC2.ToolTip.visible:containsMouse&&!root.flyoutOpen;QQC2.ToolTip.delay:550;QQC2.ToolTip.text:k==="gpu"?root.gpuMeterTip:k==="network"?i18n("Сеть")+" · ↓ "+root.speed(root.selectedNetworkStats.rx_bytes_sec)+" ↑ "+root.speed(root.selectedNetworkStats.tx_bytes_sec):k==="clock"?root.clockTimeText+" · "+root.clockFullDate+(root.calendarHasBattery?" · "+root.clockBatteryTip:""):k==="pill"?(root.pillTitle+" · "+(root.mediaPillActive?verticalMedia.fullDetail:root.pillDetail)):(root.islandCatalog.find(x=>x.key===k)?.label??k);onClicked:{if(k==="clock")root.openClock();else if(k==="showDesktop")root.perform("show-desktop");else if(k==="wallpaper")root.openWallpaperGallery();else if(k==="ai"||k==="github")root.openPage(3);else if(k==="pill"&&root.notificationPillActive)root.clickNotification(root.notificationGeneration,verticalIslandMouse.Window.window);else if(k==="clock"||k==="pill"||k==="weather"||k==="desktops"||k==="screentime")root.openPage(1);else{if(k==="tray")root.trayConfigOpen=true;if(k==="layout")root.extraConfigOpen=true;root.openPage(2)}}}
         }}
         Component{id:verticalDock;Glass{shapeBaseRadius:14;alphaGlass:root.alphaGlass;accent:root.accent;wallpaperTint:root.wallpaperColor;wallpaperBackdrop:root.panelWallpaper;wallpaperPreview:root.wallpaperPreview;wallpaperScreen:root.screenGeometry;animated:root.animated
           ColumnLayout{anchors.fill:parent;anchors.margins:2;spacing:3
             IslandButton{id:verticalStartButton;Component.onCompleted:root.startButtonAnchor=verticalStartButton;Component.onDestruction:if(root.startButtonAnchor===verticalStartButton)root.startButtonAnchor=null;Layout.fillWidth:true;Layout.preferredHeight:35;iconSource:"start-here-kde";startStyle:root.startButtonStyle;startPicture:root.startButtonPicture;label:i18n("Приложения");accent:root.accent;animated:root.animated&&!root.calmMotion;onClicked:root.openPage(0)}
             TaskDock{Layout.fillWidth:true;Layout.fillHeight:true;vertical:true;taskModel:kdeTaskModel;accent:root.accent;animated:root.animated;calmMotion:root.calmMotion;motionScale:root.motionScale;hopMs:root.responsiveHopMs;titleUnreadBadges:Plasmoid.configuration.dockTitleUnread;typeface:colors.fontFamily;fontScale:colors.textScale;maxPopupWidth:Math.max(180,root.popupScreenRect.width-16);panelLocation:Plasmoid.location;middleClickCloses:Plasmoid.configuration.dockMiddleClose;wheelCycles:Plasmoid.configuration.dockWheelCycle;groupClickCycles:Plasmoid.configuration.dockGroupCycle;wheelVolume:Plasmoid.configuration.dockWheelVolume;allowPinDrop:Plasmoid.immutability!==PlasmaCore.Types.SystemImmutable;onLauncherDropRequested:urls=>root.request("--app-pin-drop "+root.hex(JSON.stringify(urls)));onRevealAppRequested:id=>root.request("--app-reveal "+root.hex(id));onWindowMoveRequested:(uuid,pid,output)=>root.request("--window-move "+root.hex(uuid)+" "+pid+" "+root.hex(output));onLaunchersUpdated:urls=>{Plasmoid.configuration.pinList=Array.from(urls).map(String).join(";");root.pinFolders=root.cleanFolders(root.pinFolders);root.saveFolders()}}
             Loader{
               active:root.dockTrashEnabled;visible:active;Layout.preferredHeight:38;Layout.minimumHeight:38;Layout.fillWidth:true
               sourceComponent:TrashDock{optedIn:root.dockTrashEnabled;interactionEnabled:!root.islandEditing;accent:root.accent;panelLocation:Plasmoid.location}
             }
             IslandButton{Layout.fillWidth:true;Layout.preferredHeight:35;iconSource:"configure";symbolic:true;label:i18n("Быстрые настройки");accent:root.accent;onClicked:root.openPage(2)}
           }
         }}
       }
     }
     GlassButton{visible:root.islandEditing;Layout.fillWidth:true;text:"✓";Layout.preferredHeight:root.groupedPlacement?bar.verticalDoneHeight:implicitHeight;Layout.minimumHeight:root.groupedPlacement?bar.verticalDoneHeight:-1;Layout.maximumHeight:root.groupedPlacement?bar.verticalDoneHeight:Number.POSITIVE_INFINITY;Layout.topMargin:root.groupedPlacement?5:0;onClicked:root.islandEditing=false}
     Item{Layout.fillHeight:true;visible:!root.islandOrder.includes("dock")}
   }
   Component{id:islandlayout;Glass{Layout.preferredWidth:50;alphaGlass:root.alphaGlass;accent:root.accent;wallpaperTint:root.wallpaperColor;wallpaperBackdrop:root.panelWallpaper;wallpaperPreview:root.wallpaperPreview;wallpaperScreen:root.screenGeometry;animated:root.animated
      Text{font.family:colors.fontFamily;anchors.centerIn:parent;text:String(root.activeLayout?.short??"—").toUpperCase();color:colors.fg;font.bold:true;font.pixelSize:colors.px(12)}
      MouseArea{anchors.fill:parent;hoverEnabled:true;cursorShape:Qt.ArrowCursor;QQC2.ToolTip.visible:containsMouse&&!root.flyoutOpen;QQC2.ToolTip.delay:550;QQC2.ToolTip.text:root.activeLayout?.long??i18n("Раскладка");onClicked:{root.extraConfigOpen=true;root.openPage(2)} onWheel:function(e){const delta=e.angleDelta.y||e.angleDelta.x;if(delta)root.cycleLayout(delta>0?1:-1);else e.accepted=false}}
   }}
   Component{id:islandshowDesktop;Glass{Layout.preferredWidth:44;alphaGlass:root.alphaGlass;accent:root.accent;wallpaperTint:root.wallpaperColor;wallpaperBackdrop:root.panelWallpaper;wallpaperPreview:root.wallpaperPreview;wallpaperScreen:root.screenGeometry;animated:root.animated;IslandButton{anchors.fill:parent;iconSource:"user-desktop";label:i18n("Показать рабочий стол");accent:root.accent;animated:root.animated;onClicked:root.perform("show-desktop")}}}
   Component{id:islandtray;Glass{Layout.preferredWidth:trayView.implicitWidth+8;Layout.minimumWidth:trayView.minimumCompactWidth+8;alphaGlass:root.alphaGlass;accent:root.accent;wallpaperTint:root.wallpaperColor;wallpaperBackdrop:root.panelWallpaper;wallpaperPreview:root.wallpaperPreview;wallpaperScreen:root.screenGeometry;animated:root.animated;TrayPanel{id:trayView;anchors.fill:parent;anchors.margins:4;accent:root.accent;preferences:Plasmoid.configuration.trayPrefs;onPreferencesEdited:v=>Plasmoid.configuration.trayPrefs=v}}}
   Component{id:islanddesktops;Glass{Layout.preferredWidth:105;alphaGlass:root.alphaGlass;accent:root.accent;wallpaperTint:root.wallpaperColor;wallpaperBackdrop:root.panelWallpaper;wallpaperPreview:root.wallpaperPreview;wallpaperScreen:root.screenGeometry;animated:root.animated;DesktopPager{anchors.fill:parent;anchors.margins:4;accent:root.accent;compact:true}}}
 }
 PlasmaCore.Dialog {
   id:smoothPopup
   visible:root.popupVisible && !!root.panelAnchor
   visualParent:root.nativePopupAnchor
   location:Plasmoid.location
   type:PlasmaCore.Dialog.AppletPopup
   backgroundHints:PlasmaCore.Dialog.NoBackground
   hideOnWindowDeactivate:!root.aiPickerActive&&!root.startPicturePickerActive&&!root.catalogPickerActive
   onVisibleChanged:if(!visible&&root.flyoutOpen){root.popupVisible=false;root.flyoutOpen=false}
   mainItem: FocusScope {
   id:flyout
   enabled:root.flyoutOpen
   focus:true
   Keys.onEscapePressed:root.flyoutOpen=false
   readonly property int wantedWidth:root.page===5?700:root.page===0?root.startGeometry.width:root.page===1?465:root.page===2?420:500
   width:Math.max(1,Math.min(colors.unit(wantedWidth),root.popupScreenRect.width>16?root.popupScreenRect.width-16:colors.unit(wantedWidth)))
   height:Math.max(1,Math.min(root.popupScreenRect.height>16?root.popupScreenRect.height-16:colors.unit(520),colors.unit(root.page===5?650:root.page===1?650:root.page===0?root.startGeometry.height:520)))
   opacity:root.flyoutOpen?(!root.animated||root.popupVisualOpen?1:.90):0
   scale:root.animated?(root.flyoutOpen&&root.popupVisualOpen?1:.96):1
   transformOrigin:Plasmoid.location===PlasmaCore.Types.TopEdge?Item.Top:Plasmoid.location===PlasmaCore.Types.LeftEdge?Item.Left:Plasmoid.location===PlasmaCore.Types.RightEdge?Item.Right:Item.Bottom
   Behavior on opacity{enabled:root.animated&&root.flyoutOpen&&root.popupVisualOpen;NumberAnimation{duration:root.popupFadeMs;easing.type:Easing.OutCubic}}
   Behavior on scale{enabled:root.animated&&root.flyoutOpen&&root.popupVisualOpen;NumberAnimation{duration:root.popupOpenMs;easing.type:root.calmMotion?Easing.OutCubic:Easing.BezierSpline;easing.bezierCurve:Visual.springBezier(23/root.motionScale,.87,root.popupOpenMs)}}
   Layout.minimumWidth:Math.min(320,width);Layout.minimumHeight:Math.min(340,height);Layout.preferredWidth:width;Layout.preferredHeight:height
   QQC2.Dialog{
     id:folderDialog;property int pickedIndex:0;title:i18n("Папка закреплений");modal:true;standardButtons:QQC2.Dialog.Ok|QQC2.Dialog.Cancel;anchors.centerIn:parent
     ColumnLayout{
       GlassField{id:newFolder;Layout.fillWidth:true;placeholderText:i18n("Название папки")}
       SmoothComboBox{id:folderChoice;Layout.fillWidth:true;model:[i18n("Новая папка")].concat(root.pinFolders.map(f=>f.name));syncIndex:folderDialog.pickedIndex;onActivated:folderDialog.pickedIndex=currentIndex}
     }
     onOpened:{newFolder.text="";folderDialog.pickedIndex=0;folderChoice.queueSelectionSync()}
     onAccepted:{const name=folderChoice.currentIndex===0?newFolder.text:folderChoice.currentText;if(!root.addFolder(name,root.selectedFolderApp))root.message=i18n("Не удалось добавить папку")}
   }
   Connections{target:root;function onFolderEditorRequested(){folderDialog.open()}}
   QQC2.Dialog{
     id:clearRecentDialog;modal:true;title:i18n("Очистить недавние приложения Smooth?");standardButtons:QQC2.Dialog.Ok|QQC2.Dialog.Cancel;anchors.centerIn:parent
     // A changing translated header must not feed back into Fusion implicitWidth.
     contentWidth:Math.min(colors.unit(300),Math.max(1,flyout.width-48))
     Text{width:clearRecentDialog.contentWidth;text:i18n("Удалится только локальный список Smooth, не история KDE.");wrapMode:Text.WordWrap;color:colors.fg}
     onAccepted:root.clearStartRecents()
   }
   Glass{id:popupGlass;anchors.fill:parent;shapeBaseRadius:24;alphaGlass:Math.min(.95,root.alphaGlass+.12);accent:root.accent;wallpaperTint:root.wallpaperColor;wallpaperBackdrop:root.popupWallpaper;wallpaperPreview:root.wallpaperPreview;wallpaperScreen:root.screenGeometry;animated:root.animated}
   Loader{id:popupBlurLoader;asynchronous:true;active:root.glassMode==="live"&&!colors.contrast&&!root.powerSaving;source:"BlurBridge.qml";onLoaded:{item.blurAnchor=flyout;item.blurIslands=[popupGlass];item.shapeRevision=Qt.binding(()=>Plasmoid.configuration.glassCorners);item.blurEnabled=Qt.binding(()=>root.popupVisible&&root.flyoutOpen&&(!root.animated||root.popupVisualOpen))}}

   NotificationCurrentCard{
     id:notificationCorner;visible:root.notificationCardActive;z:20
     width:Math.max(1,Math.min(colors.unit(360),flyout.width-24))
     height:implicitHeight
     x:root.notificationPlacement.endsWith("left")?12:Math.max(0,flyout.width-width-12)
     y:root.notificationPlacement.startsWith("top")?12:Math.max(0,flyout.height-height-12)
     eventGeneration:root.notificationGeneration;applicationName:root.notificationApp;iconName:root.notificationIcon;count:root.notificationCount;canMute:root.notificationCanMute;critical:root.notificationCritical;canOpenNative:root.notificationCanOpenNative;onOpenNative:(g,w)=>root.clickNotification(g,w)
     onDismiss:g=>root.dismissNotification(g);onMute:g=>root.muteNotification(g)
     onOpenHistory:{root.openNotificationHistory();root.dismissNotification()}
   }

   ColumnLayout{
     anchors.fill:parent;anchors.margins:Math.min(colors.unit(20),Math.max(8,Math.floor(flyout.width*.045)));spacing:colors.unit(10)
     RowLayout{Layout.minimumWidth:0;
       Layout.fillWidth:true;visible:root.page!==0
       Text{font.family:colors.fontFamily;text:root.page===1?(root.clockCalendarOnly?i18n("Календарь"):root.idleGreeting):root.page===2?i18n("Быстрые настройки"):root.page===3?i18n("Лимиты ИИ"):root.page===5?i18n("Диспетчер задач"):i18n("Буфер");color:colors.fg;font.pixelSize:colors.px(22);font.bold:colors.headingBold;Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WrapAtWordBoundaryOrAnywhere}
       ColumnLayout{spacing:2;Layout.alignment:Qt.AlignRight|Qt.AlignVCenter
         Text{font.family:colors.fontFamily;text:root.clockTimeText;color:colors.muted;font.pixelSize:colors.px(15);Layout.alignment:Qt.AlignRight}
         ClockBattery{batteryData:root.clockBatteryData;shown:root.page===1&&root.calendarHasBattery;showPercent:root.batteryPercentVisible;ink:colors.fg;typeface:colors.fontFamily;pixelSize:colors.px(11);description:root.clockBatteryTip;Layout.alignment:Qt.AlignRight}
       }
     }
     GridLayout{Layout.minimumWidth:0;
       Layout.fillWidth:true;visible:root.page!==0&&!root.clockCalendarOnly;columns:flyout.width<colors.unit(490)?3:5;columnSpacing:5;rowSpacing:5
       Repeater{model:[i18n("Приложения"),i18n("Домой"),i18n("Система"),i18n("ИИ"),i18n("Буфер")];GlassButton{Layout.fillWidth:true;text:modelData;checkable:true;checked:root.page===index;onClicked:{root.clockCalendarOnly=false;root.page=index}}}
     }
     ActionButton{visible:root.clockCalendarOnly;Layout.fillWidth:true;text:i18n("Домой");onClicked:root.clockCalendarOnly=false}
     Text{Layout.minimumWidth:0;font.family:colors.fontFamily;visible:root.message.length>0;text:root.message;color:colors.fg;wrapMode:Text.WordWrap;Layout.fillWidth:true}
     StackLayout{
       id:pages;currentIndex:root.page;Layout.fillWidth:true;Layout.fillHeight:true;Layout.minimumWidth:0;Layout.minimumHeight:0
       // Page refresh is queued by root.schedulePageRefresh, never in the layout-change tick.
       ColumnLayout{
         GlassField{id:searchField;Layout.fillWidth:true;fullHint:i18n("Найти приложение или посчитать выражение…");shortHint:i18n("Поиск приложения…");text:root.query;onTextEdited:{root.clearNativeSearch();root.query=text} Keys.onDownPressed:event=>{if(root.nativeSearchScope){event.accepted=root.nativeStep(1)}else if(startResults.visible){startResults.step(1);event.accepted=true}};Keys.onUpPressed:event=>{if(root.nativeSearchScope){event.accepted=root.nativeStep(-1)}else if(startResults.visible){startResults.step(-1);event.accepted=true}};onAccepted:{if(root.nativeSearchScope){root.nativeActivate();return}if(root.webResult)root.openWeb();else if(!root.calcResult&&!root.dateResult&&!startResults.activateSelected())root.openWebSearch()}}
         Text{Layout.minimumWidth:0;wrapMode:Text.WrapAtWordBoundaryOrAnywhere;font.family:colors.fontFamily;visible:root.calcResult!==null||root.dateResult!==null;text:"= "+(root.dateResult??root.calcResult??"");color:root.accent;font.pixelSize:colors.px(23);Layout.fillWidth:true}
         GlassButton{visible:root.webResult!==null;Layout.fillWidth:true;text:root.webResult?.label??"";icon.name:"internet-web-browser";onClicked:root.openWeb()}
         GlassButton{visible:!!root.query.trim()&&root.webResult===null&&!!root.webSearchUrl(root.query);Layout.fillWidth:true;text:i18n("Поиск в интернете");icon.name:"internet-web-browser";onClicked:root.openWebSearch()}

         SmoothScrollView{
           id:startGrid;visible:!root.query.trim();Layout.fillWidth:true;Layout.fillHeight:true;Layout.minimumWidth:0;Layout.minimumHeight:0;clip:true;
           ColumnLayout{width:startGrid.usableWidth;spacing:9
             ColumnLayout{Layout.minimumWidth:0;Layout.fillWidth:true;spacing:4
                Text{visible:Plasmoid.configuration.startShowPinned;Layout.minimumWidth:0;Layout.fillWidth:true;wrapMode:Text.WordWrap;font.family:colors.fontFamily;text:i18n("Закреплённые");color:colors.muted;font.pixelSize:colors.px(12)}
                ActionFlow{ActionButton{text:i18n("Плитки");checkable:true;checked:!root.startListMode;onClicked:Plasmoid.configuration.appDisplayMode="tiles"} ActionButton{text:i18n("Список");checkable:true;checked:root.startListMode;onClicked:Plasmoid.configuration.appDisplayMode="list"} ActionButton{visible:Plasmoid.configuration.startShowPinned;text:"+ "+i18n("Папка");onClicked:root.editFolder("")} ActionButton{text:i18n("Настройки меню");checkable:true;checked:root.startMenuExpanded;onClicked:root.startMenuExpanded=!root.startMenuExpanded}}
             } 
             ColumnLayout{
               visible:root.startMenuExpanded;Layout.fillWidth:true;Layout.minimumWidth:0;spacing:4
               RowLayout{Layout.fillWidth:true;Layout.minimumWidth:0
                 Text{Layout.fillWidth:true;Layout.minimumWidth:0;text:i18n("Размер меню");color:colors.fg;wrapMode:Text.WordWrap}
                 SmoothComboBox{textRole:"label";valueRole:"key";model:[{label:i18n("Маленький"),key:"small"},{label:i18n("Обычный"),key:"normal"},{label:i18n("Большой"),key:"large"}];syncKey:StartMenu.size(Plasmoid.configuration.startSize);onActivated:Plasmoid.configuration.startSize=currentValue}
               }
               Text{Layout.fillWidth:true;Layout.minimumWidth:0;text:i18n("Кнопка Пуск");color:colors.fg;wrapMode:Text.WordWrap}
               RowLayout{Layout.minimumWidth:0;Layout.fillWidth:true;spacing:5
                 StartButtonArt{Layout.preferredWidth:25;Layout.preferredHeight:25;style:root.startButtonStyle;picture:root.startButtonPicture;accent:root.accent}
                 SmoothComboBox{id:startStyleCombo;Layout.minimumWidth:0;Layout.fillWidth:true;textRole:"label";valueRole:"key";model:[{label:i18n("Квадраты"),key:"squares"},{label:i18n("Знак Smooth"),key:"smooth"},{label:i18n("Свой рисунок"),key:"picture"}];syncKey:root.startButtonStyle;onActivated:{if(currentValue==="picture"){root.startPicturePickerActive=true;startPicturePicker.open();queueSelectionSync()}else Plasmoid.configuration.startButtonStyle=currentValue}}
               }
               ActionButton{Layout.fillWidth:true;visible:root.startButtonStyle==="picture";text:i18n("Выбрать другой рисунок");onClicked:{root.startPicturePickerActive=true;startPicturePicker.open()}}
               Text{Layout.fillWidth:true;Layout.minimumWidth:0;text:i18n("Место открытия Пуска");color:colors.fg;wrapMode:Text.WordWrap}
               SmoothComboBox{Layout.fillWidth:true;Layout.minimumWidth:0;textRole:"label";valueRole:"key";model:[{label:i18n("По центру панели"),key:"middle"},{label:i18n("У кнопки Пуск"),key:"button"},{label:i18n("У капсулы"),key:"pill"}];syncKey:StartMenu.placement(Plasmoid.configuration.startPlacement);onActivated:Plasmoid.configuration.startPlacement=currentValue}
               AdaptiveText{Layout.fillWidth:true;Layout.minimumWidth:0;text:i18n("При следующем открытии KDE разместит меню рядом с выбранным элементом панели.");color:colors.muted;wrapMode:Text.WordWrap}
               SmoothCheckBox{Layout.fillWidth:true;text:i18n("Показывать закреплённые");checked:Plasmoid.configuration.startShowPinned;onToggled:Plasmoid.configuration.startShowPinned=checked}
               SmoothCheckBox{Layout.fillWidth:true;text:i18n("Показывать все приложения");checked:Plasmoid.configuration.startShowAll;onToggled:Plasmoid.configuration.startShowAll=checked}
               SmoothCheckBox{Layout.fillWidth:true;text:i18n("Недавние приложения Smooth");checked:Plasmoid.configuration.startShowRecentApps;onToggled:Plasmoid.configuration.startShowRecentApps=checked}
               ActionButton{Layout.fillWidth:true;enabled:root.recentApps.length>0;text:i18n("Очистить недавние приложения");onClicked:clearRecentDialog.open()}
               SmoothCheckBox{Layout.fillWidth:true;text:i18n("Показывать недавние файлы KDE");checked:Plasmoid.configuration.startShowRecentFiles;onToggled:Plasmoid.configuration.startShowRecentFiles=checked}
               AdaptiveText{Layout.fillWidth:true;visible:Plasmoid.configuration.startShowRecentFiles;text:i18n("Используется история KDE; Smooth её не сохраняет.");color:colors.muted;wrapMode:Text.WordWrap}
               Text{Layout.fillWidth:true;text:i18n("Скрытые приложения");color:colors.fg;wrapMode:Text.WordWrap}
               AdaptiveText{Layout.fillWidth:true;visible:root.startHiddenIds.length===0;text:i18n("Нет скрытых приложений");color:colors.muted;wrapMode:Text.WordWrap}
               Repeater{model:root.startHiddenIds;RowLayout{required property string modelData;Layout.fillWidth:true;Layout.minimumWidth:0
                 AdaptiveText{Layout.fillWidth:true;Layout.minimumWidth:0;text:root.startAppName(modelData);textFormat:Text.PlainText;elide:Text.ElideRight;color:colors.fg}
                 ActionButton{text:i18n("Показать снова");onClicked:root.showStartApp(modelData)}
               }}
             }
             Flow{Layout.minimumWidth:0;visible:Plasmoid.configuration.startShowPinned&&root.pinFolders.length>0;Layout.fillWidth:true;spacing:4
               Repeater{model:root.pinFolders;AppTile{required property var modelData;app:({name:modelData.name,icon:"folder",steam:true});category:true;animated:root.animated;accent:root.accent;listMode:root.startListMode;listWidth:startGrid.usableWidth;onLaunch:root.expandedFolder=root.expandedFolder===modelData.name?"":modelData.name}}
             }
             RowLayout{Layout.minimumWidth:0;visible:Plasmoid.configuration.startShowPinned&&root.expandedFolder!=="";Layout.fillWidth:true
               Text{Layout.minimumWidth:0;wrapMode:Text.WrapAtWordBoundaryOrAnywhere;font.family:colors.fontFamily;text:root.expandedFolder;color:colors.fg;Layout.fillWidth:true;font.bold:true}
               GlassButton{text:i18n("Удалить папку");onClicked:root.removeFolder(root.expandedFolder)}
             }
             Flow{Layout.minimumWidth:0;visible:Plasmoid.configuration.startShowPinned&&root.expandedFolder!=="";Layout.fillWidth:true;spacing:4
               Repeater{model:root.folderItems(root.pinFolders.find(f=>f.name===root.expandedFolder));AppTile{required property var modelData;app:modelData;pinned:true;animated:root.animated;accent:root.accent;listMode:root.startListMode;listWidth:startGrid.usableWidth;onLaunch:root.request("--launch "+modelData.token);onPin:root.removeFromFolder(modelData.id);onFolder:root.editFolder(modelData.id)}}
             }
             StartPinnedPane{
               id:startPins;visible:Plasmoid.configuration.startShowPinned&&root.pinnedItems().length>0;Layout.fillWidth:true;apps:root.pinnedItems()
               pinUrls:String(Plasmoid.configuration.pinList).split(";").filter(Boolean);folders:root.pinFolders
               listMode:root.startListMode;animated:root.animated;accent:root.accent
               onLaunchRequested:token=>root.request("--launch "+token)
               onPinRequested:id=>root.togglePin(id)
               onFolderRequested:id=>root.editFolder(id)
               onRevealRequested:id=>root.request("--app-reveal "+root.hex(id))
               onManagerRequested:root.request("--app-manager")
               onOrderRequested:urls=>{Plasmoid.configuration.pinList=urls.join(";");kdeTaskModel.launcherList=urls}
               onFoldersRequested:(folders,name)=>{root.pinFolders=root.cleanFolders(folders);root.saveFolders();root.expandedFolder=name}
             }
             Text{font.family:colors.fontFamily;visible:root.recentItems().length>0;text:i18n("Недавние");color:colors.muted;font.pixelSize:colors.px(12)}
             Flow{Layout.minimumWidth:0;visible:root.recentItems().length>0;Layout.fillWidth:true;spacing:4
               Repeater{model:root.recentItems();AppTile{required property var modelData;app:modelData;pinned:root.pinned(modelData.id);animated:root.animated;accent:root.accent;listMode:root.startListMode;listWidth:startGrid.usableWidth;onLaunch:root.request("--launch "+modelData.token);onPin:root.togglePin(modelData.id);onFolder:root.editFolder(modelData.id)}}
             }
             Loader{
               id:recentFilesLoader
               Layout.fillWidth:true;Layout.minimumWidth:0
               active:Plasmoid.configuration.startShowRecentFiles&&root.flyoutOpen&&root.page===0&&!root.query.trim()
               visible:active&&status===Loader.Ready
               Component.onCompleted:setSource("NativeRecentFiles.qml",{isCurrent:()=>Plasmoid.configuration.startShowRecentFiles&&root.flyoutOpen&&root.page===0&&!root.query.trim()})
               onLoaded:item.opened.connect(()=>root.flyoutOpen=false)
             }
             AdaptiveText{Layout.fillWidth:true;visible:recentFilesLoader.active&&recentFilesLoader.status===Loader.Error;text:i18n("Модель недавних файлов KDE недоступна");color:colors.muted;wrapMode:Text.WordWrap}
             ActionFlow{visible:Plasmoid.configuration.startShowAll
               ActionButton{text:i18n("Категории");checkable:true;checked:!root.startAlphabet;onClicked:Plasmoid.configuration.startBrowseMode="categories"}
               ActionButton{text:i18n("А–Я / A–Z");checkable:true;checked:root.startAlphabet;onClicked:Plasmoid.configuration.startBrowseMode="alphabet"}
             }
             Loader{
               id:alphabetLoader;Layout.fillWidth:true;Layout.minimumWidth:0
               active:Plasmoid.configuration.startShowAll&&root.startAlphabet&&root.flyoutOpen&&root.page===0&&!root.query.trim()
               visible:active&&status===Loader.Ready
               source:"StartAlphabetPane.qml"
               onLoaded:{
                   item.apps=Qt.binding(()=>root.startInventory);item.hiddenIds=Qt.binding(()=>root.startHiddenIds)
                   item.listMode=Qt.binding(()=>root.startListMode);item.maxColumns=Qt.binding(()=>root.startGeometry.columns)
                   item.animated=Qt.binding(()=>root.animated);item.accent=Qt.binding(()=>root.accent);item.isPinned=id=>root.pinned(id)
                   item.launchRequested.connect(token=>root.request("--launch "+token));item.pinRequested.connect(id=>root.togglePin(id))
                   item.folderRequested.connect(id=>root.editFolder(id));item.revealRequested.connect(id=>root.request("--app-reveal "+root.hex(id)))
                   item.managerRequested.connect(()=>root.request("--app-manager"));item.hideRequested.connect(id=>root.hideStartApp(id))
               }
             }
             Loader{Layout.minimumWidth:0;
               id:nativeCategories;asynchronous:true;active:Plasmoid.configuration.startShowAll&&!root.startAlphabet;visible:active&&status===Loader.Ready&&!!item&&item.rootAvailable;Layout.fillWidth:true
               Component.onCompleted:setSource("NativeApplications.qml",{appletInterface:root})
               onLoaded:{
                   item.accent=Qt.binding(()=>root.accent)
                   item.animated=Qt.binding(()=>root.animated)
                   item.listMode=Qt.binding(()=>root.startListMode)
                   item.isPinned=id=>root.pinned(id)
                   item.hiddenIds=Qt.binding(()=>root.startHiddenIds);item.hideRequested.connect(id=>root.hideStartApp(id))
                   item.launched.connect(id=>{if(id)root.rememberLaunch(root.hex(id));root.flyoutOpen=false})
                   item.revealRequested.connect(id=>root.request("--app-reveal "+root.hex(id)))
                   item.managerRequested.connect(()=>root.request("--app-manager"))
                   item.pinRequested.connect(id=>root.togglePin(id))
                   item.folderRequested.connect(id=>root.editFolder(id))
               }
             }
             FallbackApplications{
                 visible:Plasmoid.configuration.startShowAll&&!root.startAlphabet&&(nativeCategories.status===Loader.Error||(!!nativeCategories.item&&!nativeCategories.item.rootAvailable));Layout.fillWidth:true;apps:root.startBrowseApps;accent:root.accent;animated:root.animated;listMode:root.startListMode;isPinned:id=>root.pinned(id)
                 onLaunchRequested:function(token){root.request("--launch "+token)}
                 onRevealRequested:id=>root.request("--app-reveal "+root.hex(id));onManagerRequested:root.request("--app-manager")
                 onPinRequested:function(id){root.togglePin(id)}
                 onFolderRequested:function(id){root.editFolder(id)}
                 onHideRequested:id=>root.hideStartApp(id)
             }
             Text{font.family:colors.fontFamily;visible:Plasmoid.configuration.startShowAll&&root.steamGames.length>0;text:i18n("Игры Steam");color:colors.muted;font.pixelSize:colors.px(12)}
             Flow{Layout.minimumWidth:0;visible:Plasmoid.configuration.startShowAll&&root.steamGames.length>0;Layout.fillWidth:true;spacing:4
               Repeater{model:root.steamGames;AppTile{required property var modelData;app:({name:modelData.name,icon:"steam",steam:true});animated:root.animated;accent:root.accent;listMode:root.startListMode;listWidth:startGrid.usableWidth;onLaunch:root.request("--steam-launch "+modelData.id)}}
             }
           }
         }
         ActionFlow{
           visible:!!root.query.trim()
           Layout.fillWidth:true
           ActionButton{text:i18n("Приложения");checkable:true;checked:root.nativeSearchScope==="";onClicked:root.clearNativeSearch()}
           ActionButton{text:i18n("Настройки");checkable:true;checked:root.nativeSearchScope==="settings";enabled:root.query.trim().length>=3;onClicked:root.chooseNativeSearch("settings")}
           ActionButton{text:i18n("Файлы");checkable:true;checked:root.nativeSearchScope==="files";enabled:root.query.trim().length>=3;onClicked:root.chooseNativeSearch("files")}
           ActionButton{text:i18n("Инструменты");checkable:true;checked:root.nativeSearchScope==="tools";onClicked:root.chooseNativeSearch("tools")}
         }
         Loader{
           id:nativeRunnerLoader
           Layout.fillWidth:true;Layout.fillHeight:true;Layout.minimumHeight:0
           active:false
           visible:active&&status===Loader.Ready
           onLoaded:{if(!item.isCurrent()){root.clearNativeSearch();return}item.accent=root.accent;item.launched.connect(()=>{root.clearNativeSearch();root.flyoutOpen=false});item.handoffRequested.connect(()=>root.handoffNativeSearch())}
         }
         ColumnLayout{
           visible:nativeRunnerLoader.active&&nativeRunnerLoader.status===Loader.Error
           Layout.fillWidth:true;Layout.fillHeight:true
           AdaptiveText{Layout.fillWidth:true;wrapMode:Text.WordWrap;text:i18n("Модуль поиска KDE недоступен");color:colors.muted}
           ActionButton{Layout.fillWidth:true;text:i18n("Открыть этот поиск в KRunner");onClicked:root.handoffNativeSearch()}
         }
         SystemSearchTools{
           id:systemSearchTools
           visible:root.nativeSearchScope==="tools"&&root.page===0&&root.flyoutOpen
           Layout.fillWidth:true;Layout.fillHeight:true;Layout.minimumHeight:0;query:root.nativeSearchTerm;accent:root.accent
           onLaunchRequested:action=>{if(["system","monitor","display","network","sound","bluetooth","nightlight","screenshot","color-picker"].includes(action))root.perform(action)}
         }
         AdaptiveText{visible:systemSearchTools.visible&&systemSearchTools.count===0;text:i18n("Нет подходящих системных инструментов");color:colors.muted;Layout.fillWidth:true;wrapMode:Text.WordWrap}
         ActionButton{visible:root.nativeSearchScope==="settings";Layout.fillWidth:true;text:i18n("Открыть системные настройки");onClicked:root.perform("system")}
         StartSearchResults{
           id:startResults;visible:!!root.query.trim()&&!root.nativeSearchScope;Layout.fillWidth:true;Layout.fillHeight:true
           apps:root.apps.concat(root.steamGames.map(g=>({id:g.id,name:g.name,icon:"steam",steam:true})))
           animated:root.animated;accent:root.accent;isPinned:id=>root.pinned(id)
           onLaunchRequested:app=>root.request(app.steam?"--steam-launch "+app.id:"--launch "+app.token)
           onPinRequested:id=>root.togglePin(id);onFolderRequested:id=>root.editFolder(id)
           onRevealRequested:id=>root.request("--app-reveal "+root.hex(id));onManagerRequested:root.request("--app-manager")
         }
         GlassButton{text:i18n("Поиск файлов, настроек и веб — KRunner");Layout.fillWidth:true;onClicked:root.perform("search")}
       }
       SmoothScrollView{
         id:homeScroll;clip:true;Layout.minimumWidth:0;Layout.minimumHeight:0
         ColumnLayout{
           width:homeScroll.usableWidth
           ColumnLayout{id:homeOnlyContent;visible:!root.clockCalendarOnly;Layout.fillWidth:true;Layout.minimumWidth:0
           Text{font.family:colors.fontFamily;text:root.now.toLocaleDateString(Qt.locale("ru_RU"),"dddd, d MMMM yyyy");color:colors.fg;font.pixelSize:colors.px(17);font.bold:true}
           WallpaperGalleryPane{id:wallpaperGallery;Layout.fillWidth:true;visible:root.wallpaperGalleryOpen;galleryOpen:root.wallpaperGalleryOpen&&root.flyoutOpen&&root.page===1;panelId:Plasmoid.containment?.id??-1;widgetId:Plasmoid.id;undoJson:Plasmoid.configuration.wallpaperUndo;onUndoEdited:v=>Plasmoid.configuration.wallpaperUndo=v;onOpeningAgain:{root.clockCalendarOnly=false;root.page=1;root.flyoutOpen=true;root.wallpaperGalleryOpen=true} onWallpaperChanged:if(root.sampleWallpaper)root.request("--wallpaper "+root.screen)}
           WeatherPane{Layout.fillWidth:true;info:root.weather;showUnavailable:root.islandOrder.includes("weather")}
           GitHubCalendarPane{Layout.fillWidth:true;calendar:root.githubCalendar;recentEvents:root.github;showUnavailable:root.islandOrder.includes("github");now:root.now}
           ScreenTimePane{Layout.fillWidth:true;tracking:root.screenTracking;records:root.screenTime;now:root.now}

           MediaHomePane{
             Layout.fillWidth:true;Layout.minimumWidth:0
             media:root.media;selected:root.mediaSelection;excluded:root.mediaExcludes;lyrics:root.lyricLines;elapsed:root.mediaElapsed;accent:root.accent
             onSelectionRequested:player=>root.selectMedia(player)
             onExclusionRequested:(player,exclude)=>root.excludeMedia(player,exclude)
             onControlRequested:(action,value,player,owner,track)=>root.mediaControl(action,value,player,owner,track)
             onLyricsRequested:root.openLyrics()
             onLyricsCleared:root.forgetCurrentLyrics()
           }
           ColumnLayout{Layout.fillWidth:true;Layout.minimumWidth:0;visible:root.media.available===true
             ActionFlow{
               ActionButton{text:i18n("Папка локальных LRC");onClicked:{root.catalogPickerActive=true;lyricCatalogPicker.open()}}
               ActionButton{text:i18n("Найти LRC");enabled:root.lyricCatalogDirectory.length>0&&root.lyricSongArgs().length>0;onClicked:root.discoverLyrics()}
               ActionButton{text:i18n("Отключить папку");visible:root.lyricCatalogDirectory.length>0;onClicked:{root.resetLyricCatalog();Plasmoid.configuration.lyricCatalogDirectory="";Plasmoid.configuration.lyricCatalogAuto=false}}
             }
             SmoothCheckBox{Layout.fillWidth:true;visible:root.lyricCatalogDirectory.length>0;text:i18n("Автопоиск локальных LRC");checked:Plasmoid.configuration.lyricCatalogAuto;onToggled:{Plasmoid.configuration.lyricCatalogAuto=checked;if(checked&&root.lyricLines.length===0)root.discoverLyrics();else root.resetLyricCatalog()}}
             GlassButton{Layout.fillWidth:true;enabled:root.lyricSearchUrl.length>0;text:i18n("Найти песню и текст в Spotify");onClicked:root.prepareLyricSearch()}
             ColumnLayout{Layout.minimumWidth:0;Layout.fillWidth:true;visible:root.lyricSearchTrack.length>0&&root.lyricSearchTrack===root.currentTrack
               Text{Layout.fillWidth:true;Layout.minimumWidth:0;font.family:colors.fontFamily;color:colors.muted;wrapMode:Text.WordWrap;text:i18n("Откроется Spotify. Передаются только название и исполнитель; текст зависит от доступности в сервисе.")}
               Text{Layout.fillWidth:true;Layout.minimumWidth:0;font.family:colors.fontFamily;color:colors.fg;wrapMode:Text.WrapAtWordBoundaryOrAnywhere;textFormat:Text.PlainText;text:root.media.title+" — "+root.media.artist}
               ActionFlow{ActionButton{text:i18n("Открыть Spotify");enabled:root.lyricSearchUrl.length>0;onClicked:root.confirmLyricSearch()}ActionButton{text:i18n("Отмена");onClicked:root.lyricSearchTrack=""}}
             }
             Repeater{model:root.lyricCatalogCandidates;delegate:GlassButton{required property var modelData;Layout.fillWidth:true;Layout.minimumWidth:0;text:modelData.label;onClicked:root.loadCatalogLyrics(modelData.id)}}
           }
           HomeValueRow{
             title:i18n("Таймер");value:root.countdown(root.remaining);valueColor:root.accent
             actions:[
                GlassSpin{id:minutes;from:1;to:720;value:25;width:Math.min(implicitWidth,parent.width);height:implicitHeight},
                ActionButton{text:i18n("Старт");onClicked:root.setTimer(minutes.value)},
                ActionButton{text:i18n("Сброс");onClicked:{Plasmoid.configuration.timerEnd="0";root.timerWasRunning=false}}
             ]
           }
           GridLayout{Layout.minimumWidth:0;Layout.fillWidth:true
             columns:width>=colors.unit(170)+timerGo.implicitWidth+columnSpacing?2:1
             GlassField{id:timerText;Layout.fillWidth:true;placeholderText:i18n("Таймер: 1ч 30м, 90 сек…");onAccepted:root.parseTimer(text)}
             GlassButton{id:timerGo;compactLabel:true;Layout.minimumWidth:Math.min(implicitWidth,parent.width);text:i18n("Старт");onClicked:root.parseTimer(timerText.text)}
           }
           ActionFlow{
             ActionButton{text:i18n("5 мин.");onClicked:root.setTimer(5)}
             ActionButton{text:i18n("15 мин.");onClicked:root.setTimer(15)}
             ActionButton{text:i18n("25 мин.");onClicked:root.setTimer(25)}
             ActionButton{text:i18n("60 мин.");onClicked:root.setTimer(60)}
             ActionButton{text:i18n("+5 мин.");onClicked:root.extendTimer()}
           }
           Loader{Layout.minimumWidth:0;
             Layout.fillWidth:true
             source:"FocusPane.qml"
             onLoaded:{item.now=Qt.binding(()=>root.now);item.accent=Qt.binding(()=>root.accent);item.focusEnd=Qt.binding(()=>root.focusEnd);item.changed.connect(end=>root.beginFocus(end))}
           }
           RowLayout{Layout.minimumWidth:0;Layout.fillWidth:true
             SmoothCheckBox{Layout.fillWidth:true;Layout.minimumWidth:0;text:i18n("Перерыв после фокуса");checked:Plasmoid.configuration.focusAutoBreak;onToggled:Plasmoid.configuration.focusAutoBreak=checked}
             GlassSpin{from:1;to:60;value:Plasmoid.configuration.focusBreakMinutes;enabled:Plasmoid.configuration.focusAutoBreak;onValueModified:Plasmoid.configuration.focusBreakMinutes=value}
           }
           SmoothCheckBox{Layout.fillWidth:true;text:i18n("Итог фокуса в уведомлении");checked:Plasmoid.configuration.focusSummary;onToggled:Plasmoid.configuration.focusSummary=checked}
           RowLayout{Layout.fillWidth:true;visible:root.focusBreakRemaining>0
             Text{Layout.fillWidth:true;text:i18n("Перерыв")+" · "+root.countdown(root.focusBreakRemaining);color:root.accent}
             GlassButton{compactLabel:true;Layout.minimumWidth:Math.min(implicitWidth,parent.width);text:i18n("Стоп");onClicked:Plasmoid.configuration.focusBreakEnd="0"}
           }
           Loader{Layout.minimumWidth:0;
             Layout.fillWidth:true
             source:"DesktopPager.qml"
             onLoaded:item.accent=Qt.binding(()=>root.accent)
           }
           HomeValueRow{
             title:i18n("Секундомер");value:root.countdown(Math.floor((root.stopwatchElapsed+(root.stopwatchStart?root.now.getTime()-root.stopwatchStart:0))/1000));valueColor:root.accent;valueSize:colors.px(20)
             actions:[
                ActionButton{text:root.stopwatchStart?i18n("Пауза"):i18n("Старт");onClicked:{if(root.stopwatchStart){root.stopwatchElapsed+=Date.now()-root.stopwatchStart;root.stopwatchStart=0}else root.stopwatchStart=Date.now()}},
                ActionButton{text:i18n("Сброс");onClicked:{root.stopwatchElapsed=0;root.stopwatchStart=0}}
             ]
           }
           ActionFlow{id:notificationHomeSection;Layout.minimumWidth:0;Layout.fillWidth:true
             ActionButton{text:root.notificationOpen?i18n("Скрыть уведомления"):i18n("Уведомления");onClicked:root.notificationOpen=!root.notificationOpen}
             ActionButton{text:i18n("Буфер");onClicked:root.openPage(4)}
          }
          NotificationCurrentCard{Layout.minimumWidth:0;Layout.fillWidth:true;visible:root.notificationOpen&&root.notificationEventActive&&!root.notificationCardActive;showOpen:false
            eventGeneration:root.notificationGeneration;applicationName:root.notificationApp;iconName:root.notificationIcon;count:root.notificationCount;canMute:root.notificationCanMute;critical:root.notificationCritical;canOpenNative:root.notificationCanOpenNative;onOpenNative:(g,w)=>root.clickNotification(g,w);onDismiss:g=>root.dismissNotification(g);onMute:g=>root.muteNotification(g)}
          Loader{Layout.minimumWidth:0;Layout.fillWidth:true;active:root.notificationOpen&&root.flyoutOpen&&root.page===1;source:"NotificationPane.qml";onLoaded:{item.codesEnabled=Qt.binding(()=>Plasmoid.configuration.notificationCodes);item.bannerEnabled=Qt.binding(()=>Plasmoid.configuration.notificationBannerEnabled);item.bannerRules=Qt.binding(()=>Plasmoid.configuration.notificationBannerRules);item.bannerRulesEdited.connect(v=>Plasmoid.configuration.notificationBannerRules=v);item.appRules=Qt.binding(()=>Plasmoid.configuration.notificationAppRules);item.quiet=Qt.binding(()=>Plasmoid.configuration.notificationCapsuleQuiet);item.rulesEdited.connect(v=>Plasmoid.configuration.notificationAppRules=v);item.quietEdited.connect(v=>Plasmoid.configuration.notificationCapsuleQuiet=v);item.nativeSettings.connect(()=>root.request("--quick-native notifications"));item.copied.connect(()=>root.message=i18n("Код скопирован"))}}
          Text{font.family:colors.fontFamily;text:i18n("Задачи");color:colors.fg;font.bold:true}
           RowLayout{Layout.minimumWidth:0;Layout.fillWidth:true;GlassField{id:todoField;Layout.fillWidth:true;placeholderText:i18n("Новая задача…");onAccepted:{root.addTodo(text);text=""}} GlassButton{text:"+";onClicked:{root.addTodo(todoField.text);todoField.text=""}}}
           Repeater{model:root.todos;RowLayout{Layout.minimumWidth:0;Layout.fillWidth:true
             SmoothCheckBox{checked:modelData.done;onToggled:{let a=root.todos.slice();a[index]=Object.assign({},modelData,{done:checked});root.todos=a;root.saveTodo()}}
             AdaptiveText{Layout.minimumWidth:0;font.family:colors.fontFamily;text:(modelData.day?modelData.day+" · ":"")+modelData.text;color:modelData.done?colors.subtle:colors.fg;font.strikeout:modelData.done;Layout.fillWidth:true;elide:Text.ElideRight}
             GlassButton{icon.name:"edit-delete";onClicked:{let a=root.todos.slice();a.splice(index,1);root.todos=a;root.saveTodo()}}
           }}
           }
           Text{visible:root.clockCalendarOnly;Layout.fillWidth:true;font.family:colors.fontFamily;text:root.clockFullDate;color:colors.fg;font.pixelSize:colors.px(17);font.bold:true;wrapMode:Text.WordWrap}
           Text{visible:!root.clockCalendarOnly;font.family:colors.fontFamily;text:i18n("Календарь");font.bold:true;color:colors.fg}
           GlassCalendar{id:calendarView;Layout.fillWidth:true;accent:root.accent;weekStart:root.calendarWeekStart
             Component.onCompleted:{if(root.primaryMode==="gregorian"){root.readCalendar(year,month);root.readAlt(year,month)}else root.readPrimary(selected,0)}
             onYearChanged:if(root.primaryMode==="gregorian"){root.readCalendar(year,month);root.readAlt(year,month)}
             onMonthChanged:if(root.primaryMode==="gregorian"){root.readCalendar(year,month);root.readAlt(year,month)}
             externalEvents:root.externalEvents
             altDays:root.altDays
             primaryGrid:root.primaryData
             usePrimary:root.primaryMode!=="gregorian"&&!!root.primaryData?.available
             onShiftPrimary:n=>root.readPrimary(root.localDate(root.primaryData.anchor),n)
             onSelectPrimary:d=>root.readPrimary(d,0)
           }
           Connections{target:root;function onCalendarFileChanged(){root.calendarRequest="";if(root.primaryMode!=="gregorian"&&root.primaryData?.available){const last=root.localDate(root.primaryData.days[41].date);last.setDate(last.getDate()+1);root.readCalendar(calendarView.year,calendarView.month,root.primaryData.days[0].date,Qt.formatDate(last,"yyyy-MM-dd"))}else root.readCalendar(calendarView.year,calendarView.month)} function onAltCalendarChanged(){root.readAlt(calendarView.year,calendarView.month)}}
           RowLayout{Layout.minimumWidth:0;Layout.fillWidth:true
             Text{Layout.minimumWidth:0;wrapMode:Text.WrapAtWordBoundaryOrAnywhere;font.family:colors.fontFamily;text:i18n("Основной календарь");color:colors.fg;Layout.fillWidth:true}
             SmoothComboBox{textRole:"label";valueRole:"key";model:[{label:i18n("Григорианский"),key:"gregorian"},{label:i18n("Персидский"),key:"persian"},{label:i18n("Исламский"),key:"islamic"},{label:i18n("Еврейский"),key:"hebrew"}];syncKey:root.primaryMode;onActivated:Plasmoid.configuration.primaryCalendar=currentValue}
           }
           RowLayout{Layout.minimumWidth:0;Layout.fillWidth:true
             Text{Layout.minimumWidth:0;wrapMode:Text.WrapAtWordBoundaryOrAnywhere;font.family:colors.fontFamily;text:i18n("Первый день недели");color:colors.fg;Layout.fillWidth:true}
             SmoothComboBox{textRole:"label";valueRole:"key";model:[{label:i18n("Автоматически"),key:"auto"},{label:CalendarWeek.dayLabel(1,Qt.locale(),Locale.LongFormat),key:"monday"},{label:CalendarWeek.dayLabel(6,Qt.locale(),Locale.LongFormat),key:"saturday"},{label:CalendarWeek.dayLabel(0,Qt.locale(),Locale.LongFormat),key:"sunday"}];syncKey:["auto","monday","saturday","sunday"].includes(root.calendarWeekMode)?root.calendarWeekMode:"monday";onActivated:Plasmoid.configuration.calendarWeekStart=currentValue}
           }
           Text{Layout.minimumWidth:0;font.family:colors.fontFamily;visible:root.primaryMode!=="gregorian"&&root.primaryData?.available===false;text:i18n("Основной календарь недоступен; показан григорианский");color:colors.muted;wrapMode:Text.WordWrap;Layout.fillWidth:true}
           RowLayout{Layout.minimumWidth:0;Layout.fillWidth:true
             Text{Layout.minimumWidth:0;wrapMode:Text.WrapAtWordBoundaryOrAnywhere;font.family:colors.fontFamily;text:i18n("Второй календарь");color:colors.fg;Layout.fillWidth:true}
             SmoothComboBox{
                textRole:"label";valueRole:"key";model:[{label:i18n("Нет"),key:"off"},{label:i18n("Персидский"),key:"persian"},{label:i18n("Исламский"),key:"islamic"},{label:i18n("Еврейский"),key:"hebrew"},{label:i18n("Китайский"),key:"chinese"},{label:i18n("Вьетнамский"),key:"vietnamese"},{label:i18n("Корейский"),key:"korean"}]
                syncKey:root.altCalendar;onActivated:Plasmoid.configuration.altCalendar=currentValue
             }
           }
           Text{font.family:colors.fontFamily;visible:root.altCalendar!=="off"&&!root.altAvailable;text:i18n("Второй календарь недоступен");color:colors.warningText}
           RowLayout{Layout.minimumWidth:0;Layout.fillWidth:true
             GlassButton{text:root.calendarFile?i18n("Сменить .ics"):i18n("Подключить .ics");onClicked:calendarPicker.open()}
             AdaptiveText{Layout.minimumWidth:0;font.family:colors.fontFamily;Layout.fillWidth:true;visible:!!root.calendarFile;text:root.calendarLoading?i18n("Читаю…"):root.calendarAvailable?i18n("Календарь подключён"):i18n("Не удалось прочитать");color:colors.muted;elide:Text.ElideRight}
             GlassButton{visible:!!root.calendarFile;text:i18n("Отключить");onClicked:Plasmoid.configuration.calendarFile=""}
           }
           CalendarSubscriptionPane{Layout.fillWidth:true;syncEnabled:root.subscriptionEnabled;busy:root.subscriptionBusy;checkedOnce:root.subscriptionCheckedOnce;status:root.subscriptionStatus
             onSyncToggled:enabled=>root.setSubscriptionEnabled(enabled)
             onRefreshRequested:root.refreshSubscriptionRange()
             onNativeCalendarRequested:root.perform("calendar")
           }
           RowLayout{Layout.fillWidth:true;Layout.minimumWidth:0
             Text{Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WordWrap;color:colors.fg;text:i18n("Напомнить за (мин.)")}
             GlassSpin{from:5;to:60;value:Plasmoid.configuration.calendarLeadMinutes;onValueModified:Plasmoid.configuration.calendarLeadMinutes=value}
           }
           SmoothCheckBox{Layout.fillWidth:true;Layout.minimumWidth:0;text:i18n("Напоминания из подключённых календарей");checked:Plasmoid.configuration.calendarExternalReminders;onToggled:Plasmoid.configuration.calendarExternalReminders=checked}
           Repeater{model:root.externalOn(calendarView.selected);RowLayout{Layout.minimumWidth:0;Layout.fillWidth:true
             Text{Layout.minimumWidth:0;font.family:colors.fontFamily;Layout.fillWidth:true;wrapMode:Text.WordWrap;textFormat:Text.PlainText;color:colors.muted;text:(modelData.all_day?i18n("Весь день"):String(modelData.start).slice(11,16))+" · "+modelData.title+(modelData.place?" · "+modelData.place:"")+(modelData.source?" · "+modelData.source:"")}
             GlassButton{compactLabel:true;Layout.minimumWidth:Math.min(implicitWidth,parent.width);visible:!!CalendarReminderLogic.meeting(modelData.link);text:i18n("Встреча");onClicked:root.joinMeeting(modelData.link)}
           }}

           GridLayout{Layout.minimumWidth:0;Layout.fillWidth:true
             columns:width>=colors.unit(170)+quickGo.implicitWidth+columnSpacing?2:1
             GlassField{id:quickField;Layout.fillWidth:true;placeholderText:i18n("Стоматолог завтра в 15:30");onTextEdited:{root.quickPreview=null;root.quickRequest=""} onAccepted:root.parseQuick(text,calendarView.selected)}
             GlassButton{id:quickGo;compactLabel:true;Layout.minimumWidth:Math.min(implicitWidth,parent.width);text:i18n("Разобрать");onClicked:root.parseQuick(quickField.text,calendarView.selected)}
           }
           RowLayout{Layout.minimumWidth:0;visible:root.quickPreview!==null;Layout.fillWidth:true
             Text{Layout.minimumWidth:0;font.family:colors.fontFamily;Layout.fillWidth:true;color:colors.fg;wrapMode:Text.WordWrap;text:root.quickPreview?root.quickPreview.day+" · "+(root.quickPreview.minutes===null?i18n("Задача"):""+Math.floor(root.quickPreview.minutes/60)+":"+("0"+root.quickPreview.minutes%60).slice(-2))+" · "+root.quickPreview.title:""}
             GlassButton{compactLabel:true;Layout.minimumWidth:Math.min(implicitWidth,parent.width);text:i18n("Добавить");onClicked:if(root.confirmQuick())quickField.text=""}
           }

           RowLayout{Layout.minimumWidth:0;Layout.fillWidth:true
              GlassField{id:eventTime;Layout.preferredWidth:76;placeholderText:"12:00"}
              GlassField{id:eventTitle;Layout.fillWidth:true;placeholderText:i18n("Событие…")}
              GlassButton{text:"+";onClicked:if(root.addEvent(calendarView.selected,eventTime.text,eventTitle.text))eventTitle.text=""}
           }
           Repeater{model:root.events.filter(x=>new Date(x.at).toDateString()===calendarView.selected.toDateString());RowLayout{Layout.minimumWidth:0;Layout.fillWidth:true
              AdaptiveText{Layout.minimumWidth:0;font.family:colors.fontFamily;text:Qt.formatTime(new Date(modelData.at),"HH:mm")+"  "+modelData.title;Layout.fillWidth:true;color:colors.fg;elide:Text.ElideRight}
              GlassButton{text:"×";onClicked:{let a=root.events.filter(x=>x.at!==modelData.at||x.title!==modelData.title);root.events=a;root.saveEvents()}}
           }}
           FileStashPane{visible:!root.clockCalendarOnly;Layout.fillWidth:true;urls:root.stash;onAddRequested:urls=>root.addStash(urls);onRemoveRequested:url=>{root.stash=root.stash.filter(x=>x!==url);Plasmoid.configuration.stash=JSON.stringify(root.stash)};onOpenRequested:url=>Qt.openUrlExternally(url);onAnnotateRequested:url=>{root.page=4;markupPane.select(url)}}
           ActionFlow{
             ActionButton{text:i18n("Календарь KDE");onClicked:root.perform("calendar")}
             ActionButton{visible:!root.clockCalendarOnly;text:i18n("Буфер обмена");onClicked:root.perform("clipboard")}
             ActionButton{visible:!root.clockCalendarOnly;text:i18n("Снимок");onClicked:root.perform("screenshot")}
           }
         }
       }
       SmoothScrollView{
         id:settingsScroll;clip:true;Layout.minimumWidth:0;Layout.minimumHeight:0
         ColumnLayout{
           width:settingsScroll.usableWidth;spacing:8
           SettingsNavigator{id:settingsNavigator;Layout.fillWidth:true;onNavigate:key=>root.navigateSettings(key);onResetConfirmed:group=>root.confirmSettingsReset(group)}
           AppearanceSettingsPane{id:appearanceSettings;Layout.fillWidth:true}
           GridLayout{id:settingsIslands;Layout.fillWidth:true;Layout.minimumWidth:0;columns:width<colors.unit(350)?2:3;columnSpacing:5;rowSpacing:5
             Text{Layout.minimumWidth:0;wrapMode:Text.WrapAtWordBoundaryOrAnywhere;font.family:colors.fontFamily;text:i18n("Островки панели");color:colors.fg;font.bold:true;Layout.fillWidth:true;Layout.columnSpan:parent.columns===2?2:1}
             GlassButton{Layout.fillWidth:true;text:root.islandConfigOpen?i18n("Свернуть"):i18n("Настроить");checkable:true;checked:root.islandConfigOpen;onClicked:root.islandConfigOpen=!root.islandConfigOpen}
             GlassButton{Layout.fillWidth:true;visible:root.islandConfigOpen;text:i18n("Сброс");onClicked:root.resetIslands()}
           }
           GridLayout{Layout.minimumWidth:0;visible:root.islandConfigOpen;columns:2;Layout.fillWidth:true;rowSpacing:3;columnSpacing:4
             Repeater{model:root.islandCatalog
               SmoothCheckBox{required property var modelData;text:modelData.label;checked:root.islandOrder.includes(modelData.key);enabled:modelData.key!=="dock";Layout.fillWidth:true;onToggled:root.setIsland(modelData.key,checked)}
             }
           }
           IslandGroupsPane{visible:root.islandConfigOpen;Layout.fillWidth:true;grouped:root.groupedPlacement;vertical:Plasmoid.formFactor===PlasmaCore.Types.Vertical;order:root.islandOrder;catalog:root.islandCatalog;groups:root.islandGroups
             onModeChangedByUser:enabled=>Plasmoid.configuration.islandGroupMode=enabled
             onGroupChangedByUser:(key,zone)=>root.setIslandGroup(key,zone)
             onPresetRequested:mode=>root.applyIslandPreset(mode)
           }
           GlassButton{visible:root.islandConfigOpen;Layout.fillWidth:true;text:i18n("Переставить островки мышью");onClicked:{root.islandEditing=true;root.flyoutOpen=false}}
           RowLayout{id:settingsAnimation;Layout.minimumWidth:0;visible:root.islandConfigOpen;Layout.fillWidth:true
             Text{Layout.minimumWidth:0;wrapMode:Text.WrapAtWordBoundaryOrAnywhere;font.family:colors.fontFamily;text:i18n("Скорость анимаций");color:colors.fg;Layout.fillWidth:true}
             SmoothComboBox{model:[i18n("Медленно"),i18n("Обычно"),i18n("Быстро")];syncIndex:Math.max(0,["slow","normal","fast"].indexOf(Plasmoid.configuration.animationSpeed));onActivated:Plasmoid.configuration.animationSpeed=["slow","normal","fast"][currentIndex]}
           }
           SmoothCheckBox{visible:root.islandConfigOpen;text:i18n("Спокойные анимации без прыжков");checked:root.calmMotion;onToggled:Plasmoid.configuration.calmMotion=checked}
           SmoothCheckBox{visible:root.islandConfigOpen;text:i18n("Цвет стекла по обоям");checked:root.wallpaperTintEnabled;onToggled:Plasmoid.configuration.wallpaperTint=checked}
           RowLayout{Layout.minimumWidth:0;visible:root.islandConfigOpen;Layout.fillWidth:true
             Text{Layout.minimumWidth:0;wrapMode:Text.WrapAtWordBoundaryOrAnywhere;font.family:colors.fontFamily;text:i18n("Стекло");color:colors.fg;Layout.fillWidth:true}
             SmoothComboBox{model:[i18n("Живое размытие"),i18n("Обои"),i18n("Сплошное")];syncIndex:Math.max(0,["live","wallpaper","solid"].indexOf(Plasmoid.configuration.glassMode));onActivated:Plasmoid.configuration.glassMode=["live","wallpaper","solid"][currentIndex]}
           }
           Text{Layout.minimumWidth:0;visible:root.islandConfigOpen&&root.glassMode==="live";text:root.panelBlurActive?i18n("KWin: запрос живого размытия активен"):i18n("Живое размытие недоступно; используется локальный фон");color:colors.muted;wrapMode:Text.WordWrap;Layout.fillWidth:true}
           SmoothCheckBox{id:settingsShortcuts;visible:root.islandConfigOpen;text:i18n("Дополнительные горячие клавиши Smooth (только свободные)");checked:root.hotkeysEnabled;onToggled:Plasmoid.configuration.originalHotkeys=checked}
           Text{Layout.minimumWidth:0;visible:root.islandConfigOpen&&root.hotkeysEnabled;text:i18n("Горячие клавиши: %1 активны, %2 недоступны",root.hotkeyRegistered.length,root.hotkeyUnavailable.length);color:colors.muted;wrapMode:Text.WordWrap;Layout.fillWidth:true}
           SmoothCheckBox{visible:root.islandConfigOpen;text:i18n("Шрифт Inter (только Smooth)");checked:Plasmoid.configuration.macTypography;onToggled:{Plasmoid.configuration.smoothTypeface="";Plasmoid.configuration.macTypography=checked}}
           SmoothCheckBox{visible:root.islandConfigOpen;text:i18n("Окна только с этого монитора");checked:Plasmoid.configuration.tasksForScreen;onToggled:Plasmoid.configuration.tasksForScreen=checked}
           SmoothCheckBox{visible:root.islandConfigOpen;text:i18n("Контрастное оформление");checked:Plasmoid.configuration.highContrast;onToggled:Plasmoid.configuration.highContrast=checked}
           SmoothCheckBox{visible:root.islandConfigOpen;text:i18n("Учитывать режим энергосбережения");checked:Plasmoid.configuration.respectPowerSaver;onToggled:Plasmoid.configuration.respectPowerSaver=checked}
           ClockAppearancePane{id:settingsClock
             Layout.fillWidth:true;Layout.minimumWidth:0
             clockFormat:root.clockMode;seconds:Plasmoid.configuration.clockSeconds;dateFormat:root.clockDateMode
             dateBelow:Plasmoid.configuration.clockDateBelow;standaloneCalendar:Plasmoid.configuration.clockCalendarStandalone
             idleFormat:root.idleMode;customWords:Plasmoid.configuration.idlePillWords
             onClockFormatChangedByUser:v=>Plasmoid.configuration.clockDisplayMode=v
             onSecondsChangedByUser:v=>Plasmoid.configuration.clockSeconds=v
             onDateFormatChangedByUser:v=>Plasmoid.configuration.clockDateMode=v
             onDateBelowChangedByUser:v=>Plasmoid.configuration.clockDateBelow=v
             onStandaloneChangedByUser:v=>Plasmoid.configuration.clockCalendarStandalone=v
             onIdleFormatChangedByUser:v=>Plasmoid.configuration.idlePillMode=v
             onWordsChangedByUser:v=>Plasmoid.configuration.idlePillWords=ClockPill.words(v)
           }
           StatusAppearancePane{id:settingsStatus;Layout.fillWidth:true;Layout.minimumWidth:0;meterMode:root.panelMeterMode;gpuMode:root.gpuMeterMode;gpuDevice:root.gpuMeterDevice;gpuDevices:root.gpuMeterChoices();batteryMode:root.statusBatteryMode
             flags:({statusClock:root.statusClock,statusWeather:Plasmoid.configuration.statusWeather!==false,statusNetwork:Plasmoid.configuration.statusNetwork!==false,statusSound:Plasmoid.configuration.statusSound!==false,statusBattery:Plasmoid.configuration.statusBattery!==false,statusBatteryWithWeather:Plasmoid.configuration.statusBatteryWithWeather===true,statusMicrophone:Plasmoid.configuration.statusMicrophone===true,statusCamera:Plasmoid.configuration.statusCamera===true})
             onMeterChangedByUser:v=>Plasmoid.configuration.panelMeterMode=Meter.mode(v)
             onGpuChangedByUser:v=>Plasmoid.configuration.gpuMeterMode=Meter.gpuMode(v)
             onGpuDeviceChangedByUser:v=>{if(root.gpuMeterChoices().some(g=>g.key===v))Plasmoid.configuration.gpuMeterDevice=v}
             onBatteryChangedByUser:v=>Plasmoid.configuration.statusBatteryPercent=Meter.batteryMode(v)
             onFlagChangedByUser:(k,v)=>{if(Object.prototype.hasOwnProperty.call(flags,k))Plasmoid.configuration[k]=v}
           }
           PanelSettingsPane{id:settingsPanel;Layout.fillWidth:true;visible:root.islandConfigOpen;catalog:root.islandCatalog;currentPanelId:Plasmoid.containment?.id??-1;currentWidgetId:Plasmoid.id;onCurrentHideModeConfirmed:mode=>root.nativePanelHideMode=mode}
           SmoothCheckBox{visible:root.islandConfigOpen;text:i18n("Волна появления островков");checked:Plasmoid.configuration.panelRevealWave;onToggled:Plasmoid.configuration.panelRevealWave=checked}
           SmoothCheckBox{visible:root.islandConfigOpen&&Plasmoid.configuration.panelRevealWave;text:i18n("Волна при входе указателя (если KDE не сообщает о появлении)");checked:Plasmoid.configuration.panelRevealHoverFallback;onToggled:Plasmoid.configuration.panelRevealHoverFallback=checked}
           SmoothCheckBox{visible:root.islandConfigOpen&&Plasmoid.configuration.panelRevealWave;text:i18n("Лёгкая обратная волна в режиме автоскрытия");checked:Plasmoid.configuration.panelRevealDepartureHint;onToggled:Plasmoid.configuration.panelRevealDepartureHint=checked}
           Text{visible:root.islandConfigOpen&&Plasmoid.configuration.panelRevealDepartureHint;Layout.fillWidth:true;Layout.minimumWidth:0;font.family:colors.fontFamily;color:colors.muted;wrapMode:Text.WordWrap;text:i18n("Локальная подсказка при уходе указателя. Само скрытие и его время определяет KDE.")}
           SmoothCheckBox{id:settingsDock;visible:root.islandConfigOpen;text:i18n("Корзина в панели приложений");checked:root.dockTrashEnabled;onToggled:Plasmoid.configuration.dockTrashEnabled=checked}
           SmoothCheckBox{visible:root.islandConfigOpen;text:i18n("Средняя кнопка закрывает окно");checked:Plasmoid.configuration.dockMiddleClose;onToggled:Plasmoid.configuration.dockMiddleClose=checked}
           RowLayout{visible:root.islandConfigOpen;Layout.fillWidth:true;Layout.minimumWidth:0
             Text{Layout.fillWidth:true;Layout.minimumWidth:0;font.family:colors.fontFamily;color:colors.fg;wrapMode:Text.WordWrap;text:i18n("Колесо над пустой частью панели")}
             SmoothComboBox{id:barWheelChoice;Layout.maximumWidth:Math.max(100,parent.width*.6);textRole:"label";valueRole:"key";model:[{label:i18n("Выключено"),key:"none"},{label:i18n("Громкость"),key:"volume"},{label:i18n("Рабочие столы"),key:"desktops"}];syncKey:root.barWheelMode
               onActivated:index=>{const key=["none","volume","desktops"][index];if(typeof key==="string"&&valueAt(index)===key)Plasmoid.configuration.barWheelMode=BarWheel.mode(key);queueSelectionSync()}}

           }
           Text{visible:root.islandConfigOpen&&root.barWheelMode!=="none";Layout.fillWidth:true;Layout.minimumWidth:0;font.family:colors.fontFamily;color:colors.muted;wrapMode:Text.WordWrap;text:i18n("Только промежутки между островками. Колесо над значками, открытыми панелями и ползунками работает как раньше.")}
           SmoothCheckBox{id:settingsDesktop;visible:root.islandConfigOpen;text:i18n("Колесо переключает рабочие столы");checked:Plasmoid.configuration.desktopWheelSwitch;onToggled:Plasmoid.configuration.desktopWheelSwitch=checked}
           SmoothCheckBox{visible:root.islandConfigOpen;text:i18n("Клик текущего рабочего стола открывает обзор");checked:Plasmoid.configuration.desktopClickOverview;onToggled:Plasmoid.configuration.desktopClickOverview=checked}
           SmoothCheckBox{visible:root.islandConfigOpen;text:i18n("Отдельная иконка для каждого окна");checked:Plasmoid.configuration.dockSeparateWindows;onToggled:Plasmoid.configuration.dockSeparateWindows=checked}
           SmoothCheckBox{visible:root.islandConfigOpen;text:i18n("Колесо меняет громкость приложения");checked:Plasmoid.configuration.dockWheelVolume;onToggled:Plasmoid.configuration.dockWheelVolume=checked}
           SmoothCheckBox{visible:root.islandConfigOpen;text:i18n("Колесо переключает окна группы");enabled:!Plasmoid.configuration.dockWheelVolume;checked:Plasmoid.configuration.dockWheelCycle;onToggled:Plasmoid.configuration.dockWheelCycle=checked}
           SmoothCheckBox{visible:root.islandConfigOpen;text:i18n("Счётчики сообщений по заголовкам приложений");checked:Plasmoid.configuration.dockTitleUnread;onToggled:Plasmoid.configuration.dockTitleUnread=checked}
           Text{Layout.minimumWidth:0;font.family:colors.fontFamily;visible:root.islandConfigOpen&&Plasmoid.configuration.dockTitleUnread;Layout.fillWidth:true;wrapMode:Text.WordWrap;color:colors.muted;text:i18n("Локальные счётчики Telegram, Discord и WhatsApp; штатные счётчики KDE имеют приоритет.")}
           SmoothCheckBox{visible:root.islandConfigOpen;text:i18n("Клик переключает окна группы");checked:Plasmoid.configuration.dockGroupCycle;onToggled:Plasmoid.configuration.dockGroupCycle=checked}

           RowLayout{id:settingsQuick;Layout.minimumWidth:0;Layout.fillWidth:true
             Text{Layout.minimumWidth:0;wrapMode:Text.WrapAtWordBoundaryOrAnywhere;font.family:colors.fontFamily;text:i18n("Быстрые переключатели");color:colors.fg;font.bold:true;Layout.fillWidth:true}
             GlassButton{text:root.mainTileConfigOpen?i18n("Свернуть"):i18n("Настроить");checkable:true;checked:root.mainTileConfigOpen;onClicked:root.mainTileConfigOpen=!root.mainTileConfigOpen}
           }
           ColumnLayout{Layout.minimumWidth:0;visible:root.mainTileConfigOpen;Layout.fillWidth:true
             Repeater{model:root.mainTileOrder;RowLayout{Layout.minimumWidth:0;required property string modelData;required property int index;Layout.fillWidth:true
               Text{Layout.minimumWidth:0;wrapMode:Text.WrapAtWordBoundaryOrAnywhere;font.family:colors.fontFamily;text:root.mainTileCatalog.find(x=>x.key===modelData)?.label??modelData;color:colors.fg;Layout.fillWidth:true}
               GlassButton{text:"↑";enabled:index>0;onClicked:root.mainTileMove(modelData,-1)}
               GlassButton{text:"↓";enabled:index<root.mainTileOrder.length-1;onClicked:root.mainTileMove(modelData,1)}
               GlassButton{text:"×";onClicked:root.mainTileToggle(modelData,false)}
             }}
             ActionFlow{Repeater{model:root.mainTileCatalog.filter(x=>!root.mainTileOrder.includes(x.key));ActionButton{text:"+ "+modelData.label;onClicked:root.mainTileToggle(modelData.key,true)}}}
             GlassButton{text:i18n("Сброс");Layout.fillWidth:true;onClicked:root.proposeSettingsReset("quick")}
           }
           GridLayout{Layout.minimumWidth:0;Layout.fillWidth:true;columns:width<colors.unit(350)?1:2;columnSpacing:8;rowSpacing:7;Repeater{model:root.mainTileOrder;Loader{Layout.minimumWidth:0;required property string modelData;Layout.fillWidth:true;sourceComponent:({wifi:quickwifi,bluetooth:quickbluetooth,audio:quickaudio,power:quickpower,quiet:quickquiet,focus:quickfocus,theme:quicktheme,screenshot:quickscreenshot,project:quickproject})[modelData];Layout.preferredHeight:item?item.implicitHeight:0}}}
           Component{id:quickwifi;QuickTile{Layout.fillWidth:true;label:"Wi-Fi";detail:root.ctl.wifi===null?"—":root.ctl.wifi?i18n("Включено"):i18n("Выключено");iconSource:"network-wireless";accent:root.accent;active:root.ctl.wifi===true;toggleEnabled:root.ctl.wifi!==null;onClicked:root.perform(root.ctl.wifi?"wifi-off":"wifi-on");onDetails:root.openConnectivity("wifi")}}
           Component{id:quickbluetooth;QuickTile{Layout.fillWidth:true;label:"Bluetooth";detail:root.ctl.bluetooth===null?"—":root.ctl.bluetooth?i18n("Включено"):i18n("Выключено");iconSource:root.ctl.bluetooth===true?"bluetooth-active-symbolic":"bluetooth-disabled-symbolic";bluetoothGlyph:true;accent:root.accent;active:root.ctl.bluetooth===true;toggleEnabled:root.ctl.bluetooth!==null;onClicked:root.perform(root.ctl.bluetooth?"bluetooth-off":"bluetooth-on");onDetails:root.openConnectivity("bluetooth")}}
           Component{id:quickaudio;QuickTile{Layout.fillWidth:true;label:i18n("Звук");detail:root.ctl.muted?i18n("Без звука"):root.pct(root.ctl.volume);iconSource:"audio-headphones";accent:root.accent;active:root.ctl.muted===false;toggleEnabled:root.ctl.volume!==null;onClicked:root.perform("mute");onDetails:root.audioConfigOpen=!root.audioConfigOpen}}
           Component{id:quickpower;QuickTile{Layout.fillWidth:true;label:i18n("Питание");detail:root.ctl.power==="performance"?i18n("Производительность"):root.ctl.power==="balanced"?i18n("Баланс"):root.ctl.power==="power-saver"?i18n("Экономия"):"—";iconSource:"preferences-system-power-management";accent:root.accent;active:root.ctl.power!=="";hasDetails:false;onClicked:root.perform(root.ctl.power==="balanced"?"power-saver":"balanced")}}
           Component{id:quickquiet;Loader{Layout.minimumWidth:0;Layout.fillWidth:true;source:"QuietTile.qml";onLoaded:item.accent=Qt.binding(()=>root.accent)}}
           Component{id:quickfocus;QuickTile{Layout.fillWidth:true;label:i18n("Фокус");detail:root.focusRemaining?root.countdown(root.focusRemaining):i18n("25 минут");iconSource:"chronometer";hasDetails:false;accent:root.accent;active:root.focusRemaining>0;onClicked:root.openPage(1)}}
           Component{id:quicktheme;QuickTile{Layout.fillWidth:true;label:i18n("Тема");detail:colors.light?i18n("Светлая"):i18n("Тёмная");iconSource:"preferences-desktop-theme";hasDetails:false;accent:root.accent;active:!colors.light;onClicked:Plasmoid.configuration.themeMode=colors.light?"dark":"light"}}
           Component{id:quickscreenshot;QuickTile{Layout.fillWidth:true;label:i18n("Снимок");detail:i18n("Spectacle");iconSource:"spectacle";hasDetails:false;accent:root.accent;onClicked:root.perform("screenshot")}}
           Component{id:quickproject;QuickTile{Layout.fillWidth:true;label:i18n("Дисплеи");detail:i18n("Настройки KDE");iconSource:"video-display";hasDetails:false;accent:root.accent;onClicked:root.perform("display")}}
           Loader{id:connectivityPaneLoader;Layout.minimumWidth:0;Layout.fillWidth:true;active:root.flyoutOpen&&root.page===2&&!!root.connectivityMode;visible:active;source:"ConnectivityPane.qml";onLoaded:{item.binary=Qt.binding(()=>root.binary);item.mode=Qt.binding(()=>root.connectivityMode);item.closeRequested.connect(()=>root.connectivityMode="");item.nativeRequested.connect(mode=>{if(mode==="wifi")root.perform("network");else if(mode==="bluetooth")root.perform("bluetooth")})}}

           RowLayout{id:settingsExtra;Layout.minimumWidth:0;Layout.fillWidth:true
             Text{Layout.minimumWidth:0;wrapMode:Text.WrapAtWordBoundaryOrAnywhere;font.family:colors.fontFamily;text:i18n("Дополнительные системные плитки");font.bold:true;color:colors.fg;Layout.fillWidth:true}
             GlassButton{text:root.extraConfigOpen?i18n("Свернуть"):i18n("Открыть");checkable:true;checked:root.extraConfigOpen;onClicked:root.extraConfigOpen=!root.extraConfigOpen}
           }
           Loader{Layout.minimumWidth:0;Layout.fillWidth:true;active:root.extraConfigOpen&&root.flyoutOpen&&root.page===2;visible:active;source:"QuickSettingsExtra.qml";onLoaded:{item.accent=Qt.binding(()=>root.accent);item.preferences=Qt.binding(()=>Plasmoid.configuration.extraTilePrefs);item.preferencesEdited.connect(v=>Plasmoid.configuration.extraTilePrefs=v)}}
           RowLayout{id:settingsAudio;Layout.minimumWidth:0;Layout.fillWidth:true
             Text{Layout.minimumWidth:0;wrapMode:Text.WrapAtWordBoundaryOrAnywhere;font.family:colors.fontFamily;text:i18n("Микшер звука");font.bold:true;color:colors.fg;Layout.fillWidth:true}
             GlassButton{text:root.audioConfigOpen?i18n("Свернуть"):i18n("Открыть");checkable:true;checked:root.audioConfigOpen;onClicked:root.audioConfigOpen=!root.audioConfigOpen}
           }
           Loader{Layout.minimumWidth:0;Layout.fillWidth:true;active:root.audioConfigOpen&&root.flyoutOpen&&root.page===2;visible:active;source:"AudioPanel.qml";onLoaded:{item.binary=Qt.binding(()=>root.binary);item.accent=Qt.binding(()=>root.accent)}}
           RowLayout{id:settingsTray;Layout.minimumWidth:0;Layout.fillWidth:true
             Text{Layout.minimumWidth:0;wrapMode:Text.WrapAtWordBoundaryOrAnywhere;font.family:colors.fontFamily;text:i18n("Системный трей");color:colors.fg;font.bold:true;Layout.fillWidth:true}
             GlassButton{text:root.trayConfigOpen?i18n("Свернуть"):i18n("Открыть");checkable:true;checked:root.trayConfigOpen;onClicked:root.trayConfigOpen=!root.trayConfigOpen}
           }
           Loader{Layout.minimumWidth:0;Layout.fillWidth:true;Layout.preferredHeight:active?280:0;active:root.trayConfigOpen&&root.flyoutOpen&&root.page===2;visible:active;source:"TrayPanel.qml";onLoaded:{item.compact=false;item.accent=Qt.binding(()=>root.accent);item.preferences=Qt.binding(()=>Plasmoid.configuration.trayPrefs);item.preferencesEdited.connect(v=>Plasmoid.configuration.trayPrefs=v)}}
           NotificationRulesPane{id:settingsNotifications;Layout.fillWidth:true;appRules:Plasmoid.configuration.notificationAppRules;quiet:Plasmoid.configuration.notificationCapsuleQuiet;onRulesEdited:v=>Plasmoid.configuration.notificationAppRules=v;onQuietEdited:v=>Plasmoid.configuration.notificationCapsuleQuiet=v;onNativeSettings:root.request("--quick-native notifications")}
           SmoothCheckBox{text:i18n("Показывать отдельные баннеры Smooth");checked:Plasmoid.configuration.notificationBannerEnabled;onToggled:Plasmoid.configuration.notificationBannerEnabled=checked}
           Text{visible:Plasmoid.configuration.notificationBannerEnabled;Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WordWrap;font.family:colors.fontFamily;font.pixelSize:colors.px(11);color:colors.muted;text:i18n("Выберите приложения в истории уведомлений, раздел «Правила». В настройках KDE отключите всплывающие уведомления только для выбранных приложений, оставив историю. Smooth не меняет эти настройки. По умолчанию текст скрыт.")}
           Text{visible:Plasmoid.configuration.notificationBannerEnabled;Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WordWrap;font.family:colors.fontFamily;font.pixelSize:colors.px(11);color:colors.muted;text:i18n("Текст может содержать личные данные. Разрешайте предпросмотр только доверенным приложениям. При неизвестном статусе блокировки или полноэкранного режима баннеры не отображаются.")}
           SmoothCheckBox{visible:Plasmoid.configuration.notificationBannerEnabled;text:i18n("Использовать отдельный скрипт KWin для проверки полноэкранного режима");checked:Plasmoid.configuration.notificationCompositorEvidence;onToggled:Plasmoid.configuration.notificationCompositorEvidence=checked}
           Text{visible:Plasmoid.configuration.notificationBannerEnabled&&Plasmoid.configuration.notificationCompositorEvidence;Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WordWrap;font.family:colors.fontFamily;font.pixelSize:colors.px(11);color:colors.muted;text:i18n("Требуется отдельно установить и включить скрипт Smooth Fullscreen Evidence в настройках KWin. Smooth не устанавливает и не включает его автоматически. При отсутствии безопасного сигнала оставьте обычные уведомления KDE включёнными.")}
           Text{visible:Plasmoid.configuration.notificationBannerEnabled&&Plasmoid.configuration.notificationCompositorEvidence;Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WordWrap;font.family:colors.fontFamily;font.pixelSize:colors.px(11);color:colors.muted;text:notificationBanner.item?.bridgeReadiness==="fresh"?i18n("Связь с KWin установлена"):notificationBanner.item?.bridgeReadiness==="inactive"?i18n("Выберите приложение в правилах баннеров"):notificationBanner.item?.bridgeReadiness==="unavailable"?i18n("Получатель KWin недоступен"):i18n("Ожидание безопасного сигнала KWin")}
           Text{visible:Plasmoid.configuration.notificationBannerEnabled&&notificationBanner.item?.guardState!=="ready";Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WordWrap;font.family:colors.fontFamily;font.pixelSize:colors.px(11);color:colors.muted;text:i18n("Баннеры приостановлены: тихий режим или недоступен безопасный статус KDE.")}
           Repeater{model:Plasmoid.configuration.notificationBannerEnabled?Object.keys(NotificationBannerLogic.clean(Plasmoid.configuration.notificationBannerRules)):[]
             RowLayout{required property string modelData;Layout.fillWidth:true
               Text{Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WrapAtWordBoundaryOrAnywhere;textFormat:Text.PlainText;font.family:colors.fontFamily;color:colors.fg;text:modelData.split(":")[1]}
               GlassButton{text:i18n("Сбросить");onClicked:Plasmoid.configuration.notificationBannerRules=NotificationBannerLogic.edit(Plasmoid.configuration.notificationBannerRules,modelData,"off")}
             }
           }
           SmoothCheckBox{text:i18n("Капсула: количество новых уведомлений");checked:Plasmoid.configuration.notifyPill;onToggled:Plasmoid.configuration.notifyPill=checked}
           SmoothCheckBox{visible:Plasmoid.configuration.notifyPill;text:i18n("Показывать название приложения в капсуле");checked:Plasmoid.configuration.notifyPillApp;onToggled:Plasmoid.configuration.notifyPillApp=checked}
           RowLayout{Layout.minimumWidth:0;visible:Plasmoid.configuration.notifyPill||Plasmoid.configuration.notificationBannerEnabled;Layout.fillWidth:true;Text{Layout.minimumWidth:0;wrapMode:Text.WordWrap;font.family:colors.fontFamily;text:i18n("Время показа уведомления (сек.)");color:colors.fg;Layout.fillWidth:true} GlassSpin{from:4;to:60;value:NotificationDisplay.seconds(Plasmoid.configuration.notifyPillSeconds);onValueModified:Plasmoid.configuration.notifyPillSeconds=value}}
           Text{visible:Plasmoid.configuration.notifyPill||Plasmoid.configuration.notificationBannerEnabled;Layout.minimumWidth:0;Layout.fillWidth:true;font.family:colors.fontFamily;text:i18n("Где показывать новые уведомления");wrapMode:Text.WordWrap;color:colors.fg}
           SmoothComboBox{visible:Plasmoid.configuration.notifyPill||Plasmoid.configuration.notificationBannerEnabled;Layout.fillWidth:true;model:[i18n("Капсула"),i18n("Сверху слева"),i18n("Сверху справа"),i18n("Снизу слева"),i18n("Снизу справа")];syncIndex:["pill","top-left","top-right","bottom-left","bottom-right"].indexOf(root.notificationPlacement);onActivated:i=>Plasmoid.configuration.notifyPillPosition=["pill","top-left","top-right","bottom-left","bottom-right"][i]}
           Text{visible:Plasmoid.configuration.notifyPill&&!Plasmoid.configuration.notificationBannerEnabled;Layout.minimumWidth:0;Layout.fillWidth:true;text:i18n("Углы относятся только к открытой панели Smooth на её экране. Пока панель закрыта, уведомление остаётся в капсуле. Положение системных баннеров меняется в настройках KDE.");font.family:colors.fontFamily;color:colors.muted;font.pixelSize:colors.px(11);wrapMode:Text.WordWrap}
           SmoothCheckBox{visible:Plasmoid.configuration.notifyPill;text:i18n("Скрывать уведомления Smooth поверх полноэкранного окна");checked:Plasmoid.configuration.notificationSuppressFullscreen;onToggled:Plasmoid.configuration.notificationSuppressFullscreen=checked}
           Text{visible:Plasmoid.configuration.notifyPill&&Plasmoid.configuration.notificationSuppressFullscreen&&root.notificationFullscreenState==="unknown";Layout.minimumWidth:0;Layout.fillWidth:true;text:i18n("Полноэкранный режим не подтверждён KDE. Используются обычные правила капсулы.");font.family:colors.fontFamily;color:colors.muted;font.pixelSize:colors.px(11);wrapMode:Text.WordWrap}


           SmoothCheckBox{id:settingsMedia;text:i18n("Капсула: ход воспроизведения");checked:Plasmoid.configuration.mediaPillProgress;onToggled:Plasmoid.configuration.mediaPillProgress=checked}
           SmoothCheckBox{text:i18n("Капсула: управление музыкой при наведении");checked:Plasmoid.configuration.mediaPillKeys;onToggled:Plasmoid.configuration.mediaPillKeys=checked}
           SmoothCheckBox{text:i18n("Капсула: изменение громкости");checked:Plasmoid.configuration.volumePill;onToggled:Plasmoid.configuration.volumePill=checked}
           SmoothCheckBox{text:i18n("Капсула: активные микрофон и камера");checked:Plasmoid.configuration.privacyIndicators;onToggled:Plasmoid.configuration.privacyIndicators=checked}
           Text{Layout.minimumWidth:0;font.family:colors.fontFamily;visible:Plasmoid.configuration.privacyIndicators;text:i18n("Показываются только подтверждённые локальные потоки; отсутствие индикатора не означает, что устройство выключено.");color:colors.muted;wrapMode:Text.WordWrap;Layout.fillWidth:true}
           RowLayout{id:settingsDevices;Layout.minimumWidth:0;Layout.fillWidth:true
             Text{Layout.minimumWidth:0;wrapMode:Text.WrapAtWordBoundaryOrAnywhere;font.family:colors.fontFamily;text:i18n("Устройства");color:colors.fg;font.bold:true;Layout.fillWidth:true}
             GlassButton{text:root.devicesConfigOpen?i18n("Свернуть"):i18n("Открыть");checkable:true;checked:root.devicesConfigOpen;onClicked:root.devicesConfigOpen=!root.devicesConfigOpen}
           }
           ColumnLayout{Layout.minimumWidth:0;visible:root.devicesConfigOpen;Layout.fillWidth:true
             Text{font.family:colors.fontFamily;text:i18n("Заряд Bluetooth");color:colors.fg;font.bold:true}
             BluetoothRingPicker{Layout.fillWidth:true;info:root.btInfo;preferences:Plasmoid.configuration.btRingSelection;onPreferencesEdited:value=>Plasmoid.configuration.btRingSelection=value}
             Text{Layout.minimumWidth:0;font.family:colors.fontFamily;visible:!root.btInfo.devices?.length;text:root.btInfo.available?i18n("Нет устройств с доступным зарядом"):i18n("Данные Bluetooth недоступны");wrapMode:Text.WordWrap;Layout.fillWidth:true;color:colors.muted}
             Repeater{model:root.btInfo.devices||[];RowLayout{Layout.minimumWidth:0;Layout.fillWidth:true;AdaptiveText{Layout.minimumWidth:0;font.family:colors.fontFamily;text:modelData.name;color:colors.fg;Layout.fillWidth:true;elide:Text.ElideRight}MetricBar{label:"";value:modelData.battery;accent:root.accent;Layout.preferredWidth:90}}}
             Text{font.family:colors.fontFamily;text:i18n("Съёмные носители");color:colors.fg;font.bold:true}
             Text{Layout.minimumWidth:0;font.family:colors.fontFamily;visible:!root.usbInfo.devices?.length;text:root.usbInfo.available?i18n("Нет съёмных носителей"):i18n("Сведения недоступны");color:colors.muted;wrapMode:Text.WordWrap;Layout.fillWidth:true}
             Repeater{model:root.usbInfo.devices||[];ColumnLayout{Layout.minimumWidth:0;Layout.fillWidth:true;Text{font.family:colors.fontFamily;text:modelData.name+" · "+Math.round((modelData.bytes??0)/1073741824)+" "+i18n("ГБ");color:colors.fg;font.bold:true}
                Repeater{model:modelData.partitions||[];AdaptiveText{Layout.minimumWidth:0;font.family:colors.fontFamily;text:modelData.label+" · "+modelData.filesystem+" · "+(modelData.mounted?i18n("Подключён"):i18n("Не подключён"));color:colors.muted;Layout.fillWidth:true;elide:Text.ElideRight}}
             }}
           }

           RowLayout{id:settingsMetrics;Layout.minimumWidth:0;Layout.fillWidth:true;MetricBar{label:"CPU";value:root.stats.cpu;accent:root.accent;Layout.fillWidth:true} MetricBar{label:"RAM";value:root.stats.ram;accent:"#75d9e3";Layout.fillWidth:true} MetricBar{label:"GPU";value:root.stats.gpu;accent:"#ffacbf";Layout.fillWidth:true}}
           Rectangle{Layout.fillWidth:true;Layout.preferredHeight:48;radius:10;color:"#22ffffff";Row{anchors.fill:parent;anchors.margins:5;spacing:2;Repeater{model:root.history;Rectangle{width:Math.max(2,(parent.width-31*2)/32);height:Math.max(2,parent.height*modelData/100);anchors.bottom:parent.bottom;radius:2;color:root.accent}}}}
           Text{Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WrapAtWordBoundaryOrAnywhere;font.family:colors.fontFamily;text:i18n("Диск: %1  ·  Батарея: %2  ·  CPU: %3 °C",root.pct(root.ctl.disk),root.pct(root.stats.battery),root.stats.temp??"—");color:colors.fg}
           Text{Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WrapAtWordBoundaryOrAnywhere;font.family:colors.fontFamily;text:i18n("Время работы: %1",root.metricDuration(root.stats.uptime_seconds));textFormat:Text.PlainText;color:colors.muted}
           RowLayout{Layout.minimumWidth:0;Layout.fillWidth:true
             Text{font.family:colors.fontFamily;text:i18n("Сеть");color:colors.fg}
             SmoothComboBox{Layout.fillWidth:true;textRole:"label";valueRole:"key";model:root.metricChoices(root.stats.network_devices,root.selectedNetworkDevice);syncKey:root.selectedNetworkDevice;onActivated:root.selectedNetworkDevice=currentValue}
           }
           Text{Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WrapAtWordBoundaryOrAnywhere;font.family:colors.fontFamily;text:"↓ "+root.speed(root.selectedNetworkStats.rx_bytes_sec)+"   ↑ "+root.speed(root.selectedNetworkStats.tx_bytes_sec);textFormat:Text.PlainText;color:colors.muted}
           RowLayout{Layout.minimumWidth:0;Layout.fillWidth:true
             Text{font.family:colors.fontFamily;text:i18n("Диск");color:colors.fg}
             SmoothComboBox{Layout.fillWidth:true;textRole:"label";valueRole:"key";model:root.metricChoices(root.stats.disk_devices,root.selectedDiskDevice);syncKey:root.selectedDiskDevice;onActivated:root.selectedDiskDevice=currentValue}
           }
           Text{Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WrapAtWordBoundaryOrAnywhere;font.family:colors.fontFamily;text:i18n("Диск")+"  ← "+root.speed(root.selectedDiskStats.read_bytes_sec)+"  → "+root.speed(root.selectedDiskStats.write_bytes_sec);textFormat:Text.PlainText;color:colors.muted}
           Text{Layout.fillWidth:true;font.family:colors.fontFamily;text:i18n("Батареи");font.bold:true;color:colors.fg}
           Text{Layout.fillWidth:true;visible:!root.stats.batteries?.length;font.family:colors.fontFamily;text:root.stats.batteries===null||root.stats.batteries===undefined?i18n("Данные батареи недоступны"):i18n("Батареи не обнаружены");color:colors.muted;wrapMode:Text.WordWrap}
           Repeater{model:root.stats.batteries||[]
             Text{required property var modelData;Layout.minimumWidth:0;Layout.fillWidth:true;wrapMode:Text.WrapAtWordBoundaryOrAnywhere;textFormat:Text.PlainText;font.family:colors.fontFamily;text:modelData.id+" · "+root.pct(modelData.capacity)+" · "+root.metricBatteryStatus(modelData.status)+" · "+root.metricBatteryTime(modelData);color:colors.muted}
           }
           Text{Layout.fillWidth:true;font.family:colors.fontFamily;text:i18n("Видеокарты");font.bold:true;color:colors.fg}
           Text{Layout.fillWidth:true;visible:!root.stats.gpus?.length;font.family:colors.fontFamily;text:root.stats.gpus===null||root.stats.gpus===undefined?i18n("Данные GPU недоступны"):i18n("Видеокарты не обнаружены");color:colors.muted;wrapMode:Text.WordWrap}
           Repeater{model:root.stats.gpus||[]
             ColumnLayout{required property var modelData;Layout.minimumWidth:0;Layout.fillWidth:true;spacing:2
               Text{Layout.minimumWidth:0;Layout.fillWidth:true;wrapMode:Text.WrapAtWordBoundaryOrAnywhere;textFormat:Text.PlainText;font.family:colors.fontFamily;text:modelData.id+" · "+(modelData.model??i18n("Модель неизвестна"))+(modelData.pci_vendor_id&&modelData.pci_device_id?" ("+modelData.pci_vendor_id+":"+modelData.pci_device_id+")":"");color:colors.fg}
               Text{Layout.minimumWidth:0;Layout.fillWidth:true;wrapMode:Text.WrapAtWordBoundaryOrAnywhere;textFormat:Text.PlainText;font.family:colors.fontFamily;text:i18n("Нагрузка: %1 · VRAM: %2 / %3",root.pct(modelData.busy),root.metricVram(modelData.vram_used_bytes),root.metricVram(modelData.vram_total_bytes));color:colors.muted}
               Text{Layout.minimumWidth:0;Layout.fillWidth:true;wrapMode:Text.WrapAtWordBoundaryOrAnywhere;textFormat:Text.PlainText;font.family:colors.fontFamily;text:i18n("Температура: %1",modelData.temperature_c===null||modelData.temperature_c===undefined?"—":modelData.temperature_c.toFixed(1)+" °C"+(modelData.temperature_label?" ("+modelData.temperature_label+")":""));color:colors.muted}
             }
           }
           RowLayout{Layout.minimumWidth:0;Layout.fillWidth:true;SystemGlyph{source:"audio-volume-high";ink:colors.fg;Layout.preferredWidth:22;Layout.preferredHeight:22}
             GlassSlider{id:vol;Layout.fillWidth:true;from:0;to:100;enabled:root.ctl.volume!==null;value:root.ctl.volume??0;onPressedChanged:if(!pressed&&enabled)root.perform("volume",value)}
             GlassButton{icon.name:root.ctl.muted?"audio-volume-muted":"audio-volume-high";enabled:root.ctl.volume!==null;onClicked:root.perform("mute")}}
           RowLayout{Layout.minimumWidth:0;Layout.fillWidth:true;SystemGlyph{source:"display-brightness";ink:colors.fg;Layout.preferredWidth:22;Layout.preferredHeight:22}
             GlassSlider{id:brightness;Layout.fillWidth:true;from:5;to:100;enabled:root.ctl.brightness!==null;value:root.ctl.brightness??5;onPressedChanged:if(!pressed&&enabled)root.perform("brightness",value)}}
           ExternalBrightnessPane{Layout.fillWidth:true;pollingEnabled:root.flyoutOpen&&root.page===2;accent:root.accent}
           ActionFlow{Layout.minimumWidth:0;Layout.fillWidth:true
             ActionButton{text:root.ctl.wifi===null?"Wi-Fi —":root.ctl.wifi?"Wi-Fi вкл.":"Wi-Fi выкл.";enabled:root.ctl.wifi!==null;onClicked:root.perform(root.ctl.wifi?"wifi-off":"wifi-on")}
             ActionButton{text:root.ctl.bluetooth===null?"Bluetooth —":root.ctl.bluetooth?"Bluetooth вкл.":"Bluetooth выкл.";enabled:root.ctl.bluetooth!==null;onClicked:root.perform(root.ctl.bluetooth?"bluetooth-off":"bluetooth-on")}
           }
           ActionFlow{Layout.minimumWidth:0;Layout.fillWidth:true;Repeater{model:["power-saver","balanced","performance"];ActionButton{text:modelData==="power-saver"?i18n("Экономия энергии"):modelData==="balanced"?i18n("Сбалансированный"):i18n("Производительность");enabled:root.ctl.power!=="";checkable:true;checked:root.ctl.power===modelData;onClicked:root.perform(modelData)}}}
           ActionFlow{id:settingsNative
             ActionButton{text:i18n("Настройки KDE");onClicked:root.perform("system")}
             ActionButton{text:i18n("Диспетчер задач");onClicked:root.openPage(5)}
             ActionButton{text:i18n("Мониторинг");onClicked:root.perform("monitor")}
             ActionButton{text:i18n("Обзор");onClicked:root.perform("overview")}
           }
           ActionFlow{Layout.minimumWidth:0;Layout.fillWidth:true;ActionButton{text:i18n("Сеть");onClicked:root.perform("network")} ActionButton{text:i18n("Bluetooth");onClicked:root.perform("bluetooth")} ActionButton{text:i18n("Дисплеи");onClicked:root.perform("display")}}
           ActionFlow{Layout.minimumWidth:0;Layout.fillWidth:true;ActionButton{text:i18n("Звук");onClicked:root.perform("sound")} ActionButton{text:i18n("Ночной цвет");onClicked:root.perform("nightlight")} ActionButton{text:i18n("Цвет");onClicked:root.perform("color-picker")}}
           RowLayout{id:settingsUpdates;Layout.minimumWidth:0;Layout.fillWidth:true
             Text{Layout.minimumWidth:0;wrapMode:Text.WrapAtWordBoundaryOrAnywhere;font.family:colors.fontFamily;text:i18n("Локальные обновления Smooth");font.bold:true;color:colors.fg;Layout.fillWidth:true}
             GlassButton{text:i18n("Проверить");onClicked:root.checkLocalUpdate()}
           }
           SmoothCheckBox{text:i18n("Проверять локальную папку релизов");checked:Plasmoid.configuration.checkLocalUpdates;onToggled:Plasmoid.configuration.checkLocalUpdates=checked}
           Text{Layout.minimumWidth:0;font.family:colors.fontFamily;text:root.updateInfo.available?i18n("Установлено %1 · релиз %2",root.updateInfo.installed_version??"—",root.updateInfo.release_version??"—"):i18n("Локальная папка стабильных релизов не настроена");color:colors.muted;Layout.fillWidth:true;wrapMode:Text.WordWrap}
           Text{Layout.minimumWidth:0;font.family:colors.fontFamily;visible:root.updateInfo.update_available===true;text:i18n("SHA-256 проверен; установка отдельно через локальный скрипт, при отключённой стабильной панели. Активная тестовая панель не изменяется.");color:colors.muted;Layout.fillWidth:true;wrapMode:Text.WordWrap}
           SmoothCheckBox{text:i18n("Автоматически проверять подписанные обновления");checked:Plasmoid.configuration.remoteUpdateAutoCheck;onToggled:Plasmoid.configuration.remoteUpdateAutoCheck=checked}
           RemoteUpdatePane{Layout.fillWidth:true;autoCheck:Plasmoid.configuration.remoteUpdateAutoCheck}
           RowLayout{id:settingsBackup;Layout.minimumWidth:0;Layout.fillWidth:true
             GlassButton{text:i18n("Экспорт оформления");Layout.fillWidth:true;onClicked:exportPrefs.open()}
             GlassButton{text:i18n("Импорт оформления");Layout.fillWidth:true;onClicked:importPrefs.open()}
           }
           ColumnLayout{Layout.minimumWidth:0;visible:root.importedPrefs!==null;Layout.fillWidth:true
             Text{Layout.minimumWidth:0;font.family:colors.fontFamily;Layout.fillWidth:true;wrapMode:Text.WordWrap;color:colors.fg;text:root.importedPrefs?i18n("Тема: %1, прозрачность: %2%. Папки и закрепления будут заменены. Личные данные и приватные переключатели не импортируются.",root.importedPrefs.themeMode,root.importedPrefs.glassOpacity):""}
             Text{Layout.minimumWidth:0;font.family:colors.fontFamily;Layout.fillWidth:true;wrapMode:Text.WordWrap;color:colors.muted;visible:root.importedPrefs!==null&&(root.importedPrefs.islandGroupMode!==undefined||root.importedPrefs.glassCorners!==undefined||root.importedPrefs.glassBorderMode!==undefined||root.importedPrefs.glassShadowStrength!==undefined||root.importedPrefs.startSize!==undefined||root.importedPrefs.startBrowseMode!==undefined||root.importedPrefs.weatherUnits!==undefined||root.importedPrefs.calendarWeekStart!==undefined||root.importedPrefs.panelMeterMode!==undefined||root.importedPrefs.gpuMeterMode!==undefined||root.importedPrefs.statusBatteryPercent!==undefined||root.importedPrefs.statusClock!==undefined||root.importedPrefs.statusWeather!==undefined||root.importedPrefs.statusNetwork!==undefined||root.importedPrefs.statusSound!==undefined||root.importedPrefs.statusBattery!==undefined||root.importedPrefs.statusBatteryWithWeather!==undefined||root.importedPrefs.statusMicrophone!==undefined||root.importedPrefs.statusCamera!==undefined||root.importedPrefs.startPlacement!==undefined||root.importedPrefs.startButtonStyle!==undefined);text:i18n("Также будут применены указанные в файле настройки групп островков, оформления, Пуска, единиц температуры и первого дня недели.")}
             ActionFlow{ActionButton{text:i18n("Применить");onClicked:root.applyPrefs()} ActionButton{text:i18n("Отмена");onClicked:root.importedPrefs=null}}
           }
           RowLayout{id:settingsStart;Layout.minimumWidth:0;Layout.fillWidth:true
             Text{Layout.minimumWidth:0;wrapMode:Text.WrapAtWordBoundaryOrAnywhere;font.family:colors.fontFamily;text:i18n("Поисковая система");color:colors.fg;Layout.fillWidth:true}
             SmoothComboBox{model:["DuckDuckGo","Google","Яндекс","Bing",i18n("Своя")];syncIndex:Math.max(0,["duckduckgo","google","yandex","bing","custom"].indexOf(root.searchEngine));onActivated:Plasmoid.configuration.webSearchEngine=["duckduckgo","google","yandex","bing","custom"][currentIndex]}
           }
           GlassField{visible:root.searchEngine==="custom";Layout.fillWidth:true;placeholderText:"https://example.com/search?q={q}";text:Plasmoid.configuration.customSearchTemplate;onEditingFinished:Plasmoid.configuration.customSearchTemplate=text}
           RowLayout{Layout.fillWidth:true;Layout.minimumWidth:0
             Text{Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WordWrap;font.family:colors.fontFamily;color:colors.fg;text:i18n("Вид меню Пуск")}
             SmoothComboBox{Layout.fillWidth:true;textRole:"label";valueRole:"key";model:[{key:"tiles",label:i18n("Плитки")},{key:"list",label:i18n("Список")}];syncKey:Plasmoid.configuration.appDisplayMode;onActivated:Plasmoid.configuration.appDisplayMode=currentValue}
           }
           RowLayout{Layout.minimumWidth:0;Layout.fillWidth:true
             SmoothCheckBox{text:i18n("Запоминать выбор в поиске");checked:root.learnSearch;onToggled:Plasmoid.configuration.learnSearch=checked;Layout.fillWidth:true}
             GlassButton{text:i18n("Очистить");onClicked:root.request("--habit-clear")}
           }
           SmoothCheckBox{id:settingsPrivacy;text:i18n("Учёт времени приложений (локально)");checked:root.screenTracking;onToggled:Plasmoid.configuration.screenTracking=checked}
           ScreenTimePane{Layout.fillWidth:true;tracking:root.screenTracking;records:root.screenTime;now:root.now}
           GlassButton{visible:root.screenTracking;text:i18n("Удалить локальную статистику");onClicked:{root.screenTime={};Plasmoid.configuration.screenTime="{}"}}

         }
       }
       SmoothScrollView{
         id:aiScroll;clip:true;Layout.minimumWidth:0;Layout.minimumHeight:0
         ColumnLayout{
           width:aiScroll.usableWidth;spacing:12
           Text{font.family:colors.fontFamily;text:i18n("Лимиты ИИ");font.bold:true;font.pixelSize:colors.px(20);color:colors.fg}
           AiAgentPane{id:aiAgentPane;Layout.fillWidth:true;targetData:root.aiTargetData;loading:root.aiTargetLoading;selected:root.aiTargetFile.length>0;resultMessage:root.aiTargetResult
             onChooseRequested:{root.aiPickerActive=true;aiTargetPicker.open()}
             onReloadRequested:root.loadAgentTargets()
             onClearRequested:root.clearAgentTargets()
             onExportRequested:{root.aiPickerActive=true;aiTargetExportPicker.open()}
             onOpenRequested:(id,action)=>{if(root.aiTargetFile&&/^[a-f0-9]{16}$/.test(id)&&["task","workspace"].includes(action))root.request("--ai-target-open "+root.hex(root.aiTargetFile)+" "+id+" "+action)}
           }
           SmoothCheckBox{Layout.fillWidth:true;text:i18n("Завершения ИИ в капсуле");checked:Plasmoid.configuration.aiCompletionPill;onToggled:{Plasmoid.configuration.aiCompletionPill=checked;if(checked)root.request("--ai-status")}}
           ColumnLayout{Layout.fillWidth:true;Layout.minimumWidth:0
             Text{Layout.fillWidth:true;Layout.minimumWidth:0;font.family:colors.fontFamily;color:colors.muted;wrapMode:Text.WordWrap;text:i18n("Поиск только по именам файлов в выбранной папке. Разрешите чтение каждого экспорта отдельно.")}
             ActionFlow{
               ActionButton{text:i18n("Папка локальных экспортов лимитов ИИ");onClicked:{root.catalogPickerActive=true;aiCatalogPicker.open()}}
               ActionButton{text:i18n("Найти экспорты");enabled:root.aiCatalogDirectory.length>0;onClicked:root.discoverAi()}
               ActionButton{text:i18n("Отключить папку");visible:root.aiCatalogDirectory.length>0;onClicked:root.clearAiCatalog()}
             }
             Repeater{model:root.aiCatalogCandidates;delegate:SmoothCheckBox{required property var modelData;Layout.fillWidth:true;text:modelData.provider+" / "+modelData.alias+" · "+root.aiCatalogKind(modelData.kind);checked:root.aiApproved.includes(modelData.id);onToggled:root.approveAi(modelData.id,checked)}}
           }
           Repeater{model:root.discoveredProfiles;delegate:Text{required property var modelData;Layout.fillWidth:true;Layout.minimumWidth:0;font.family:colors.fontFamily;color:colors.fg;textFormat:Text.PlainText;wrapMode:Text.WrapAtWordBoundaryOrAnywhere;text:modelData.account_label+" · "+root.aiProfileMode(modelData.mode)+(modelData.plan?" / "+modelData.plan:"")+" · "+i18n("Снимок профиля")+": "+Qt.formatDateTime(new Date(modelData.observed_at*1000),Qt.locale().dateTimeFormat(Locale.ShortFormat))}}
           AiQuotaSettings{
             Layout.fillWidth:true;Layout.minimumWidth:0
             plans:root.aiPlans;detailMode:root.aiQuotaDetail;windowMode:root.aiQuotaWindow;countMode:root.aiQuotaCount
             both:Plasmoid.configuration.aiQuotaBoth;grouped:Plasmoid.configuration.aiQuotaGrouped
             onDetailRequested:v=>Plasmoid.configuration.aiQuotaDetail=Quota.detail(v)
             onWindowRequested:v=>Plasmoid.configuration.aiQuotaWindow=Quota.selection(v)
             onCountRequested:v=>Plasmoid.configuration.aiQuotaCount=Quota.count(v)
             onBothRequested:v=>Plasmoid.configuration.aiQuotaBoth=v
             onGroupedRequested:v=>Plasmoid.configuration.aiQuotaGrouped=v
             onSeatRequested:(k,v)=>Plasmoid.configuration.aiQuotaSeats=Quota.setSeat(Plasmoid.configuration.aiQuotaSeats,k,v)
           }
           Text{font.family:colors.fontFamily;visible:root.aiStatusAccounts.length+root.discoveredAccounts.length>0;text:i18n("Локальные экспорты и прогноз");font.bold:true;color:colors.fg}
           AiQuotaDetails{Layout.fillWidth:true;Layout.minimumWidth:0;plans:root.aiPlans;grouped:Plasmoid.configuration.aiQuotaGrouped;detailMode:root.aiQuotaDetail;countMode:root.aiQuotaCount;accent:root.accent}
           Text{Layout.minimumWidth:0;font.family:colors.fontFamily;visible:root.aiStatusAccounts.length===0;text:i18n("Дополнительные локальные экспорты Codex, Claude и T3: ~/.config/smooth-plasma/ai-status.json. Без явно выбранного файла ничего не читается.");color:colors.muted;wrapMode:Text.WordWrap;Layout.fillWidth:true}
           Text{Layout.minimumWidth:0;font.family:colors.fontFamily;visible:root.limits.length+root.exportedLimits.length===0;wrapMode:Text.WordWrap;Layout.fillWidth:true;text:i18n("Нет подключённых источников. Локальный JSON ~/.config/smooth-plasma/limits.json; ключи и запросы к API не используются.");color:colors.muted}
           GlassButton{text:i18n("Обновить");onClicked:{root.request("--limits");root.request("--quotas");root.request("--ai-status")}}
         }
       }
       SmoothScrollView{
         id:clipScroll;clip:true;Layout.minimumWidth:0;Layout.minimumHeight:0
         ColumnLayout{
           width:clipScroll.usableWidth;spacing:9
           Text{font.family:colors.fontFamily;text:i18n("Буфер и файлы");color:colors.fg;font.pixelSize:colors.px(20);font.bold:true}
           Text{Layout.minimumWidth:0;font.family:colors.fontFamily;text:i18n("История загружается только по кнопке. Не хранится в Smooth; секреты и коды по известным признакам скрываются.");color:colors.muted;wrapMode:Text.WordWrap;Layout.fillWidth:true}
           ClipboardHistoryPane{id:clipPane;Layout.fillWidth:true;hostActive:root.flyoutOpen&&root.page===4;items:root.clipboardItems;available:root.clipboardAvailable;pinnedItems:root.clipboardPins;pinnedAvailable:root.clipboardPinsAvailable;walletItems:root.walletPins;walletAvailable:root.walletPinsAvailable;walletMessage:root.walletPinMessage
             onPreviewRequested:(index,fingerprint,serial)=>root.requestClipboardSelection("preview",index,fingerprint,serial)
             onSelectionQrRequested:(index,fingerprint,serial)=>root.requestClipboardSelection("qr",index,fingerprint,serial)
             onNativeOcrRequested:ocrPicker.open()
             onTypedPreviewRevealed:item=>{if(!root.flyoutOpen||root.page!==4||!item)return;const f=clipScroll.contentItem;if(f&&f.contentItem){const pos=item.mapToItem(f.contentItem,0,0);f.contentY=Math.max(0,Math.min(pos.y-54,Math.max(0,f.contentHeight-f.height)))}}
             onWalletListRequested:root.request("--clipboard-wallet-pins acknowledged-wallet "+root.walletGeneration)
             onWalletPinRequested:(index,fingerprint)=>root.request("--clipboard-wallet-pin "+index+" "+fingerprint+" acknowledged-wallet")
             onWalletUnpinRequested:(id)=>root.request("--clipboard-wallet-unpin "+id+" acknowledged-wallet")
             onWalletCopyRequested:(id)=>root.request("--clipboard-wallet-text "+id+" acknowledged-wallet")
             onWalletStatusRequested:root.request("--clipboard-wallet-status "+root.walletGeneration)
             onWalletClearRequested:root.clearWalletPins()
             onPinsRequested:root.request("--clipboard-pins");onPinRequested:(index,fingerprint)=>root.request("--clipboard-pin "+index+" "+fingerprint+" acknowledged-local");onUnpinRequested:(id)=>root.request("--clipboard-unpin "+id);onPinnedCopyRequested:(id)=>root.request("--clipboard-pinned-text "+id);onLoadRequested:root.request("--clipboard-history");onNativeRequested:{root.flyoutOpen=false;root.perform("clipboard")} onTypedCopyCloseRequested:root.flyoutOpen=false
             onCopyCloseRequested:(index,fingerprint)=>{root.clipboardCloseRequest="--clipboard-text "+index+" "+fingerprint;root.request(root.clipboardCloseRequest)}
             onCopyRequested:(index,fingerprint)=>{root.clipboardCloseRequest="";root.request("--clipboard-text "+index+" "+fingerprint)}}
           Text{font.family:colors.fontFamily;text:i18n("QR для текста или ссылки");color:colors.fg;font.bold:true}
           RowLayout{Layout.minimumWidth:0;Layout.fillWidth:true
             GlassField{id:qrInput;placeholderText:"https://…";Layout.fillWidth:true}
             GlassButton{text:"QR";onClicked:root.request("--qr "+root.hex(qrInput.text.slice(0,600)))}
           }
           Rectangle{visible:!!root.qrData;Layout.alignment:Qt.AlignHCenter;Layout.preferredWidth:180;Layout.preferredHeight:180;color:colors.fg;radius:8
             Canvas{id:qrCanvas;anchors.fill:parent;anchors.margins:4
               onPaint:{const ctx=getContext("2d");ctx.reset();ctx.fillStyle="white";ctx.fillRect(0,0,width,height);const q=root.qrData;if(!q)return;const cell=Math.floor(Math.min(width,height)/(q.size+8));const x0=Math.floor((width-(q.size+8)*cell)/2)+4*cell;const y0=Math.floor((height-(q.size+8)*cell)/2)+4*cell;ctx.fillStyle="black";for(let y=0;y<q.size;y++)for(let x=0;x<q.size;x++)if(q.rows[y][x]==="1")ctx.fillRect(x0+x*cell,y0+y*cell,cell,cell)}
               Connections{target:root;function onQrDataChanged(){qrCanvas.requestPaint()}}
             }
           }
           ActionFlow{Layout.minimumWidth:0;Layout.fillWidth:true
             ActionButton{text:i18n("OCR изображения");onClicked:ocrPicker.open()}
             ActionButton{text:i18n("Снимок экрана");onClicked:root.perform("screenshot")}
           }
           ImageMarkupPane{id:markupPane;Layout.fillWidth:true;onScreenshotRequested:root.perform("screenshot");onSaveRequested:(src,dst,w,h,marks)=>root.request("--markup-save "+root.hex(src)+" "+root.hex(dst)+" "+w+" "+h+" "+root.hex(marks))}
           QQC2.TextArea{visible:!!root.ocrResult&&root.ocrResult.available;readOnly:true;selectByMouse:true;color:colors.fg;wrapMode:TextEdit.Wrap;Layout.fillWidth:true;text:root.ocrResult&&root.ocrResult.text||"";background:Rectangle{color:colors.tile;radius:8}}
           Text{font.family:colors.fontFamily;visible:!!root.ocrResult&&!root.ocrResult.available;text:i18n("OCR недоступен: нужен tesseract с языковыми пакетами.");color:colors.warningText}
           SmoothCheckBox{text:i18n("Показывать новые снимки из выбранной папки");checked:root.screenshotWatch;onToggled:Plasmoid.configuration.screenshotWatch=checked}
           RowLayout{Layout.minimumWidth:0;visible:root.screenshotWatch;Layout.fillWidth:true;AdaptiveText{Layout.minimumWidth:0;font.family:colors.fontFamily;text:root.screenshotDir||i18n("Папка снимков экрана");color:colors.muted;Layout.fillWidth:true;elide:Text.ElideLeft}GlassButton{text:i18n("Папка");onClicked:screenshotFolderPicker.open()}}
           SmoothCheckBox{text:i18n("Показывать завершённые загрузки на панели");checked:root.watchDownloads;onToggled:Plasmoid.configuration.watchDownloads=checked}
           GlassButton{text:i18n("Недавние загрузки");Layout.fillWidth:true;onClicked:root.request("--downloads")}
           Repeater{model:root.downloads;RowLayout{Layout.minimumWidth:0;Layout.fillWidth:true
             AdaptiveText{Layout.minimumWidth:0;font.family:colors.fontFamily;text:modelData.name;color:colors.fg;elide:Text.ElideRight;Layout.fillWidth:true}
             GlassButton{text:i18n("Открыть");enabled:modelData.safe===true;onClicked:Qt.openUrlExternally(modelData.url)}
             GlassButton{text:"+";enabled:modelData.safe===true;onClicked:root.addStash([modelData.url])}
           }}
         }
       }
       Loader{id:taskManagerLoader;Layout.minimumWidth:0;Layout.fillWidth:true;Layout.fillHeight:true;active:root.page===5&&root.flyoutOpen;visible:active;source:"TaskManagerPane.qml"
         onLoaded:{item.taskData=Qt.binding(()=>root.taskData);item.startupData=Qt.binding(()=>root.startupData);item.metrics=Qt.binding(()=>root.stats);item.resultMessage=Qt.binding(()=>root.taskResult);item.accent=Qt.binding(()=>root.accent);item.active=true
           item.refreshRequested.connect(()=>root.request("--taskmanager"));item.resourceRefreshRequested.connect(()=>{if(root.page===5&&root.flyoutOpen&&taskManagerLoader.item?.resourceEnabled)root.request("--taskmanager-resources")});item.startupsRequested.connect(()=>root.request("--startups"));item.nativeStartupsRequested.connect(()=>root.request("--startups-native"))
           item.terminateRequested.connect((pid,start)=>{if(Number.isInteger(pid)&&pid>1&&/^[0-9]{1,20}$/.test(start))root.request("--taskmanager-terminate "+pid+" "+start)})
           item.startupSetRequested.connect((token,state)=>{if(/^[a-f0-9]{16}$/.test(token)&&["hidden","allowed"].includes(state))root.request("--startup-set "+token+" "+state)})
         }
       }
     }
   }
 }
}
}
