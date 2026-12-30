// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Layouts
import "ClockPillLogic.js" as ClockPill
ColumnLayout {
 id:pane
 property string clockFormat:"24"
 property bool seconds:false
 property string dateFormat:"current"
 property bool dateBelow:true
 property bool standaloneCalendar:false
 property string idleFormat:"current"
 property string customWords:""
 signal clockFormatChangedByUser(string value)
 signal secondsChangedByUser(bool value)
 signal dateFormatChangedByUser(string value)
 signal dateBelowChangedByUser(bool value)
 signal standaloneChangedByUser(bool value)
 signal idleFormatChangedByUser(string value)
 signal wordsChangedByUser(string value)
 ThemePalette{id:colors}
 Text{Layout.fillWidth:true;Layout.minimumWidth:0;font.family:colors.fontFamily;text:i18n("Часы и капсула");font.bold:true;color:colors.fg;wrapMode:Text.WordWrap}
 RowLayout{Layout.fillWidth:true;Layout.minimumWidth:0
    Text{Layout.fillWidth:true;Layout.minimumWidth:0;text:i18n("Формат времени");color:colors.fg;wrapMode:Text.WordWrap}
    SmoothComboBox{Layout.maximumWidth:Math.max(100,pane.width*.55);textRole:"label";valueRole:"key";model:[{label:i18n("Автоматически"),key:"auto"},{label:i18n("24 часа"),key:"24"},{label:i18n("12 часов"),key:"12"}];currentIndex:Math.max(0,indexOfValue(pane.clockFormat));onActivated:pane.clockFormatChangedByUser(currentValue)}
 }
 SmoothCheckBox{Layout.fillWidth:true;text:i18n("Показывать секунды");checked:pane.seconds;onToggled:pane.secondsChangedByUser(checked)}
 RowLayout{Layout.fillWidth:true;Layout.minimumWidth:0
    Text{Layout.fillWidth:true;Layout.minimumWidth:0;text:i18n("Формат даты");color:colors.fg;wrapMode:Text.WordWrap}
    SmoothComboBox{Layout.maximumWidth:Math.max(100,pane.width*.55);textRole:"label";valueRole:"key";model:[{label:i18n("Как сейчас"),key:"current"},{label:i18n("День недели и число"),key:"day"},{label:i18n("Краткая дата"),key:"short"},{label:i18n("Полная дата"),key:"full"},{label:i18n("Не показывать"),key:"off"}];currentIndex:Math.max(0,indexOfValue(pane.dateFormat));onActivated:pane.dateFormatChangedByUser(currentValue)}
 }
 SmoothCheckBox{Layout.fillWidth:true;text:i18n("Дата под временем");enabled:pane.dateFormat!=="off";checked:pane.dateBelow;onToggled:pane.dateBelowChangedByUser(checked)}
 SmoothCheckBox{Layout.fillWidth:true;text:i18n("По нажатию на часы — только календарь");checked:pane.standaloneCalendar;onToggled:pane.standaloneChangedByUser(checked)}
 RowLayout{Layout.fillWidth:true;Layout.minimumWidth:0
    Text{Layout.fillWidth:true;Layout.minimumWidth:0;text:i18n("Капсула в покое");color:colors.fg;wrapMode:Text.WordWrap}
    SmoothComboBox{Layout.maximumWidth:Math.max(100,pane.width*.55);textRole:"label";valueRole:"key";model:[{label:i18n("Как сейчас"),key:"current"},{label:i18n("Приветствие"),key:"greeting"},{label:i18n("Дата"),key:"date"},{label:i18n("Погода"),key:"weather"},{label:i18n("Свой текст"),key:"words"},{label:i18n("Точка"),key:"dot"},{label:i18n("Скрыта"),key:"hidden"}];currentIndex:Math.max(0,indexOfValue(pane.idleFormat));onActivated:pane.idleFormatChangedByUser(currentValue)}
 }
 GlassField{visible:pane.idleFormat==="words";Layout.fillWidth:true;maximumLength:48;text:pane.customWords;placeholderText:i18n("Свой текст капсулы");property bool edited:false;onTextEdited:edited=true;onEditingFinished:{if(edited){edited=false;pane.wordsChangedByUser(ClockPill.words(text))}}}
 Text{Layout.fillWidth:true;Layout.minimumWidth:0;visible:pane.idleFormat==="hidden";text:i18n("При событии, музыке или таймере капсула появится снова");color:colors.muted;wrapMode:Text.WordWrap}
 Text{Layout.fillWidth:true;Layout.minimumWidth:0;visible:pane.idleFormat==="weather";text:i18n("Без данных погоды показывается дата");color:colors.muted;wrapMode:Text.WordWrap}
}
