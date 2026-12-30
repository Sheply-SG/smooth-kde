// SPDX-License-Identifier: GPL-3.0-only
// This local detail view never requests credentials or starts a scan.
// Only an explicit, confirmed selection can activate an existing Wi-Fi profile.
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasma5support as Plasma5Support
ColumnLayout{
    id:pane
    ThemePalette{id:colors}
    property string mode:""
    property string binary:""
    property bool pollingEnabled:true
    property var dataState:({available:false,enabled:null,profiles:[],nearby:[],devices:[]})
    property var confirmSelection:null
    property string issue:""
    property string pendingCommand:""
    property string pendingMode:""
    property string pendingKind:""
    property bool loaded:false
    readonly property bool busy:!!pendingCommand
    readonly property bool wifi:mode==="wifi"
    readonly property var profiles:(Array.isArray(dataState.profiles)?dataState.profiles:[]).filter(r=>r&&validUuid(r.uuid)&&typeof r.name==="string"&&typeof r.active==="boolean").slice(0,24)
    readonly property var nearby:(Array.isArray(dataState.nearby)?dataState.nearby:[]).filter(r=>r&&typeof r.name==="string"&&typeof r.security==="string"&&Number.isInteger(r.signal)&&r.signal>=0&&r.signal<=100&&typeof r.active==="boolean").slice(0,24)
    readonly property var devices:(Array.isArray(dataState.devices)?dataState.devices:[]).filter(r=>r&&typeof r.name==="string"&&(typeof r.connected==="boolean"||r.connected===null)).slice(0,12)
    signal closeRequested()
    signal nativeRequested(string which)
    spacing:6
    function validUuid(u){return typeof u==="string"&&/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(u)}
    function cleanLabel(s){return String(s||"").replace(/[\x00-\x1f\x7f\u202a-\u202e\u2066-\u2069]/g,"").slice(0,100)}
    function send(args,kind){
        if(!pollingEnabled||!visible||busy||!binary||!["wifi","bluetooth"].includes(mode))return false
        const cmd=binary+" "+args
        pendingMode=mode;pendingKind=kind;pendingCommand=cmd;engine.connectSource(cmd);return true
    }
    function refresh(){
        if(busy||!["wifi","bluetooth"].includes(mode))return
        confirmSelection=null;send("--connectivity-state "+mode,"state")
    }
    function resetMode(){
        if(pendingCommand)engine.disconnectSource(pendingCommand)
        pendingCommand="";pendingKind="";pendingMode="";confirmSelection=null;issue="";loaded=false
        dataState={available:false,enabled:null,profiles:[],nearby:[],devices:[]}
        Qt.callLater(()=>pane.refresh())
    }
    onModeChanged:resetMode()
    onVisibleChanged:if(!visible)confirmSelection=null
    Component.onDestruction:if(pendingCommand)engine.disconnectSource(pendingCommand)
    function ask(row){
        if(!wifi||!dataState.available||dataState.enabled!==true||busy||!row||!validUuid(row.uuid))return false
        const current=profiles.find(r=>r.uuid===row.uuid&&r.active===row.active)
        if(!current)return false
        const want=current.active?"down":"up"
        confirmSelection={uuid:current.uuid,active:current.active,want:want,name:cleanLabel(current.name)}
        return true
    }
    function confirm(){
        const c=confirmSelection;confirmSelection=null
        if(!c||!wifi||busy||!dataState.available||dataState.enabled!==true||!validUuid(c.uuid)||!["up","down"].includes(c.want))return false
        if(!profiles.some(r=>r.uuid===c.uuid&&r.active===c.active&&(r.active?"down":"up")===c.want))return false
        issue="";return send("--wifi-profile "+c.uuid+" "+c.want,"action")
    }
    function nativeSettings(){confirmSelection=null;if(!busy&&["wifi","bluetooth"].includes(mode))nativeRequested(mode)}
    Plasma5Support.DataSource{
        id:engine;engine:"executable";connectedSources:[]
        onNewData:(source,result)=>{
            engine.disconnectSource(source)
            if(source!==pane.pendingCommand)return
            const kind=pane.pendingKind,requested=pane.pendingMode
            pane.pendingCommand="";pane.pendingKind="";pane.pendingMode=""
            if(requested!==pane.mode)return
            let parsed={};try{if(result["exit code"]===0)parsed=JSON.parse(result.stdout)}catch(e){}
            if(kind==="state"){pane.dataState=parsed&&typeof parsed==="object"?parsed:{};pane.loaded=true}
            else if(kind==="action"){pane.issue=parsed?.ok===true?i18n("Состояние профиля подтверждено"):i18n("Не удалось подтвердить подключение. Проверьте сеть в настройках KDE.");pane.refresh()}
        }
    }
    RowLayout{
        Layout.fillWidth:true;Layout.minimumWidth:0
        Text{Layout.fillWidth:true;Layout.minimumWidth:0;text:pane.wifi?"Wi-Fi":"Bluetooth";font.family:colors.fontFamily;color:colors.fg;font.bold:true;font.pixelSize:colors.px(15);wrapMode:Text.WordWrap}
        GlassButton{text:i18n("Свернуть");onClicked:pane.closeRequested()}
    }
    ActionFlow{
        Layout.fillWidth:true
        ActionButton{text:pane.busy?i18n("Обновление…"):i18n("Обновить");enabled:!pane.busy;onClicked:pane.refresh()}
        ActionButton{text:pane.wifi?i18n("Настройки сети KDE"):i18n("Устройства Bluetooth KDE");enabled:!pane.busy;onClicked:pane.nativeSettings()}
    }
    Text{Layout.fillWidth:true;Layout.minimumWidth:0;font.family:colors.fontFamily;color:colors.muted;wrapMode:Text.WordWrap;font.pixelSize:colors.px(11)
        text:pane.wifi?i18n("Показаны сохранённые профили и сети из кэша NetworkManager. Для новой сети, пароля или удаления профиля откройте настройки KDE."):i18n("Показаны только сопряжённые устройства. Подключение, отключение и сопряжение выполняются в настройках Bluetooth KDE.")}
    Text{visible:!pane.loaded&&pane.busy;Layout.fillWidth:true;color:colors.muted;font.family:colors.fontFamily;text:i18n("Загрузка…")}
    Text{visible:pane.loaded&&!pane.dataState.available;Layout.fillWidth:true;Layout.minimumWidth:0;color:colors.muted;font.family:colors.fontFamily;wrapMode:Text.WordWrap;text:pane.wifi?i18n("NetworkManager недоступен"):i18n("Сведения Bluetooth недоступны")}
    Text{visible:pane.loaded&&pane.wifi&&pane.dataState.enabled===false;Layout.fillWidth:true;color:colors.muted;font.family:colors.fontFamily;text:i18n("Wi-Fi выключен")}
    Text{visible:pane.loaded&&pane.dataState.partial===true;Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WordWrap;color:colors.warningText;font.family:colors.fontFamily;text:i18n("Показаны не все данные. Откройте настройки KDE для полного списка.")}
    Text{visible:!!pane.issue;Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WordWrap;color:colors.fg;font.family:colors.fontFamily;text:pane.issue}
    Rectangle{
        visible:!!pane.confirmSelection;Layout.fillWidth:true;Layout.minimumWidth:0
        radius:12;color:colors.tile;border.width:1;border.color:colors.border
        implicitHeight:confirmBox.implicitHeight+16
        ColumnLayout{
            id:confirmBox;anchors.left:parent.left;anchors.right:parent.right;anchors.top:parent.top;anchors.margins:8
            Text{Layout.minimumWidth:0;Layout.fillWidth:true;font.family:colors.fontFamily;wrapMode:Text.WordWrap;color:colors.fg;text:pane.confirmSelection?.want==="up"?i18n("Подключить профиль «%1»?",pane.confirmSelection?.name??""):i18n("Отключить профиль «%1»?",pane.confirmSelection?.name??"");textFormat:Text.PlainText}
            Text{Layout.minimumWidth:0;Layout.fillWidth:true;font.family:colors.fontFamily;wrapMode:Text.WordWrap;color:colors.warningText;text:i18n("Текущее сетевое соединение может прерваться. NetworkManager управляет остальными сохранёнными профилями.");font.pixelSize:colors.px(11)}
            ActionFlow{ActionButton{text:i18n("Отмена");onClicked:pane.confirmSelection=null} ActionButton{text:i18n("Подтвердить");onClicked:pane.confirm()}}
        }
    }
    ColumnLayout{
        visible:pane.wifi&&pane.loaded&&pane.dataState.available;Layout.fillWidth:true;Layout.minimumWidth:0;spacing:4
        Text{Layout.fillWidth:true;font.family:colors.fontFamily;text:i18n("Сохранённые сети Wi-Fi");color:colors.fg;font.bold:true}
        Text{visible:pane.profiles.length===0;Layout.fillWidth:true;wrapMode:Text.WordWrap;color:colors.muted;font.family:colors.fontFamily;text:i18n("Нет сохранённых профилей Wi-Fi")}
        Repeater{
            model:pane.profiles
            Rectangle{
                required property var modelData
                Layout.fillWidth:true;Layout.minimumWidth:0;implicitHeight:profileBox.implicitHeight+12;radius:12;color:colors.tile
                ColumnLayout{
                    id:profileBox;anchors.left:parent.left;anchors.right:parent.right;anchors.top:parent.top;anchors.margins:6;spacing:3
                    RowLayout{Layout.fillWidth:true;Layout.minimumWidth:0
                        Kirigami.Icon{source:"network-wireless";isMask:true;color:colors.fg;Layout.preferredWidth:20;Layout.preferredHeight:20}
                        ColumnLayout{Layout.fillWidth:true;Layout.minimumWidth:0;spacing:1
                            AdaptiveText{Layout.fillWidth:true;Layout.minimumWidth:0;text:pane.cleanLabel(modelData.name);font.family:colors.fontFamily;color:colors.fg;elide:Text.ElideRight;font.bold:modelData.active}
                            Text{Layout.fillWidth:true;text:modelData.active?i18n("Подключено"):i18n("Сохранено");color:colors.muted;font.family:colors.fontFamily;font.pixelSize:colors.px(11)}
                        }
                    }
                    ActionFlow{ActionButton{text:modelData.active?i18n("Отключить"):i18n("Подключить");enabled:!pane.busy&&pane.dataState.enabled===true;onClicked:pane.ask(modelData)}}
                }
            }
        }
        Text{Layout.fillWidth:true;font.family:colors.fontFamily;text:i18n("Ближайшие сети (кэш)");color:colors.fg;font.bold:true}
        Text{visible:pane.dataState.nearby_available!==true||pane.nearby.length===0;Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WordWrap;color:colors.muted;font.family:colors.fontFamily;text:i18n("Нет доступного списка в кэше. Выполните поиск сетей в KDE.")}
        Repeater{
            model:pane.nearby
            Rectangle{
                required property var modelData;Layout.fillWidth:true;Layout.minimumWidth:0;implicitHeight:apBox.implicitHeight+12;radius:12;color:colors.tile
                RowLayout{
                    id:apBox;anchors.left:parent.left;anchors.right:parent.right;anchors.top:parent.top;anchors.margins:6
                    Kirigami.Icon{source:"network-wireless";isMask:true;color:colors.fg;Layout.preferredWidth:20;Layout.preferredHeight:20}
                    ColumnLayout{
                        Layout.fillWidth:true;Layout.minimumWidth:0;spacing:1
                        AdaptiveText{Layout.fillWidth:true;Layout.minimumWidth:0;text:pane.cleanLabel(modelData.name);font.family:colors.fontFamily;color:colors.fg;elide:Text.ElideRight;font.bold:modelData.active}
                        Text{Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WordWrap;text:(modelData.active?i18n("Подключено")+" · ":"")+(modelData.security==="--"?i18n("Открытая сеть"):modelData.security?pane.cleanLabel(modelData.security):i18n("Защита неизвестна"));textFormat:Text.PlainText;color:colors.muted;font.family:colors.fontFamily;font.pixelSize:colors.px(11)}
                    }
                    Text{text:modelData.signal+"%";font.family:colors.fontFamily;color:colors.fg;font.bold:true}
                }
            }
        }
    }
    ColumnLayout{
        visible:!pane.wifi&&pane.loaded&&pane.dataState.available;Layout.fillWidth:true;Layout.minimumWidth:0;spacing:4
        Text{visible:pane.devices.length===0;Layout.fillWidth:true;wrapMode:Text.WordWrap;color:colors.muted;font.family:colors.fontFamily;text:i18n("Нет сопряжённых устройств")}
        Repeater{
            model:pane.devices
            Rectangle{
                required property var modelData;Layout.fillWidth:true;Layout.minimumWidth:0;implicitHeight:btBox.implicitHeight+12;radius:12;color:colors.tile
                RowLayout{
                    id:btBox;anchors.left:parent.left;anchors.right:parent.right;anchors.top:parent.top;anchors.margins:6
                    ColumnLayout{Layout.fillWidth:true;Layout.minimumWidth:0;spacing:1
                        AdaptiveText{Layout.fillWidth:true;Layout.minimumWidth:0;text:pane.cleanLabel(modelData.name);font.family:colors.fontFamily;color:colors.fg;elide:Text.ElideRight;font.bold:modelData.connected===true}
                        Text{Layout.fillWidth:true;text:modelData.connected===true?i18n("Подключено"):modelData.connected===false?i18n("Сопряжено"):i18n("Состояние неизвестно");color:colors.muted;font.family:colors.fontFamily;font.pixelSize:colors.px(11)}
                    }
                    Text{visible:modelData.connected===true&&Number.isInteger(modelData.battery)&&modelData.battery>=0&&modelData.battery<=100;text:visible?modelData.battery+"%":"";font.family:colors.fontFamily;color:colors.fg;font.bold:true}
                }
            }
        }
    }
}
