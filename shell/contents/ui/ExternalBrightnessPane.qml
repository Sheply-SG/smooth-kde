// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.plasma.plasma5support as Plasma5Support
ColumnLayout {
    id:root
    property color accent:colors.accentColor
    property bool pollingEnabled:true
    property var info:({available:false,displays:[]})
    property string issue:""
    property string selected:""
    property int desired:50
    property int original:50
    property string pending:""
    property string binary:{const p=decodeURIComponent(Qt.resolvedUrl("../bin/smooth-kde-core").toString().replace(/^file:\/\//,""));return "'"+p.replace(/'/g,"'\\''")+"'"} 
    ThemePalette{id:colors}
    readonly property var displays:info.available&&Array.isArray(info.displays)?info.displays.filter(d=>d&&typeof d.token==="string"&&/^[a-f0-9]{16}$/.test(d.token)&&typeof d.connector==="string"&&Number.isInteger(d.percent)&&d.percent>=0&&d.percent<=100):[]
    readonly property var chosen:displays.find(d=>d.token===selected)
    function send(args) {
        if(pending.length)return
        pending=binary+" "+args;exec.connectSource(pending)
    }
    function refresh(){if(pollingEnabled&&visible)send("--external-brightness")}
    function applyChoice(){
        if(!chosen||pending.length||!/^[a-f0-9]{16}$/.test(selected)||desired<5||desired>100||!Number.isInteger(desired))return
        issue="";send("--external-brightness-set "+selected+" "+desired)
    }
    function select(row){if(!row){selected="";return}selected=row.token;original=row.percent;desired=Math.max(5,row.percent)}
    Plasma5Support.DataSource {
        id:exec;engine:"executable";connectedSources:[]
        onNewData:(source,data)=>{
            if(source!==root.pending)return
            exec.disconnectSource(source);root.pending=""
            let result=null;try{result=JSON.parse(data.stdout)}catch(e){}
            if(source.endsWith("--external-brightness")) {
                root.info=result||{available:false,displays:[]}
                if(root.chosen){if(root.original!==root.chosen.percent||root.desired===root.original)root.select(root.chosen)}
                else root.select(root.displays[0])
            } else {
                root.issue=result&&result.ok?i18n("Команда выполнена. Проверяем состояние."):i18n("KDE отклонил изменение или дисплей отключён.")
                root.refresh()
            }
        }
    }
    Timer{interval:10000;running:root.pollingEnabled&&root.visible;repeat:true;triggeredOnStart:true;onTriggered:root.refresh()}
    Text{Layout.fillWidth:true;text:i18n("Яркость внешних дисплеев");font.family:colors.fontFamily;font.pixelSize:colors.px(13);font.bold:true;color:colors.fg;wrapMode:Text.Wrap}
    Text{Layout.fillWidth:true;text:root.displays.length?i18n("Изменение применяется только к выбранному дисплею после нажатия кнопки."):i18n("Внешние дисплеи с подтверждённым управлением яркостью KDE не обнаружены.");font.family:colors.fontFamily;font.pixelSize:colors.px(11);color:colors.muted;wrapMode:Text.Wrap}
    Repeater {
        model:root.displays
        delegate:SmoothCheckBox {
            required property var modelData
            text:modelData.connector+" · "+modelData.percent+"%"
            checked:root.selected===modelData.token
            onClicked:root.select(modelData)
        }
    }
    RowLayout{
        Layout.fillWidth:true;visible:!!root.chosen
        GlassSlider{Layout.fillWidth:true;from:5;to:100;stepSize:1;value:root.desired;accent:root.accent;onMoved:root.desired=Math.round(value)}
        Text{text:root.desired+"%";color:colors.fg;font.family:colors.fontFamily;font.pixelSize:colors.px(12)}
    }
    GlassButton {
        Layout.fillWidth:true;text:i18n("Применить к выбранному дисплею");visible:!!root.chosen
        enabled:!!root.chosen&&!root.pending.length&&root.desired!==root.original
        onClicked:root.applyChoice()
    }
    Text{Layout.fillWidth:true;visible:root.issue.length>0;text:root.issue;color:colors.muted;font.family:colors.fontFamily;font.pixelSize:colors.px(11);wrapMode:Text.Wrap}
    GlassButton{Layout.fillWidth:true;text:i18n("Настройки дисплеев KDE");enabled:!root.pending.length;onClicked:root.send("--external-brightness-settings")}
}
