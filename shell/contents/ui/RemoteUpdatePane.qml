// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasma5support as Plasma5Support

// Explicit manual network check and separately confirmed package preparation.
// Never applies a release or displays raw remote errors. Scheduled check is separately opt-in.
ColumnLayout {
    id: pane
    ThemePalette { id: colors }
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    spacing: Kirigami.Units.smallSpacing
    property var info: ({ available:false })
    property string issue: ""
    property bool busy: false
    property bool checkedOnce: false
    property bool autoCheck: false
    property bool confirming: false
    property string activeCommand: ""
    readonly property string commandBase: {
        const path=decodeURIComponent(Qt.resolvedUrl("../tools/local-update.py").toString().replace(/^file:\/\//,""))
        return "/usr/bin/python3 '" + path.replace(/'/g,"'\\''") + "'"
    }
    function validVersion(v) { return /^(0|[1-9][0-9]{0,5})\.(0|[1-9][0-9]{0,5})\.(0|[1-9][0-9]{0,5})$/.test(String(v)) }
    function validSha(v) { return /^[0-9a-f]{64}$/.test(String(v)) }
    function validSize(v) { return Number.isInteger(v) && v>0 && v<=67108864 }
    function validToken(v) { return /^release-(0|[1-9][0-9]{0,5})\.(0|[1-9][0-9]{0,5})\.(0|[1-9][0-9]{0,5})-[0-9a-f]{64}$/.test(String(v)) }
    readonly property bool candidate:info.available===true && info.update_available===true &&
        info.signature_verified===true && info.package_downloaded===false &&
        validVersion(info.release_version) && validSha(info.release_sha256) && validSize(info.package_size)
    function check() {
        if(busy) return
        confirming=false; issue=""; busy=true
        activeCommand=commandBase+" check-remote-config"
        remoteExec.connectSource(activeCommand)
    }
    function download() {
        if(busy || !confirming || !candidate) return
        confirming=false; issue=""; busy=true
        // Only validated numeric version and hex SHA enter command line.
        activeCommand=commandBase+" prepare-remote-config --confirm-download --expect-version "+
            info.release_version+" --expect-sha256 "+info.release_sha256
        remoteExec.connectSource(activeCommand)
    }
    Timer {
        interval:21600000
        running:pane.autoCheck
        repeat:true
        triggeredOnStart:false
        onTriggered:if(!pane.busy&&!pane.confirming&&pane.info.package_downloaded!==true)pane.check()
    }
    Plasma5Support.DataSource {
        id: remoteExec
        engine: "executable"
        connectedSources: []
        onNewData: function(source,data) {
            remoteExec.disconnectSource(source)
            if(source!==pane.activeCommand) return
            pane.activeCommand="";pane.busy=false;pane.checkedOnce=true
            try {
                const v=JSON.parse(data.stdout)
                if(v.available===true && v.signature_verified===true && pane.validVersion(v.release_version) &&
                    (v.installed_version===null || pane.validVersion(v.installed_version))) {
                    if(v.package_downloaded===true && !(v.checksum_verified===true && v.applied===false && pane.validToken(v.inbox_release))) throw Error("invalid result")
                    pane.info=v
                } else {
                    pane.info={available:false}
                    pane.issue=v.reason==="remote_not_configured_or_disabled" ? i18n("Удалённый источник обновлений не настроен или выключен.") :
                        v.reason==="candidate_changed_recheck" ? i18n("Релиз изменился. Проверьте обновления заново.") :
                        i18n("Не удалось проверить подписанный релиз.")
                }
            } catch (_) {
                pane.info={available:false};pane.issue=i18n("Не удалось проверить подписанный релиз.")
            }
        }
    }
    RowLayout {
        Layout.fillWidth:true;Layout.minimumWidth:0
        Text {
            Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WrapAtWordBoundaryOrAnywhere
            font.family:colors.fontFamily;color:colors.fg;font.bold:true
            text:i18n("Подписанные обновления Smooth")
        }
        GlassButton { text:i18n("Проверить");enabled:!pane.busy;onClicked:pane.check() }
    }
    Text {
        Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WordWrap;font.family:colors.fontFamily;color:colors.muted
        text:i18n("HTTPS и доверенный открытый ключ из update.json. Автоматической загрузки и установки нет.")
    }
    Text {
        visible:pane.busy;Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WordWrap;font.family:colors.fontFamily;color:colors.muted
        text:i18n("Проверка или загрузка подписанного релиза…")
    }
    Text {
        visible:!pane.busy&&pane.issue.length>0;Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WordWrap;font.family:colors.fontFamily;color:colors.muted
        text:pane.issue
    }
    Text {
        visible:!pane.busy&&pane.info.available===true;Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WordWrap;font.family:colors.fontFamily;color:colors.fg
        text:i18n("Установлено %1 · релиз %2",pane.info.installed_version??"—",pane.info.release_version??"—")
    }
    Text {
        visible:!pane.busy&&pane.candidate;Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WordWrap;font.family:colors.fontFamily;color:colors.muted
        text:i18n("Подпись Ed25519 проверена. Пакет ещё не загружен.")
    }
    GlassButton {
        visible:!pane.busy&&pane.candidate&&!pane.confirming;Layout.fillWidth:true
        text:i18n("Подготовить обновление");onClicked:pane.confirming=true
    }
    Text {
        visible:pane.confirming&&pane.candidate;Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WordWrap;font.family:colors.fontFamily;color:colors.fg
        text:i18n("Загрузить версию %1 (%2 МБ) в локальную папку без установки?",pane.info.release_version??"—",((pane.info.package_size??0)/1048576).toFixed(1))
    }
    RowLayout {
        visible:pane.confirming&&pane.candidate;Layout.fillWidth:true;Layout.minimumWidth:0
        GlassButton { Layout.fillWidth:true;text:i18n("Скачать проверенный пакет");onClicked:pane.download() }
        GlassButton { text:i18n("Отмена");onClicked:pane.confirming=false }
    }
    Text {
        visible:!pane.busy&&pane.info.available===true&&pane.info.package_downloaded===true&&pane.info.checksum_verified===true
        Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WordWrap;font.family:colors.fontFamily;color:colors.fg
        text:i18n("Подпись и SHA-256 проверены. Релиз сохранён, но не установлен.")
    }
    Text {
        visible:!pane.busy&&pane.info.available===true&&pane.info.package_downloaded===true&&pane.validToken(pane.info.inbox_release)
        Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WrapAtWordBoundaryOrAnywhere;font.family:colors.fontFamily;color:colors.muted
        text:i18n("Локальный релиз: %1",pane.info.inbox_release??"—")
        textFormat:Text.PlainText
    }
}
