// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasma5support as Plasma5Support

// Standalone popup contents. Parent may provide its already shell-quoted backend path.
// No writes on rendering, timer ticks or refreshing models.
ColumnLayout {
    id: panel
    ThemePalette{id:colors}
    property color accent:"#a88bff"
    property string binary: {
        const path = decodeURIComponent(Qt.resolvedUrl("../bin/smooth-kde-core").toString().replace(/^file:\/\//, ""))
        return "'" + path.replace(/'/g, "'\\''") + "'"
    }
    property var audio: ({ available:false, outputs:[], streams:[] })
    property string issue: ""
    property bool busy: false
    property int dragging: 0
    property int refreshMs: 3000
    spacing: Kirigami.Units.smallSpacing

    function validId(v) { return /^[0-9]{1,10}$/.test(String(v)) && Number(v) <= 4294967295 }
    function validToken(v) { return /^[0-9a-f]{16}$/.test(String(v)) }
    function refresh() {
        if (!visible || busy || dragging > 0) return
        busy = true
        exec.connectSource(binary + " --audio")
    }
    function action(kind, stream, value) {
        if (busy) return
        let args = []
        if (kind === "default") {
            if (!stream || !validId(stream.id) || !validToken(stream.token)) return
            args = ["default", stream.id, stream.token]
        } else {
            if (!stream || !validId(stream.id) || !validToken(stream.token)) return
            if (kind === "volume") {
                const v = Math.round(Number(value))
                if (!Number.isFinite(v) || v < 0 || v > 100) return
                args = ["volume", stream.id, stream.token, v]
            } else if (kind === "mute") {
                args = ["mute", stream.id, stream.token, value ? 1 : 0]
            } else if (kind === "move") {
                if (!value || !validId(value.id) || !validToken(value.token)) return
                args = ["move", stream.id, stream.token, value.id, value.token]
            } else return
        }
        busy = true
        exec.connectSource(binary + " --audio-action " + args.join(" "))
    }
    function findOutput(id) {
        for (let i=0; i<audio.outputs.length; ++i) if (audio.outputs[i].id === id) return i
        return -1
    }
    Plasma5Support.DataSource {
        id: exec
        engine: "executable"
        connectedSources: []
        onNewData: function(sourceName, data) {
            exec.disconnectSource(sourceName)
            panel.busy = false
            if (sourceName.indexOf(" --audio-action ") >= 0) {
                panel.issue = data["exit code"] === 0 ? "" : i18n("Не удалось изменить звук; обновите список")
                panel.refresh()
                return
            }
            if (data["exit code"] !== 0) {
                panel.audio = ({available:false,outputs:[],streams:[]})
                panel.issue = i18n("Аудиосервис недоступен")
                return
            }
            try {
                const next = JSON.parse(data["stdout"])
                if (!next || !Array.isArray(next.outputs) || !Array.isArray(next.streams)) throw Error("invalid")
                panel.audio = next
            } catch (_) {
                panel.audio = ({available:false,outputs:[],streams:[]})
                panel.issue = i18n("Некорректный ответ аудиосервиса")
            }
        }
    }
    Timer { interval:Math.max(2000,panel.refreshMs); running:panel.visible; repeat:true; triggeredOnStart:true; onTriggered:panel.refresh() }
    onVisibleChanged: if (visible) refresh()
    RowLayout {Layout.minimumWidth:0;
        Layout.fillWidth:true
        QQC2.Label {font.family:colors.fontFamily; color:colors.fg; text:i18n("Звук"); font.bold:true; Layout.fillWidth:true }
        QQC2.ToolButton { icon.name:"view-refresh"; text:i18n("Обновить"); enabled:!panel.busy; onClicked:panel.refresh(); QQC2.ToolTip.visible:hovered; QQC2.ToolTip.text:text }
    }
    QQC2.Label {font.family:colors.fontFamily; color:colors.fg; visible:!panel.audio.available; text:i18n("Локальный аудиосервис недоступен"); wrapMode:Text.WordWrap; Layout.fillWidth:true }
    QQC2.Label {font.family:colors.fontFamily; color:colors.fg; visible:panel.issue.length>0; text:panel.issue; wrapMode:Text.WordWrap; Layout.fillWidth:true }
    QQC2.Label {font.family:colors.fontFamily; color:colors.fg; visible:panel.audio.available; text:i18n("Выход звука"); font.bold:true }
    Repeater {
        model:panel.audio.outputs
        delegate:RowLayout {Layout.minimumWidth:0;
            required property var modelData
            Layout.fillWidth:true
            Kirigami.Icon { source:"audio-card"; implicitWidth:20; implicitHeight:20 }
            QQC2.Label {font.family:colors.fontFamily; color:colors.fg; text:modelData.label; elide:Text.ElideRight; Layout.fillWidth:true; Accessible.name:text }
            QQC2.Label {font.family:colors.fontFamily; color:colors.fg; text:modelData.volume === null ? "—" : Math.round(modelData.volume) + "%" }
            GlassButton { accent:panel.accent;
                text:modelData.default ? i18n("Основной") : i18n("Выбрать")
                enabled:!panel.busy && !modelData.default
                onClicked:panel.action("default",modelData,null)
            }
        }
    }
    Rectangle { Layout.fillWidth:true; Layout.preferredHeight:1; color:colors.border; visible:panel.audio.available }
    QQC2.Label {font.family:colors.fontFamily; color:colors.fg; visible:panel.audio.available; text:i18n("Приложения"); font.bold:true }
    QQC2.Label {font.family:colors.fontFamily; color:colors.fg; visible:panel.audio.available && panel.audio.streams.length===0; text:i18n("Нет активных аудиопотоков"); Layout.fillWidth:true }
    QQC2.ScrollView {
        Layout.fillWidth:true
        Layout.fillHeight:true
        Layout.preferredHeight:Math.min(360, rows.implicitHeight)
        visible:panel.audio.available && panel.audio.streams.length>0
        clip:true
        ColumnLayout {
            id:rows
            width:parent.width
            Repeater {
                model:panel.audio.streams
                delegate:ColumnLayout {Layout.minimumWidth:0;
                    id:streamRow
                    required property var modelData
                    property bool changed:false
                    Layout.fillWidth:true
                    RowLayout {Layout.minimumWidth:0;
                        Layout.fillWidth:true
                        QQC2.Label {font.family:colors.fontFamily; color:colors.fg; text:modelData.label; elide:Text.ElideRight; Layout.fillWidth:true; font.bold:true }
                        QQC2.ToolButton {
                            icon.name:modelData.muted ? "audio-volume-muted" : "audio-volume-high"
                            text:modelData.muted ? i18n("Включить звук") : i18n("Выключить звук")
                            enabled:!panel.busy && modelData.muted !== null
                            onClicked:panel.action("mute",modelData,!modelData.muted)
                            QQC2.ToolTip.visible:hovered
                            QQC2.ToolTip.text:text
                        }
                    }
                    RowLayout {Layout.minimumWidth:0;
                        Layout.fillWidth:true
                        GlassSlider { accent:panel.accent;
                            id:vol
                            Layout.fillWidth:true
                            from:0; to:100; stepSize:1
                            enabled:modelData.volume !== null && !panel.busy
                            value:modelData.volume === null ? 0 : Math.min(100,modelData.volume)
                            Accessible.name:i18n("Громкость приложения")
                            onMoved: {
                                streamRow.changed=true
                                if (!pressed) {panel.action("volume",modelData,value);streamRow.changed=false}
                            }
                            onPressedChanged: {
                                if (pressed) {panel.dragging++;streamRow.changed=false}
                                else {
                                    panel.dragging=Math.max(0,panel.dragging-1)
                                    if (streamRow.changed) panel.action("volume",modelData,value)
                                    streamRow.changed=false
                                }
                            }
                        }
                        QQC2.Label {font.family:colors.fontFamily; color:colors.fg; text:modelData.volume===null?"—":Math.round(vol.pressed?vol.value:modelData.volume)+"%" }
                    }
                    SmoothComboBox {
                        Layout.fillWidth:true
                        model:panel.audio.outputs
                        textRole:"label"
                        currentIndex:panel.findOutput(modelData.sink)
                        enabled:!panel.busy && model.length>1
                        Accessible.name:i18n("Выход приложения")
                        onActivated:function(index) { if (index>=0 && index<panel.audio.outputs.length && panel.audio.outputs[index].id!==modelData.sink) panel.action("move",modelData,panel.audio.outputs[index]) }
                    }
                    Rectangle { Layout.fillWidth:true; Layout.preferredHeight:1; color:colors.border }
                }
            }
        }
    }
}
