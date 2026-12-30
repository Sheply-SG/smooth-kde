// SPDX-License-Identifier: GPL-3.0-only
// KDE Plasma 6 Kicker private RunnerModel adapter. Optional loader isolates ABI failures.
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.plasma.private.kicker as Kicker
ColumnLayout {
    id:pane
    required property string scope
    required property string submitted
    required property var appletInterface
    required property var isCurrent
    property color accent:"#a88bff"
    signal launched()
    signal handoffRequested()
    property bool finished:false
    property bool timedOut:false
    readonly property bool valid:["settings","files"].includes(scope)&&submitted.length>=3&&submitted.length<=200&&!/[\x00-\x1f\x7f]/.test(submitted)
    readonly property var matches:runner.count?runner.modelForRow(0):null
    ThemePalette{id:colors}
    Kicker.RunnerModel{
        id:runner
        appletInterface:pane.appletInterface
        mergeResults:false
        runners:pane.scope==="settings"?["krunner_systemsettings"]:["baloosearch"]
        onQueryFinished:{pane.finished=true;deadline.stop()}
    }
    Timer{id:deadline;interval:5000;repeat:false;onTriggered:{pane.timedOut=true;runner.query=""}}
    Component.onCompleted:{
        if(valid&&isCurrent()){runner.query=submitted;deadline.start()}
    }
    function step(n){
        if(!isCurrent()||!finished||timedOut||!results.count)return false
        results.currentIndex=results.currentIndex<0?(n>0?0:results.count-1):(results.currentIndex+n+results.count)%results.count
        results.positionViewAtIndex(results.currentIndex,ListView.Contain);return true
    }
    function activate(n){
        if(!valid||!isCurrent()||!finished||timedOut||!matches||n<0||n>=matches.count)return false
        // Explicit click/keyboard only, no action list, command or fallback on failure.
        if(matches.trigger(n,"",null)){launched();return true}return false
    }
    function activateSelected(){return activate(results.currentIndex)}
    AdaptiveText{
        Layout.fillWidth:true;Layout.minimumWidth:0;font.family:colors.fontFamily;color:colors.muted
        text:!pane.valid?i18n("Введите не менее трёх символов"):pane.timedOut?i18n("Поиск KDE не ответил"):!pane.finished?i18n("Поиск KDE…"):!pane.matches||!pane.matches.name?i18n("Модуль поиска KDE недоступен"):results.count===0?i18n("Ничего не найдено в KDE"):pane.scope==="files"?i18n("Файлы из индекса KDE"):i18n("Настройки KDE")
        wrapMode:Text.WordWrap
    }
    ListView{
        id:results;Layout.fillHeight:true;Layout.fillWidth:true;Layout.minimumHeight:0;clip:true;spacing:4
        model:pane.finished&&!pane.timedOut?pane.matches:null
        currentIndex:-1
        onCountChanged:currentIndex=-1
        Connections{target:results.model;ignoreUnknownSignals:true;function onModelReset(){results.currentIndex=-1}function onRowsMoved(){results.currentIndex=-1}function onDataChanged(){results.currentIndex=-1}}
        Keys.onDownPressed:pane.step(1)
        Keys.onUpPressed:pane.step(-1)
        Keys.onReturnPressed:pane.activateSelected()
        QQC2.ScrollBar.vertical:QQC2.ScrollBar{}
        delegate: QQC2.ItemDelegate{
            required property int index
            required property var model
            width:results.width;implicitHeight:Math.max(colors.unit(48),labels.implicitHeight+12)
            highlighted:results.currentIndex===index
            QQC2.ToolTip.visible:hovered
            QQC2.ToolTip.delay:550
            QQC2.ToolTip.text:String(model.display||"")+(model.description?" · "+String(model.description):"")
            onClicked:{results.currentIndex=index;pane.activate(index)}
            contentItem:RowLayout{
                Kirigami.Icon{source:model.decoration||"unknown";Layout.preferredWidth:24;Layout.preferredHeight:24}
                ColumnLayout{
                    id:labels;Layout.fillWidth:true;Layout.minimumWidth:0;spacing:2
                    AdaptiveText{Layout.fillWidth:true;Layout.minimumWidth:0;font.family:colors.fontFamily;color:colors.fg;text:String(model.display||"");textFormat:Text.PlainText;elide:Text.ElideRight}
                    AdaptiveText{Layout.fillWidth:true;Layout.minimumWidth:0;font.family:colors.fontFamily;color:colors.muted;text:String(model.description||"");textFormat:Text.PlainText;visible:!!text;elide:Text.ElideRight;font.pixelSize:colors.px(10)}
                }
            }
        }
    }
    ActionButton{Layout.fillWidth:true;text:i18n("Открыть этот поиск в KRunner");enabled:pane.valid&&pane.isCurrent();onClicked:pane.handoffRequested()}
}
