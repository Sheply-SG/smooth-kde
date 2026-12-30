// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasmoid
import org.kde.plasma.plasma5support as Plasma5Support

PlasmoidItem {
    id: root
    preferredRepresentation: compactRepresentation
    readonly property bool mediaMode: Plasmoid.configuration.islandType === 1
    readonly property color accent: /^#[0-9a-fA-F]{6}$/.test(Plasmoid.configuration.tint) ? Plasmoid.configuration.tint : "#a88bff"
    readonly property real alphaGlass: Math.max(0.2, Math.min(0.95, Plasmoid.configuration.glassOpacity / 100))
    readonly property bool animate: Plasmoid.configuration.animate
    property var metrics: ({cpu:null,ram:null,rx_bytes_sec:null,tx_bytes_sec:null,battery:null,gpu:null,temp:null})
    property var media: ({available:false,playing:false,title:"",artist:""})
    property string issue: ""
    property bool sampling: false
    property var history: []
    readonly property string binary: {
        const path = decodeURIComponent(Qt.resolvedUrl("../bin/smooth-kde-core").toString().replace(/^file:\/\//, ""))
        return "'" + path.replace(/'/g, "'\\''") + "'"
    }
    function pct(n) { return n === null || n === undefined ? "—" : Math.round(n) + "%" }
    function rate(n) {
        if (n === null || n === undefined) return "—"
        if (n >= 1048576) return (n/1048576).toFixed(1) + " МБ/с"
        return Math.round(n/1024) + " КБ/с"
    }
    function update() {
        if (sampling) return
        sampling = true
        executor.connectSource(binary + (mediaMode ? " --media" : " --metrics"))
    }
    function mediaAction(action) {
        if (!media.available || ["play-pause","next","previous"].indexOf(action) < 0) return
        executor.connectSource(binary + " --media-action " + action)
    }
    Plasma5Support.DataSource {
        id: executor
        engine: "executable"
        connectedSources: []
        onNewData: function(sourceName, data) {
            executor.disconnectSource(sourceName)
            if (sourceName.indexOf(" --media-action ") !== -1) {
                if (data["exit code"] !== 0) root.issue = i18n("Нет доступного плеера")
                return
            }
            root.sampling = false
            if (data["exit code"] !== 0) { root.issue = i18n("Ядро не отвечает"); return }
            try {
                const state = JSON.parse(data["stdout"])
                if (sourceName.endsWith(" --media")) root.media = state
                else {
                    root.metrics = state
                    if (state.cpu !== null) root.history = root.history.concat([state.cpu]).slice(-24)
                }
                root.issue = ""
            } catch (error) { root.issue = i18n("Некорректный ответ ядра") }
        }
    }
    Timer { interval:Math.max(2000,Plasmoid.configuration.refreshSeconds*1000); running:root.visible; repeat:true; triggeredOnStart:true; onTriggered:root.update() }
    onMediaModeChanged: update()
    compactRepresentation: Item {
        Layout.minimumWidth: root.mediaMode ? 150 : 190
        Layout.preferredWidth: root.mediaMode ? 236 : 218
        Layout.preferredHeight: 40
        Accessible.name: root.mediaMode ? i18n("Музыка") : i18n("Мониторинг системы")
        Accessible.role: Accessible.Button
        activeFocusOnTab:true
        Keys.onReturnPressed:root.expanded = !root.expanded
        Keys.onSpacePressed:root.expanded = !root.expanded
        Rectangle {
            id: capsule
            anchors.centerIn:parent; width:Math.max(1,parent.width-4); height:Math.max(1,Math.min(parent.height-4,44)); radius:height/2
            gradient:Gradient {
                GradientStop { position:0; color:Qt.rgba(0.23,0.19,0.32,root.alphaGlass) }
                GradientStop { position:1; color:Qt.rgba(0.08,0.07,0.14,root.alphaGlass) }
            }
            border.width:1
            border.color: pointer.containsMouse ? Qt.rgba(root.accent.r,root.accent.g,root.accent.b,0.8) : "#45ffffff"
            Behavior on border.color { enabled:root.animate; ColorAnimation { duration:180 } }
            RowLayout {
                anchors.fill:parent; anchors.leftMargin:12; anchors.rightMargin:12; spacing:9
                visible: !root.mediaMode
                MetricBar { label:"CPU"; value:root.metrics.cpu; accent:root.accent; animated:root.animate; Layout.fillWidth:true; Layout.preferredHeight:30 }
                Rectangle { Layout.preferredWidth:1; Layout.preferredHeight:22; color:"#33ffffff" }
                MetricBar { label:"RAM"; value:root.metrics.ram; accent:"#75d9e3"; animated:root.animate; Layout.fillWidth:true; Layout.preferredHeight:30 }
            }
            RowLayout {
                anchors.fill:parent; anchors.leftMargin:11; anchors.rightMargin:11; spacing:10
                visible: root.mediaMode
                Kirigami.Icon { source: "audio-x-generic"; Layout.preferredWidth:24; Layout.preferredHeight:24; color:root.accent }
                ColumnLayout {
                    spacing:0; Layout.fillWidth:true
                    Text { text:root.media.available ? root.media.title : i18n("Нет музыки"); color:"white"; font.pixelSize:12; font.bold:true; Layout.fillWidth:true; elide:Text.ElideRight; maximumLineCount:1 }
                    Text { text:root.media.available ? (root.media.artist || (root.media.playing ? i18n("Воспроизведение") : i18n("Пауза"))) : i18n("Медиаплеер"); color:"#c2b9d1"; font.pixelSize:10; Layout.fillWidth:true; elide:Text.ElideRight }
                }
                Row { spacing:2; visible:root.media.playing
                    Repeater { model:5; Rectangle { width:3; height:[8,17,12,20,9][index]; radius:1.5; color:root.accent; anchors.verticalCenter:parent.verticalCenter } }
                }
            }
            MouseArea { id:pointer; anchors.fill:parent; hoverEnabled:true; cursorShape:Qt.PointingHandCursor; onClicked:root.expanded = !root.expanded }
        }
    }
    fullRepresentation: Item {
        Layout.minimumWidth: 340; Layout.minimumHeight: root.mediaMode ? 185 : 280
        Layout.preferredWidth: 370; Layout.preferredHeight: root.mediaMode ? 200 : 310
        Rectangle { anchors.fill:parent; anchors.margins:7; radius:18; color:"#dd171322"; border.color:"#38ffffff" }
        ColumnLayout {
            anchors.fill:parent; anchors.margins:20; spacing:12
            Text { text:root.mediaMode ? i18n("Сейчас играет") : i18n("Состояние системы"); font.pixelSize:20; font.bold:true; color:"white" }
            Text { visible:root.issue.length>0; text:root.issue; color:"#ffb5a3"; Layout.fillWidth:true; wrapMode:Text.WordWrap }
            ColumnLayout {
                visible:!root.mediaMode; Layout.fillWidth:true; Layout.fillHeight:true; spacing:9
                RowLayout {
                    Layout.fillWidth:true
                    MetricBar { label:i18n("Процессор"); value:root.metrics.cpu; accent:root.accent; animated:root.animate; Layout.fillWidth:true; Layout.preferredHeight:34 }
                    MetricBar { label:i18n("Память"); value:root.metrics.ram; accent:"#75d9e3"; animated:root.animate; Layout.fillWidth:true; Layout.preferredHeight:34 }
                }
                Rectangle {
                    Layout.fillWidth:true; Layout.preferredHeight:53; radius:10; color:"#25ffffff"
                    Row {
                        anchors.fill:parent; anchors.margins:7; spacing:3
                        Repeater {
                            model:root.history
                            Rectangle { required property real modelData; width:Math.max(2,(parent.width-23*3)/24); height:Math.max(2,(parent.height-1)*Math.min(1,Math.max(0,modelData/100))); anchors.bottom:parent.bottom; radius:2; color:root.accent }
                        }
                    }
                }
                Text { text:i18n("ОЗУ: %1 / %2 ГБ",root.metrics.ram_used_gib ?? "—",root.metrics.ram_total_gib ?? "—"); color:"#eee8f5" }
                Text { text:"↓ " + root.rate(root.metrics.rx_bytes_sec) + "    ↑ " + root.rate(root.metrics.tx_bytes_sec); color:"#eee8f5" }
                Text { text:i18n("GPU: %1   Батарея: %2",root.pct(root.metrics.gpu),root.pct(root.metrics.battery)); color:"#eee8f5" }
                Text { text:i18n("Температура CPU: %1",root.metrics.temp === null || root.metrics.temp === undefined ? "—" : root.metrics.temp.toFixed(1)+" °C"); color:"#eee8f5" }
            }
            ColumnLayout {
                visible:root.mediaMode; Layout.fillWidth:true; Layout.fillHeight:true
                Text { text:root.media.available ? root.media.title : i18n("Запусти любой MPRIS-плеер"); font.pixelSize:17; color:"white"; Layout.fillWidth:true; elide:Text.ElideRight }
                Text { text:root.media.artist; color:"#c2b9d1"; Layout.fillWidth:true; elide:Text.ElideRight }
                RowLayout {
                    Layout.alignment:Qt.AlignHCenter; spacing:12
                    QQC2.ToolButton { icon.name:"media-skip-backward"; enabled:root.media.available; onClicked:root.mediaAction("previous"); Accessible.name:i18n("Предыдущий") }
                    QQC2.ToolButton { icon.name:root.media.playing?"media-playback-pause":"media-playback-start"; enabled:root.media.available; onClicked:root.mediaAction("play-pause"); Accessible.name:i18n("Воспроизвести или поставить на паузу") }
                    QQC2.ToolButton { icon.name:"media-skip-forward"; enabled:root.media.available; onClicked:root.mediaAction("next"); Accessible.name:i18n("Следующий") }
                }
            }
        }
    }
}
