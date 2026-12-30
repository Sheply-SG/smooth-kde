// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
ListView{
 id:view
 property string query:""
 property color accent:"#a88bff"
 signal launchRequested(string action)
 ThemePalette{id:colors}
 readonly property var tools:[
 {label:i18n("Системные настройки"),icon:"preferences-system",action:"system"},
 {label:i18n("Монитор системы"),icon:"utilities-system-monitor",action:"monitor"},
 {label:i18n("Эффекты рабочего стола"),icon:"preferences-desktop-effects",action:"desktop-effects"},
 {label:i18n("Жесты сенсорного экрана"),icon:"preferences-desktop-touchscreen",action:"touchscreen-gestures"},
 {label:i18n("Настройки экрана"),icon:"preferences-desktop-display",action:"display"},
 {label:i18n("Настройки сети"),icon:"preferences-system-network",action:"network"},
 {label:i18n("Настройки звука"),icon:"preferences-desktop-sound",action:"sound"},
 {label:"Bluetooth",icon:"preferences-system-bluetooth",action:"bluetooth"},
 {label:i18n("Ночной свет"),icon:"redshift-status-on",action:"nightlight"},
 {label:i18n("Снимок экрана"),icon:"spectacle",action:"screenshot"},
 {label:i18n("Выбор цвета"),icon:"kcolorchooser",action:"color-picker"}]
 // Fixed allowlist of native control panels/tools; never executable from query.
 model:tools.filter(t=>{const q=query.trim().toLowerCase();return !q||t.label.toLowerCase().includes(q)||t.action.includes(q)})
 clip:true;spacing:4;currentIndex:-1
 onModelChanged:currentIndex=-1
 function step(n){if(!count)return false;currentIndex=currentIndex<0?(n>0?0:count-1):(currentIndex+n+count)%count;positionViewAtIndex(currentIndex,ListView.Contain);return true}
 function activateSelected(){if(currentIndex<0||currentIndex>=count)return false;launchRequested(model[currentIndex].action);return true}
 delegate:ActionButton{required property var modelData;required property int index;width:view.width;text:modelData.label;icon.name:modelData.icon;checkable:false;onClicked:{view.currentIndex=index;view.launchRequested(modelData.action)}}
 QQC2.ScrollBar.vertical:QQC2.ScrollBar{}
 Keys.onDownPressed:step(1)
 Keys.onUpPressed:step(-1)
 Keys.onReturnPressed:activateSelected()
}
