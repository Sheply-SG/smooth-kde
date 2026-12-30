// SPDX-License-Identifier: GPL-3.0-only
// Read-only media presentation; emits only explicit transport clicks.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Templates as T
import org.kde.kirigami as Kirigami
Item {
    id: pill
    ThemePalette { id: colors }
    property var media: ({})
    property string fallbackArtist: ""
    property double sampledAt: 0
    property double clockMs: sampledAt
    property bool progressEnabled: true
    property bool keysEnabled: true
    property bool animated: true
    property bool extrapolate: true
    property bool waveAvailable: false
    property var waveBands: []
    property color accent: colors.accentColor
    property bool interactionEnabled: true
    signal actionRequested(string action, string player, string owner)

    readonly property bool hovered: hover.hovered
    readonly property bool knownPosition: Number.isFinite(media.position) && media.position >= 0
    readonly property bool knownDuration: Number.isFinite(media.duration) && media.duration > 0
    readonly property real elapsed: {
        if (!knownPosition) return 0
        // Never invent progress for a stopped/paused or stale player.
        const dt = extrapolate && media.playing && sampledAt > 0
            ? Math.min(7.5, Math.max(0, (clockMs-sampledAt)/1000)) : 0
        return Math.max(0, Math.min(knownDuration ? media.duration : Number.MAX_SAFE_INTEGER, media.position+dt))
    }
    readonly property real fraction: knownPosition && knownDuration ? Math.min(1,elapsed/media.duration) : 0
    readonly property bool hasProgress: progressEnabled && knownPosition && knownDuration && width >= colors.unit(36) && height >= 24
    readonly property bool scoped: typeof media.player === "string" && media.player.length > 0
                               && typeof media.owner === "string" && media.owner.length > 0
    readonly property real margin: Math.min(width/5, colors.unit(10))
    readonly property real gap: colors.unit(4)
    readonly property real bodyHeight: Math.max(0, height - 6 - (hasProgress ? 4 : 0))
    readonly property real keySize: Math.min(colors.unit(28), bodyHeight)
    readonly property real keyBlock: 3*keySize + 2*gap
    readonly property bool keysFit: visible && media.available===true && (media.can_previous===true||media.can_toggle===true||media.can_next===true) && interactionEnabled && keysEnabled && scoped && keySize >= 22
                                     && width - 2*margin >= keyBlock
    readonly property bool showingKeys: keysFit && (hovered || keys.activeFocus || prev.activeFocus || toggle.activeFocus || next.activeFocus)
    readonly property int waveCount: Math.min(8, waveBands.length)
    readonly property bool showWave: !showingKeys && waveAvailable && media.playing===true && width >= colors.unit(200) && waveCount > 0
    readonly property real waveWidth: waveCount*3 + Math.max(0,waveCount-1)*2
    readonly property real contentRight: width - margin - (showingKeys ? keyBlock+gap : showWave ? waveWidth+gap : 0)
    readonly property real coverSize: Math.min(width>=colors.unit(110)?30:22, bodyHeight, Math.max(0,width-2*margin))
    readonly property bool showCover: coverSize >= 16 && contentRight-margin >= coverSize
    readonly property real titleX: margin + (showCover ? coverSize+gap : 0)
    readonly property real titleWidth: Math.max(0, contentRight-titleX)
    readonly property bool showTitle: titleWidth >= colors.unit(38)
    readonly property bool showDetail: showTitle && bodyHeight >= colors.line(12)+colors.line(10)
    function stamp(seconds) {
        const s=Math.floor(Math.max(0,seconds)), h=Math.floor(s/3600), m=Math.floor(s/60)%60
        return (h?h+":":"")+("0"+m).slice(-2)+":"+("0"+s%60).slice(-2)
    }
    readonly property string timeText: progressEnabled && knownPosition ? stamp(elapsed)+(knownDuration ? " / "+stamp(media.duration) : "") : ""
    readonly property string fullDetail: (media.artist||fallbackArtist)+(timeText ? " · "+timeText : "")
    readonly property real progressX: Math.min(height/2,width/4)
    readonly property real progressWidth: Math.max(0,width-2*progressX)
    readonly property real progressInkWidth: progressWidth*fraction
    function capability(action){return action==="previous"?media.can_previous===true:action==="next"?media.can_next===true:action==="play-pause"&&media.can_toggle===true}
    function perform(action,player,owner) {
        if (!showingKeys || !capability(action)
            || player!==media.player || owner!==media.owner) return false
        actionRequested(action,player,owner)
        return true
    }

    HoverHandler { id: hover; enabled: pill.interactionEnabled }
    Item {
        x: pill.margin; y: 3+(pill.bodyHeight-height)/2
        width: pill.coverSize; height: width
        visible: pill.showCover
        Text {
            anchors.centerIn:parent; text:"♫"; font.family:colors.fontFamily
            font.pixelSize:Math.max(14,parent.width*.76);color:pill.accent
            visible: cover.status !== Image.Ready
        }
        // Only local art returned by existing backend; no request to a remote URL.
        Image {
            id: cover; anchors.fill: parent
            source: parent.visible && typeof pill.media.art==="string" && pill.media.art.startsWith("file:///") ? pill.media.art : ""
            visible: status===Image.Ready
            fillMode: Image.PreserveAspectFit
            sourceSize.width: 64; sourceSize.height: 64
            asynchronous: true; cache: false
        }
    }
    Column {
        x: pill.titleX; y: 3+(pill.bodyHeight-height)/2
        width: pill.titleWidth; spacing: 0
        visible: pill.showTitle
        Text {
            width: parent.width; height: implicitHeight
            font.family:colors.fontFamily
            font.pixelSize:colors.panelPx(13,pill.bodyHeight,pill.showDetail?2:1,0)
            font.bold:true; text:pill.media.title||""
            textFormat:Text.PlainText; color:colors.fg; elide:Text.ElideRight
            maximumLineCount:1
        }
        Row {
            id: details
            width: parent.width; spacing: pill.gap
            visible: pill.showDetail
            readonly property bool fullTimeFits: !!pill.timeText && Math.ceil(fullTimeMetrics.advanceWidth) <= width
            readonly property bool shortTimeFits: !!pill.timeText && Math.ceil(shortTimeMetrics.advanceWidth) <= width
            readonly property bool timeFits: fullTimeFits || shortTimeFits
            readonly property real timeWidth: timeFits ? Math.ceil(fullTimeFits?fullTimeMetrics.advanceWidth:shortTimeMetrics.advanceWidth) : 0
            TextMetrics { id:fullTimeMetrics; font:timeLabel.font; text:pill.timeText }
            TextMetrics { id:shortTimeMetrics; font:timeLabel.font; text:pill.knownPosition?pill.stamp(pill.elapsed):"" }
            Text {
                id:artist
                width:Math.max(0, details.width-(details.timeFits?details.timeWidth+details.spacing:0))
                visible:width>=colors.unit(12)
                font.family:colors.fontFamily
                font.pixelSize:colors.panelPx(10,pill.bodyHeight,2,0)
                color:colors.muted; text:pill.media.artist||pill.fallbackArtist
                textFormat:Text.PlainText; elide:Text.ElideRight
                maximumLineCount:1
            }
            Text {
                id:timeLabel
                visible: details.timeFits
                width: details.timeWidth
                font:artist.font; color:colors.muted; text:details.fullTimeFits?pill.timeText:pill.stamp(pill.elapsed)
                textFormat:Text.PlainText; maximumLineCount:1
            }
        }
    }
    Row {
        x: pill.width-pill.margin-pill.waveWidth
        y: 3+(pill.bodyHeight-height)/2
        visible: pill.showWave; spacing:2; height: Math.min(20,pill.bodyHeight)
        Repeater {
            model: pill.waveCount
            delegate: Item {
                required property int index
                width:3; height:parent.height
                Rectangle {
                    anchors.verticalCenter:parent.verticalCenter; width:parent.width
                    height:Math.min(parent.height,Math.max(2,Math.round((Number(pill.waveBands[index])||0)*.20)))
                    radius:1.5;color:pill.accent
                    Behavior on height{enabled:pill.animated;NumberAnimation{duration:200}}
                }
            }
        }
    }
    Row {
        id:keys
        x: pill.width-pill.margin-pill.keyBlock
        y: 3+(pill.bodyHeight-pill.keySize)/2
        spacing:pill.gap
        visible:pill.showingKeys
        // Native button state/keyboard semantics; press remembers the identity
        // so a metadata refresh between press/release cannot redirect a click.
        component Key: T.Button {
            id:key
            property string command
            property string glyph
            property string pressPlayer:""
            property string pressOwner:""
            width:pill.keySize; height:width
            padding:0; hoverEnabled:true; focusPolicy:Qt.TabFocus
            enabled:pill.showingKeys&&pill.capability(command)
            opacity:enabled?1:.40
            Accessible.name:text
            onPressed:{pressPlayer=pill.media.player||"";pressOwner=pill.media.owner||""}
            onClicked:pill.perform(command,pressPlayer,pressOwner)
            background: Rectangle {
                radius:height/2
                color:key.down||key.hovered ? (colors.contrast?Kirigami.Theme.highlightColor:colors.hover) : "transparent"
                border.width:key.visualFocus?2:0
                border.color:colors.contrast?colors.border:pill.accent
            }
            contentItem: Item {
                Canvas {
                    id:transportGlyph
                    anchors.centerIn:parent
                    width:Math.min(18,parent.width-6);height:width
                    property string shape:key.glyph
                    property color ink:colors.contrast&&(key.hovered||key.down)?Kirigami.Theme.highlightedTextColor:colors.fg
                    onShapeChanged:requestPaint()
                    onInkChanged:requestPaint()
                    onWidthChanged:requestPaint()
                    onPaint:{
                        if(width<=0||height<=0)return;const c=getContext("2d");c.reset();c.scale(width/18,height/18);c.fillStyle=ink
                        function triangle(a,x) {c.beginPath();c.moveTo(a,3);c.lineTo(a,15);c.lineTo(x,9);c.closePath();c.fill()}
                        if(shape==="media-playback-pause"){c.fillRect(4,3,3.8,12);c.fillRect(10.2,3,3.8,12)}
                        else if(shape==="media-skip-backward"){c.fillRect(3,3,2,12);triangle(15,6)}
                        else if(shape==="media-skip-forward"){triangle(3,12);c.fillRect(13,3,2,12)}
                        else triangle(5,15)
                    }
                }
            }
            QQC2.ToolTip.visible:hovered
            QQC2.ToolTip.delay:550
            QQC2.ToolTip.text:text
        }
        Key { id:prev; command:"previous"; glyph:"media-skip-backward";text:i18n("Предыдущий") }
        Key { id:toggle; command:"play-pause";glyph:pill.media.playing?"media-playback-pause":"media-playback-start";text:pill.media.playing?i18n("Пауза"):i18n("Воспроизвести") }
        Key { id:next; command:"next";glyph:"media-skip-forward";text:i18n("Следующий") }
    }
    Rectangle {
        x:pill.progressX; y:pill.height-4
        width:pill.progressWidth;height:2
        radius:1; color:colors.contrast?colors.border:colors.field
        visible:pill.hasProgress
        Rectangle {width:pill.progressInkWidth;height:parent.height;radius:1;color:pill.accent}
    }
}
