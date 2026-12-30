// SPDX-License-Identifier: GPL-3.0-only
// Exact local MPRIS identities supplied by Rust. No player lookup or command here.
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import QtQuick.Templates as T
import org.kde.kirigami as Kirigami
ColumnLayout {
    id:pane
    ThemePalette{id:colors}
    property var media:({})
    property string selected:"auto"
    property var excluded:[]
    property var lyrics:[]
    property real elapsed:0
    property color accent:colors.accentColor
    property bool exclusionOpen:false
    signal selectionRequested(string player)
    signal exclusionRequested(string player,bool exclude)
    signal controlRequested(string action,real value,string player,string owner,string track)
    signal lyricsRequested()
    signal lyricsCleared()
    readonly property bool scoped:media.available===true&&typeof media.player==="string"&&typeof media.owner==="string"
       &&media.player.startsWith("org.mpris.MediaPlayer2.")&&media.owner.startsWith(":")
    readonly property var availableNames:Array.isArray(media.players)?media.players:[]
    function label(name){return String(name).replace(/^org\.mpris\.MediaPlayer2\./,"")}
    readonly property var choices:{
        const rows=[{key:"auto",label:i18n("Автоматически")}]
        for(const name of availableNames) rows.push({key:name,label:label(name)+(excluded.includes(name)?" · "+i18n("Исключён"):"")})
        if(selected!=="auto"&&!availableNames.includes(selected))rows.push({key:selected,label:label(selected)+" · "+i18n("Недоступен")})
        return rows
    }
    readonly property var exclusionNames:Array.from(new Set(availableNames.concat(excluded))).sort()
    readonly property int activeLine:{
        if(media.available!==true)return -1
        let lo=0,hi=lyrics.length
        while(lo<hi){const m=(lo+hi)>>1;if(lyrics[m].at<=elapsed)lo=m+1;else hi=m}
        return lo-1
    }
    function stamp(seconds){const s=Math.floor(Math.max(0,Number(seconds)||0)),h=Math.floor(s/3600),m=Math.floor(s/60)%60;return (h?h+":":"")+("0"+m).slice(-2)+":"+("0"+s%60).slice(-2)}
    function snapshot(){return scoped?{player:media.player,owner:media.owner,track:media.track||""}:null}
    function allowed(action,value) {
        if(!scoped)return false
        if(action==="previous")return media.can_previous===true
        if(action==="play-pause")return media.can_toggle===true
        if(action==="next")return media.can_next===true
        if(action==="volume")return media.can_volume===true&&Number.isFinite(value)&&value>=0&&value<=100
        return action==="seek"&&media.can_seek===true&&!!media.track&&Number.isFinite(media.duration)&&Number.isFinite(value)&&value>=0&&value<=media.duration
    }
    function dispatch(action,value,captured) {
        if(!captured||!allowed(action,value)||captured.player!==media.player||captured.owner!==media.owner
            ||(action==="seek"&&captured.track!==media.track))return false
        controlRequested(action,value,captured.player,captured.owner,captured.track)
        return true
    }
    Text{Layout.fillWidth:true;Layout.minimumWidth:0;text:i18n("Медиаплеер");font.family:colors.fontFamily;font.pixelSize:colors.px(13);font.bold:true;color:colors.fg}
    RowLayout{
        Layout.fillWidth:true;Layout.minimumWidth:0;spacing:4
        SmoothComboBox {
            id:selector;objectName:"mediaPlayerSelector";Layout.fillWidth:true;Layout.minimumWidth:0
            model:pane.choices;textRole:"label";valueRole:"key";syncIndex:model.findIndex(x=>x.key===pane.selected)
            Accessible.name:i18n("Выбрать медиаплеер")
            onActivated:pane.selectionRequested(currentValue)
        }
        GlassButton{
            text:i18n("Исключения");compactLabel:true;Layout.minimumWidth:Math.min(implicitWidth,parent.width)
            Accessible.name:i18n("Исключённые плееры")
            QQC2.ToolTip.visible:hovered;QQC2.ToolTip.text:Accessible.name;QQC2.ToolTip.delay:550
            onClicked:pane.exclusionOpen=!pane.exclusionOpen
        }
    }
    Loader {
        Layout.fillWidth:true;Layout.minimumWidth:0
        active:pane.exclusionOpen;visible:active
        sourceComponent:ColumnLayout{
            spacing:2
            Text{Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WordWrap;visible:pane.exclusionNames.length===0
                text:i18n("Нет доступных плееров");color:colors.muted;font.family:colors.fontFamily;font.pixelSize:colors.px(11)}
            Repeater{
                model:pane.exclusionNames
                SmoothCheckBox{
                    required property string modelData
                    Layout.fillWidth:true;Layout.minimumWidth:0
                    text:pane.label(modelData)+(pane.availableNames.includes(modelData)?"":" · "+i18n("Недоступен"))
                    checked:pane.excluded.includes(modelData)
                    enabled:checked||pane.excluded.length<16
                    onToggled:pane.exclusionRequested(modelData,checked)
                }
            }
        }
    }
    Rectangle {
        Layout.fillWidth:true;Layout.minimumWidth:0
        Layout.preferredHeight:Math.max(colors.unit(100),playerRow.implicitHeight+24)
        radius:16;color:colors.hover;clip:true
        RowLayout{
            id:playerRow;anchors.fill:parent;anchors.margins:12;spacing:8
            Item{
                Layout.preferredWidth:42;Layout.preferredHeight:42;Layout.minimumWidth:34
                Image{id:art;anchors.fill:parent;source:typeof pane.media.art==="string"&&pane.media.art.startsWith("file:///")?pane.media.art:"";visible:status===Image.Ready;fillMode:Image.PreserveAspectFit;sourceSize.width:128;sourceSize.height:128;asynchronous:true;cache:false}
                Text{anchors.centerIn:parent;visible:art.status!==Image.Ready;text:"♫";font.family:colors.fontFamily;font.pixelSize:colors.px(26);color:pane.accent}
            }
            ColumnLayout{
                Layout.fillWidth:true;Layout.minimumWidth:0
                AdaptiveText{Layout.fillWidth:true;Layout.minimumWidth:0;font.family:colors.fontFamily
                    text:pane.media.available?pane.media.title:pane.media.reason==="loading"?i18n("Обновление…"):pane.media.reason==="bus_unavailable"?i18n("MPRIS недоступен"):pane.media.reason==="selected_excluded"?i18n("Выбранный плеер исключён"):pane.selected!=="auto"?i18n("Выбранный плеер недоступен"):pane.availableNames.length?i18n("Все плееры исключены"):i18n("Нет музыки")
                    color:colors.fg;elide:Text.ElideRight;font.bold:true
                }
                AdaptiveText{Layout.fillWidth:true;Layout.minimumWidth:0;visible:!!text;font.family:colors.fontFamily;text:pane.media.artist||"";color:colors.muted;elide:Text.ElideRight}
                RowLayout{
                    id:transportRow
                    Layout.fillWidth:true;Layout.minimumWidth:0;spacing:colors.unit(4)
                    // The available space is the actual transport row, not the
                    // outer pane (which includes cover art and margins).
                    readonly property bool showLabels:width>=previous.fullWidth+toggle.fullWidth+next.fullWidth+2*spacing
                    component Transport:GlassButton{
                        id:transport
                        property string command
                        property string fullLabel
                        property var captured:null
                        TextMetrics{id:fullLabelMetrics;font:transport.font;text:transport.fullLabel}
                        readonly property real fullWidth:Math.ceil(Math.max(fullLabelMetrics.advanceWidth,fullLabelMetrics.boundingRect.width,fullLabelMetrics.tightBoundingRect.width))+colors.unit(2)+leftPadding+rightPadding+colors.unit(18)+colors.unit(6)
                        text:transportRow.showLabels?fullLabel:""
                        Accessible.name:fullLabel
                        QQC2.ToolTip.text:fullLabel;QQC2.ToolTip.visible:hovered;QQC2.ToolTip.delay:500
                        enabled:pane.allowed(command,0);Layout.fillWidth:true;Layout.minimumWidth:implicitWidth;compactLabel:true;centeredIconOnly:true
                        onPressed:captured=pane.snapshot()
                        onClicked:pane.dispatch(command,0,captured)
                    }
                    Transport{id:previous;command:"previous";icon.name:"media-skip-backward";fullLabel:i18n("Предыдущий")}
                    Transport{id:toggle;command:"play-pause";icon.name:pane.media.playing?"media-playback-pause":"media-playback-start";fullLabel:pane.media.playing?i18n("Пауза"):i18n("Воспроизвести")}
                    Transport{id:next;command:"next";icon.name:"media-skip-forward";fullLabel:i18n("Следующий")}
                }
            }
        }
    }
    RowLayout{
        Layout.fillWidth:true;Layout.minimumWidth:0;visible:pane.media.available===true
        Text{font.family:colors.fontFamily;text:Number.isFinite(pane.media.position)?pane.stamp(pane.elapsed):"—";color:colors.muted}
        GlassSlider{
            id:seekSlider;objectName:"mediaSeek";Layout.fillWidth:true;Layout.minimumWidth:0
            from:0;to:Math.max(1,pane.media.duration||1)
            Binding{target:seekSlider;property:"value";value:Math.min(seekSlider.to,pane.elapsed);when:!seekSlider.pressed;restoreMode:Binding.RestoreNone}
            enabled:pane.allowed("seek",value)
            property var captured:null;property bool changed:false;property real movedValue:0
            onPressedChanged:{
                if(pressed){captured=pane.snapshot();changed=false;movedValue=value}
                else {if(changed)pane.dispatch("seek",movedValue,captured);captured=null;changed=false}
            }
            onMoved:{if(pressed){changed=true;movedValue=value}else pane.dispatch("seek",value,pane.snapshot())}
            Accessible.name:i18n("Позиция")
        }
        Text{font.family:colors.fontFamily;text:Number.isFinite(pane.media.duration)?pane.stamp(pane.media.duration):"—";color:colors.muted}
    }
    RowLayout{
        Layout.fillWidth:true;Layout.minimumWidth:0;visible:pane.media.available===true
        Text{font.family:colors.fontFamily;text:i18n("Громкость плеера");color:colors.fg;Layout.minimumWidth:0;wrapMode:Text.WordWrap}
        GlassSlider{
            id:volumeSlider;objectName:"mediaVolume";Layout.fillWidth:true;Layout.minimumWidth:0;from:0;to:100
            Binding{target:volumeSlider;property:"value";value:pane.media.volume||0;when:!volumeSlider.pressed;restoreMode:Binding.RestoreNone}
            enabled:pane.allowed("volume",value)
            property var captured:null;property bool changed:false;property real movedValue:0
            onPressedChanged:{
                if(pressed){captured=pane.snapshot();changed=false;movedValue=value}
                else{if(changed)pane.dispatch("volume",Math.round(movedValue),captured);captured=null;changed=false}
            }
            onMoved:{if(pressed){changed=true;movedValue=value}else pane.dispatch("volume",Math.round(value),pane.snapshot())}
            Accessible.name:i18n("Громкость плеера")
        }
        GlassButton{text:"LRC";compactLabel:true;Layout.minimumWidth:implicitWidth;enabled:pane.scoped;onClicked:pane.lyricsRequested()}
    }
    Text {
        Layout.fillWidth:true;Layout.minimumWidth:0;visible:pane.activeLine>=0
        text:pane.lyrics[pane.activeLine]?.text||"";textFormat:Text.PlainText
        color:pane.accent;font.family:colors.fontFamily;font.pixelSize:colors.px(16);font.bold:true;wrapMode:Text.WordWrap
    }
    HomeValueRow{
        visible:pane.media.available===true&&pane.lyrics.length>0
        title:i18n("Текст композиции")
        actions:[
            ActionButton{text:i18n("Текущая строка");enabled:pane.activeLine>=0;onClicked:lyricList.positionViewAtIndex(pane.activeLine,ListView.Center)},
            ActionButton{text:i18n("Очистить");onClicked:pane.lyricsCleared()}
        ]
    }
    Rectangle{
        Layout.fillWidth:true;Layout.minimumWidth:0
        visible:pane.media.available===true&&pane.lyrics.length>0;Layout.preferredHeight:visible?Math.min(colors.unit(210),lyricList.contentHeight+8):0
        radius:10;color:colors.tile;clip:true
        ListView{
            id:lyricList;objectName:"mediaLyricsList";anchors.fill:parent;anchors.margins:4;clip:true
            model:pane.lyrics;spacing:2;boundsBehavior:Flickable.StopAtBounds
            delegate:T.Button{
                id:line
                required property int index;required property var modelData
                property var captured:null
                width:ListView.view.width;implicitHeight:Math.max(colors.unit(34),labelRow.implicitHeight+12)
                padding:6;leftPadding:7;rightPadding:7
                enabled:pane.allowed("seek",modelData.at);opacity:enabled?1:.45;focusPolicy:Qt.StrongFocus;hoverEnabled:true
                Accessible.name:pane.stamp(modelData.at)+" "+modelData.text
                onPressed:captured=pane.snapshot()
                onClicked:pane.dispatch("seek",modelData.at,captured)
                background:Rectangle{radius:7;color:line.index===pane.activeLine?Qt.rgba(pane.accent.r,pane.accent.g,pane.accent.b,.22):line.hovered?colors.hover:"transparent";border.width:line.visualFocus?2:0;border.color:pane.accent}
                contentItem:RowLayout{
                    id:labelRow;spacing:7
                    Text{text:pane.stamp(line.modelData.at);font.family:colors.fontFamily;font.pixelSize:colors.px(11);color:colors.muted}
                    Text{text:line.modelData.text;textFormat:Text.PlainText;Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WrapAtWordBoundaryOrAnywhere
                        font.family:colors.fontFamily;font.pixelSize:colors.px(12);color:colors.fg}
                }
            }
            QQC2.ScrollIndicator.vertical:QQC2.ScrollIndicator{visible:size<.999}
        }
    }
}
