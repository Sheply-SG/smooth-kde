// SPDX-License-Identifier: GPL-3.0-only
// Existing NetworkManager profiles and native KDE fallback actions.
// Refresh, visibility and configuration never change network/device state.
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasma5support as Plasma5Support

ColumnLayout {
    id: extras
    ThemePalette{id:colors}
    property color accent:"#a88bff"
    property bool pollingEnabled:true
    property string preferences:'["vpn","hotspot","radio","nightlight","devices","keyboard","microphone"]'
    signal preferencesEdited(string value)
    property string binary: {
      const path=decodeURIComponent(Qt.resolvedUrl("../bin/smooth-kde-core").toString().replace(/^file:\/\//,""))
      return "'"+path.replace(/'/g,"'\\''")+"'"
    }
    readonly property var catalog:[
      {key:"vpn",label:qsTr("VPN / WireGuard"),icon:"network-vpn"},
      {key:"hotspot",label:qsTr("Точка доступа"),icon:"network-wireless-hotspot"},
      {key:"radio",label:qsTr("Авиарежим"),icon:"network-flightmode-on"},
      {key:"nightlight",label:qsTr("Ночной цвет"),icon:"weather-clear-night"},
      {key:"devices",label:qsTr("Съёмные устройства"),icon:"drive-removable-media"},
      {key:"keyboard",label:qsTr("Раскладка"),icon:"input-keyboard"},
      {key:"microphone",label:qsTr("Микрофон"),icon:"audio-input-microphone"}
    ]
    readonly property var order:clean(preferences)
    readonly property var visibleTiles:order.map(k=>catalog.find(c=>c.key===k)).filter(c=>!!c)
    property var nm:({available:false,partial:false,radio:"unavailable",profiles:[]})
    property var removable:({available:false,devices:[]})
    property var storage:({available:false,devices:[]})
    property var mic:({available:false,muted:null})
    property var keyboard:({available:false,current:null,layouts:[]})
    property var night:({available:false})
    property bool nightActionAvailable:false
    property bool isRu:Qt.locale().name.startsWith("ru")
    function trNative(ru,en){return isRu?ru:en}
    property bool managing:false
    property string expanded:""
    property var confirmation:null
    property var inflight:({})
    readonly property bool acting:Object.values(inflight).some(v=>v==="action"||v==="nightAction")
    property string issue:""
    spacing:6

    function clean(s) {
        let v
        try{v=JSON.parse(String(s))}catch(e){v=null}
        if(!Array.isArray(v))v=catalog.map(c=>c.key)
        let a=[]
        for(const k of v)if(catalog.some(c=>c.key===k)&&!a.includes(k))a.push(k)
        return a
    }
    function edit(k,on) {
        if(!catalog.some(c=>c.key===k))return
        let a=order.filter(x=>x!==k);if(on)a.push(k)
        preferencesEdited(JSON.stringify(a))
        if(!on&&expanded===k){expanded="";confirmation=null}
    }
    function move(k,delta) {
        const a=order.slice(),i=a.indexOf(k),j=i+delta
        if(i<0||j<0||j>=a.length)return
        const t=a[i];a[i]=a[j];a[j]=t;preferencesEdited(JSON.stringify(a))
    }
    function profileRows(key) {
        return (Array.isArray(nm.profiles)?nm.profiles:[]).filter(r=>r&&validUuid(r.uuid)&&(key==="vpn"?["vpn","wireguard"].includes(r.kind):r.kind==="hotspot"))
    }
    function validUuid(u){return typeof u==="string"&&/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(u)}
    function activeCount(key){return profileRows(key).filter(x=>x.active).length}
    function detail(key){
        if(key==="vpn"||key==="hotspot")return nm.available?i18n("%1 активных, %2 профилей",activeCount(key),profileRows(key).length):qsTr("NetworkManager недоступен")
        if(key==="radio")return nm.radio==="off"?qsTr("Wi-Fi/WWAN выключены"):nm.radio==="on"?qsTr("Wi-Fi/WWAN включены"):nm.radio==="mixed"?qsTr("Смешанное состояние"):qsTr("Недоступен")
        if(key==="devices")return storage.available?i18n("Устройств: %1",storage.devices.length):removable.available?i18n("Устройств: %1",removable.devices.length):qsTr("Открыть Dolphin")
        if(key==="microphone")return mic.available?mic.muted?qsTr("Заглушён"):qsTr("Доступен"):qsTr("Недоступен")
        if(key==="keyboard"){
            const row=keyboard.available?(keyboard.layouts||[]).find(x=>x.index===keyboard.current):null
            return row&&/^[a-z0-9_-]{1,20}$/i.test(row.short)?row.short.toUpperCase():qsTr("Недоступно")
        }
        if(key==="nightlight"&&night.available){
            if(night.inhibited)return qsTr("Приостановлен")
            if(night.running)return Number.isFinite(night.currentTemperature)?night.currentTemperature+" K":qsTr("Работает")
            return night.enabled?qsTr("По расписанию"):qsTr("Выключен")
        }
        return qsTr("Настройки KDE")
    }
    function tileActive(key){return (key==="vpn"||key==="hotspot")?activeCount(key)>0:key==="radio"&&nm.radio==="off"||key==="nightlight"&&night.running===true||key==="microphone"&&mic.muted===true}
    function send(args,kind){
        const cmd=binary+" "+args
        if(inflight[cmd]!==undefined)return
        let m=Object.assign({},inflight);m[cmd]=kind;inflight=m;exec.connectSource(cmd)
    }
    function refresh(){
        if(!pollingEnabled||!visible||acting)return
        send("--quick-extra","state");send("--storage","storage");send("--microphone","mic");send("--quick-layout","keyboard");send("--quick-nightlight","night");send("--quick-nightlight-capability","nightCapability")
    }
    function openNative(which){
        if(!["nightlight","network","devices"].includes(which)||acting)return
        confirmation=null;send("--quick-native "+which,"action")
    }
    function activateTile(key){
        confirmation=null;issue=""
        if(key==="nightlight"){expanded="nightlight";return}
        if(key==="microphone"){
            askMicrophone();return
        }
        if(key==="radio"){
            if(nm.radio==="unavailable")return
            const want=nm.radio==="off"?"on":"off"
            confirmation={kind:"radio",want:want,message:want==="off"?qsTr("Выключить Wi-Fi и мобильную сеть? Соединение может прерваться. Ethernet и Bluetooth не изменятся."):qsTr("Включить Wi-Fi и мобильную сеть? Обе радиосвязи будут разрешены.")}
            expanded="radio";return
        }
        expanded=expanded===key?"":key
    }
    function askProfile(row){
        if(!nm.available||acting||!row||!validUuid(row.uuid)||!["vpn","wireguard","hotspot"].includes(row.kind))return
        const want=row.active?"down":"up"
        const msg=want==="up"?(row.kind==="hotspot"?qsTr("Включение точки доступа может отключить текущее Wi-Fi соединение. Продолжить?"):i18n("Подключить профиль «%1»?",row.name)):i18n("Отключить профиль «%1»?",row.name)
        confirmation={kind:"profile",profile:row.kind,uuid:row.uuid,want:want,message:msg}
    }
    function validToken(v){return typeof v==="string"&&/^[a-f0-9]{16}$/.test(v)}
    function askStorage(kind,row){
        if(!storage.available||acting||!row||!validToken(row.token)||!["open","unmount","eject"].includes(kind))return
        if(kind==="open"){
            if(!row.can_open)return
            if(row.mounted){send("--storage-action open "+row.token,"action");return}
        }else if(kind==="unmount"&&!row.can_unmount||kind==="eject"&&!row.can_eject)return
        const msg=kind==="open"?qsTr("Смонтировать и открыть выбранный съёмный раздел?"):kind==="unmount"?qsTr("Безопасно размонтировать выбранный раздел?"):qsTr("Извлечь размонтированное съёмное устройство?")
        confirmation={kind:"storage",operation:kind,token:row.token,message:msg}
    }
    function askMicrophone(){
        if(!mic.available||acting||!Number.isInteger(mic.id)||mic.id<0||mic.id>4294967295||!validToken(mic.token)||typeof mic.muted!=="boolean")return
        confirmation={kind:"mic",id:mic.id,token:mic.token,want:mic.muted?0:1,message:mic.muted?qsTr("Включить звук физического микрофона по умолчанию?"):qsTr("Заглушить физический микрофон по умолчанию?")}
        expanded="microphone"
    }
    function confirm(){
        if(!confirmation||acting)return
        const a=confirmation;confirmation=null;issue=""
        if(a.kind==="radio"&&["on","off"].includes(a.want))send("--quick-radio "+a.want,"action")
        else if(a.kind==="profile"&&["vpn","wireguard","hotspot"].includes(a.profile)&&validUuid(a.uuid)&&["up","down"].includes(a.want))send("--quick-profile "+a.profile+" "+a.uuid+" "+a.want,"action")
        else if(a.kind==="storage"&&validToken(a.token)&&["open","unmount","eject"].includes(a.operation))send("--storage-action "+a.operation+" "+a.token,"action")
        else if(a.kind==="mic"&&validToken(a.token)&&Number.isInteger(a.id)&&a.id>=0&&a.id<=4294967295&&[0,1].includes(a.want))send("--microphone-mute "+a.id+" "+a.token+" "+a.want,"action")
    }
    function selectLayout(row){
        if(!keyboard.available||acting||!row||!Number.isInteger(row.index)||row.index<0||row.index>=64||!/^[a-f0-9]{16}$/.test(row.token))return
        send("--quick-layout-set "+row.index+" "+row.token,"action")
    }
    function resetPending(){confirmation=null}
    Plasma5Support.DataSource {
        id:exec;engine:"executable";connectedSources:[]
        onNewData:(source,data)=>{
            const k=extras.inflight[source];if(k===undefined)return
            let m=Object.assign({},extras.inflight);delete m[source];extras.inflight=m;exec.disconnectSource(source)
            let v
            try{v=JSON.parse(String(data.stdout||""))}catch(e){v=null}
            if(k==="state"){
                extras.nm=v&&Array.isArray(v.profiles)?v:{available:false,partial:false,radio:"unavailable",profiles:[]}
            }else if(k==="storage"){
                extras.storage=v&&Array.isArray(v.devices)?v:{available:false,devices:[]}
                if(!extras.storage.available)extras.send("--removable","devices")
            }else if(k==="mic"){
                extras.mic=v&&typeof v.available==="boolean"?v:{available:false,muted:null}
            }else if(k==="devices"){
                extras.removable=v&&Array.isArray(v.devices)?v:{available:false,devices:[]}
            }else if(k==="keyboard"){
                extras.keyboard=v&&Array.isArray(v.layouts)?v:{available:false,current:null,layouts:[]}
            }else if(k==="night"){
                extras.night=v&&typeof v.available==="boolean"?v:{available:false}
            }else if(k==="nightCapability"){
                extras.nightActionAvailable=v?.available===true
            }else if(k==="nightAction"){
                extras.issue=v?.ok?i18n("Команда передана KWin; состояние обновляется."):i18n("Команда KWin недоступна. Откройте настройки.")
                extras.refresh()
            }else if(k==="action"){
                extras.issue=v?.ok?"":qsTr("Операция недоступна или её результат не подтверждён")
                extras.refresh()
            }
        }
    }
    Timer {interval:7000;running:extras.visible&&extras.pollingEnabled;repeat:true;triggeredOnStart:true;onTriggered:extras.refresh()}
    onPollingEnabledChanged:if(!pollingEnabled)resetPending()
    RowLayout{Layout.minimumWidth:0;
        Layout.fillWidth:true
        Text{Layout.minimumWidth:0;wrapMode:Text.WrapAtWordBoundaryOrAnywhere;font.family:colors.fontFamily;Layout.fillWidth:true;text:qsTr("Дополнительные плитки");font.bold:true;color:colors.fg}
        GlassButton{text:managing?qsTr("Готово"):qsTr("Настроить");checkable:true;checked:managing;accent:extras.accent;onClicked:{extras.managing=!extras.managing;extras.confirmation=null}}
    }
    ColumnLayout{Layout.minimumWidth:0;
        Layout.fillWidth:true;visible:extras.managing;spacing:2
        Repeater{
            model:extras.catalog
            RowLayout{Layout.minimumWidth:0;
                required property var modelData
                Layout.fillWidth:true
                SmoothCheckBox{text:modelData.label;checked:extras.order.includes(modelData.key);onToggled:extras.edit(modelData.key,checked);Layout.fillWidth:true}
                GlassButton{text:"↑";visible:extras.order.includes(modelData.key);enabled:extras.order.indexOf(modelData.key)>0;onClicked:extras.move(modelData.key,-1)}
                GlassButton{text:"↓";visible:extras.order.includes(modelData.key);enabled:extras.order.indexOf(modelData.key)<extras.order.length-1;onClicked:extras.move(modelData.key,1)}
            }
        }
        GlassButton{text:qsTr("По умолчанию");onClicked:extras.preferencesEdited(JSON.stringify(extras.catalog.map(c=>c.key)))}
    }
    GridLayout {Layout.minimumWidth:0;
        Layout.fillWidth:true;columns:2;columnSpacing:8;rowSpacing:7
        Repeater{
            model:extras.visibleTiles
            QuickTile{
                required property var modelData
                Layout.fillWidth:true;label:modelData.label;detail:extras.detail(modelData.key);iconSource:modelData.icon;accent:extras.accent
                active:extras.tileActive(modelData.key)
                toggleEnabled:!extras.acting&&(modelData.key!=="radio"||extras.nm.radio!=="unavailable")&&(modelData.key!=="microphone"||extras.mic.available)
                hasDetails:["vpn","hotspot","nightlight"].includes(modelData.key)
                onClicked:extras.activateTile(modelData.key)
                onDetails:extras.openNative(modelData.key==="nightlight"?"nightlight":"network")
            }
        }
    }
    ColumnLayout {
        Layout.fillWidth:true;visible:extras.expanded==="nightlight"
        Text{Layout.fillWidth:true;text:i18n("Ночной цвет: временная приостановка / возобновление системной командой KWin. Другие блокировки могут остаться активными.");color:colors.muted;wrapMode:Text.Wrap;font.pixelSize:colors.px(11)}
        GlassButton{Layout.fillWidth:true;visible:extras.nightActionAvailable;enabled:!extras.acting&&extras.night.available===true;text:i18n("Приостановить / возобновить");onClicked:extras.send("--quick-nightlight-toggle","nightAction")}
        GlassButton{Layout.fillWidth:true;enabled:!extras.acting;text:i18n("Настройки ночного цвета KDE");onClicked:extras.openNative("nightlight")}
    }
    Text{Layout.minimumWidth:0;font.family:colors.fontFamily;
        visible:extras.nm.partial;Layout.fillWidth:true;wrapMode:Text.WordWrap;font.pixelSize:colors.px(11);color:colors.muted
        text:qsTr("Часть профилей не успела обновиться")
    }
    ColumnLayout {Layout.minimumWidth:0;
        Layout.fillWidth:true;visible:["vpn","hotspot"].includes(extras.expanded);spacing:4
        Text{Layout.minimumWidth:0;font.family:colors.fontFamily;
            Layout.fillWidth:true;wrapMode:Text.WordWrap;color:colors.muted;font.pixelSize:colors.px(11)
            text:!extras.nm.available?qsTr("NetworkManager недоступен. Используйте настройки сети KDE."):extras.profileRows(extras.expanded).length===0?qsTr("Существующих профилей нет. Создание доступно в настройках KDE."):qsTr("Только уже сохранённые профили; ключи и пароли не читаются.")
        }
        Repeater {
            model:extras.profileRows(extras.expanded)
            RowLayout {Layout.minimumWidth:0;
                required property var modelData
                Layout.fillWidth:true
                ColumnLayout{Layout.minimumWidth:0;
                    Layout.fillWidth:true;spacing:1
                    AdaptiveText{Layout.minimumWidth:0;font.family:colors.fontFamily;text:modelData.name;textFormat:Text.PlainText;Layout.fillWidth:true;elide:Text.ElideRight;color:colors.fg;font.pixelSize:colors.px(12)}
                    Text{font.family:colors.fontFamily;text:(modelData.kind==="wireguard"?"WireGuard":modelData.kind==="vpn"?"VPN":qsTr("Точка доступа"))+" · "+(modelData.active?qsTr("Активен"):qsTr("Отключён"));color:colors.muted;font.pixelSize:colors.px(10)}
                }
                GlassButton{text:modelData.active?qsTr("Отключить"):qsTr("Подключить");enabled:!extras.acting;accent:extras.accent;onClicked:extras.askProfile(modelData)}
            }
        }
        GlassButton{text:qsTr("Настройки сети KDE");enabled:!extras.acting;onClicked:extras.openNative("network")}
    }
    ColumnLayout{Layout.minimumWidth:0;
        Layout.fillWidth:true;visible:extras.expanded==="devices";spacing:4
        Repeater{
            model:extras.storage.available?extras.storage.devices:extras.removable.devices
            ColumnLayout{Layout.minimumWidth:0;
                required property var modelData
                property var drive:modelData
                Layout.fillWidth:true;spacing:4
                RowLayout{Layout.minimumWidth:0;
                    Layout.fillWidth:true
                    AdaptiveText{Layout.minimumWidth:0;font.family:colors.fontFamily;text:drive.name+" · "+(Number.isFinite(drive.bytes)?(drive.bytes/1073741824).toFixed(1)+" ГБ":"—");textFormat:Text.PlainText;Layout.fillWidth:true;color:colors.fg;font.pixelSize:colors.px(12);elide:Text.ElideRight}
                    GlassButton{visible:extras.storage.available;text:qsTr("Извлечь");enabled:!extras.acting&&drive.can_eject===true;onClicked:extras.askStorage("eject",drive)}
                }
                Repeater{
                    model:drive.partitions||[]
                    RowLayout{Layout.minimumWidth:0;
                        required property var modelData
                        Layout.fillWidth:true
                        AdaptiveText{Layout.minimumWidth:0;font.family:colors.fontFamily;text:(modelData.label||qsTr("Раздел"))+" · "+(modelData.mounted?qsTr("Смонтирован"):qsTr("Не смонтирован"));textFormat:Text.PlainText;Layout.fillWidth:true;color:colors.muted;font.pixelSize:colors.px(11);elide:Text.ElideRight}
                        GlassButton{visible:extras.storage.available;text:qsTr("Открыть");enabled:modelData.can_open===true&&!extras.acting;onClicked:extras.askStorage("open",modelData)}
                        GlassButton{visible:extras.storage.available&&modelData.mounted;text:qsTr("Размонт.");enabled:modelData.can_unmount===true&&!extras.acting;onClicked:extras.askStorage("unmount",modelData)}
                    }
                }
                Text{Layout.minimumWidth:0;font.family:colors.fontFamily;visible:extras.storage.available&&!drive.can_eject;Layout.fillWidth:true;wrapMode:Text.WordWrap;font.pixelSize:colors.px(10);color:colors.muted;text:qsTr("Для извлечения размонтируйте разделы. Если кнопка недоступна, используйте штатный диспетчер устройств.")}
            }
        }
        Text{Layout.minimumWidth:0;font.family:colors.fontFamily;
            Layout.fillWidth:true;wrapMode:Text.WordWrap;color:colors.muted;font.pixelSize:colors.px(11)
            text:extras.storage.available?qsTr("Только съёмные, несистемные устройства. Принудительное извлечение и отключение соседних дисков не выполняются."):qsTr("UDisks недоступен. Используйте раздел «Устройства» Dolphin или штатный диспетчер KDE.")
        }
        GlassButton{text:qsTr("Открыть Dolphin");enabled:!extras.acting;onClicked:extras.openNative("devices")}
    }
    ColumnLayout{Layout.minimumWidth:0;
        Layout.fillWidth:true;visible:extras.expanded==="microphone"
        Text{Layout.minimumWidth:0;font.family:colors.fontFamily;Layout.fillWidth:true;wrapMode:Text.WordWrap;color:colors.muted;textFormat:Text.PlainText;font.pixelSize:colors.px(11);text:extras.mic.available?extras.mic.label+" · "+qsTr("Физический источник по умолчанию"):qsTr("Физический источник по умолчанию недоступен")}
    }
    ColumnLayout{Layout.minimumWidth:0;
        Layout.fillWidth:true;visible:extras.expanded==="keyboard";spacing:4
        Text{Layout.minimumWidth:0;font.family:colors.fontFamily;visible:!extras.keyboard.available;Layout.fillWidth:true;wrapMode:Text.WordWrap;color:colors.muted;font.pixelSize:colors.px(11);text:qsTr("API раскладки KDE недоступен")}
        Repeater{
            model:extras.keyboard.layouts||[]
            RowLayout{Layout.minimumWidth:0;
                required property var modelData
                Layout.fillWidth:true
                AdaptiveText{Layout.minimumWidth:0;font.family:colors.fontFamily;text:(modelData.long||modelData.display||modelData.short);textFormat:Text.PlainText;color:colors.fg;Layout.fillWidth:true;elide:Text.ElideRight;font.pixelSize:colors.px(12)}
                GlassButton{text:extras.keyboard.current===modelData.index?qsTr("Выбрано"):qsTr("Выбрать");checked:extras.keyboard.current===modelData.index;checkable:true;enabled:!extras.acting&&extras.keyboard.current!==modelData.index;accent:extras.accent;onClicked:extras.selectLayout(modelData)}
            }
        }
    }
    Rectangle {
        Layout.fillWidth:true;Layout.preferredHeight:confirmRow.implicitHeight+20;visible:!!extras.confirmation
        radius:12;color:colors.tile;border.width:1;border.color:extras.accent
        ColumnLayout {
            id:confirmRow;anchors.fill:parent;anchors.margins:10
            Text{Layout.minimumWidth:0;font.family:colors.fontFamily;text:extras.confirmation?.message||"";textFormat:Text.PlainText;Layout.fillWidth:true;wrapMode:Text.WordWrap;color:colors.fg;font.pixelSize:colors.px(12)}
            ActionFlow {Layout.minimumWidth:0;
                Layout.fillWidth:true
                
                ActionButton{text:qsTr("Отмена");onClicked:extras.resetPending()}
                ActionButton{text:qsTr("Подтвердить");accent:extras.accent;enabled:!extras.acting;onClicked:extras.confirm()}
            }
        }
    }
    Text{Layout.minimumWidth:0;font.family:colors.fontFamily;
        visible:!!extras.issue||extras.acting;Layout.fillWidth:true;wrapMode:Text.WordWrap;font.pixelSize:colors.px(11);color:colors.muted
        text:extras.acting?qsTr("Ожидание…"):extras.issue
    }
}
