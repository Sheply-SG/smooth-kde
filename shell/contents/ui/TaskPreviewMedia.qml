// SPDX-License-Identifier: GPL-3.0-only
// KDE per-application MPRIS matching via native Task Manager API;
// no shell command or global player fallback.
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.plasma.private.mpris as Mpris
RowLayout {
    id: media
    property url launcher: ""
    property int appPid: 0
    property string typeface:""
    property real fontScale:1
    readonly property var player: String(launcher).length > 0 || appPid > 0 ? players.playerForLauncherUrl(launcher, appPid) : null
    readonly property bool available: player !== null && (player?.canControl ?? false)
    spacing: 4
    Mpris.Mpris2Model { id: players }
    AdaptiveText {Layout.minimumWidth:0;
        Layout.fillWidth:true
        font.family:media.typeface;font.pixelSize:Math.max(8,Math.round(12*media.fontScale))
        text: media.player?.track || qsTr("Медиаплеер")
        textFormat: Text.PlainText
        color: "#e9ddff"
        elide: Text.ElideRight
    }
    QQC2.ToolButton {
        icon.name: "media-skip-backward"
        enabled: media.player?.canGoPrevious ?? false
        onClicked: media.player.Previous()
    }
    QQC2.ToolButton {
        readonly property bool playing: media.player?.playbackStatus === Mpris.PlaybackStatus.Playing
        icon.name: playing ? "media-playback-pause" : "media-playback-start"
        enabled: playing ? (media.player?.canPause ?? false) : (media.player?.canPlay ?? false)
        onClicked: if (playing) media.player.Pause(); else media.player.Play()
    }
    QQC2.ToolButton {
        icon.name: "media-skip-forward"
        enabled: media.player?.canGoNext ?? false
        onClicked: media.player.Next()
    }
}
