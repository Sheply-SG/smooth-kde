// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import "BatteryRings.js" as Rings
ColumnLayout {
    id:root
    property var info:({available:false,devices:[]})
    property string preferences:"auto"
    readonly property var devices:Rings.rows(info)
    readonly property var keys:Rings.selected(preferences)
    signal preferencesEdited(string value)
    spacing:colors.unit(4)
    ThemePalette{id:colors}
    SmoothCheckBox {
        text:i18n("Автоматически показывать устройства")
        checked:root.keys===null
        onClicked:root.preferencesEdited(checked?"auto":root.devices.map(d=>d.key).join(","))
    }
    Text {
        Layout.fillWidth:true
        text:root.devices.length===0?i18n("Нет подключённых устройств с данными о заряде."):i18n("На панели показываются до 4 выбранных устройств.")
        color:colors.muted;font.family:colors.fontFamily;font.pixelSize:colors.px(11)
        wrapMode:Text.Wrap;textFormat:Text.PlainText
    }
    Repeater {
        model:root.devices
        SmoothCheckBox {
            required property var modelData
            text:modelData.name+" · "+modelData.battery+"%"
            enabled:root.keys!==null
            checked:root.keys===null||root.keys.includes(modelData.key)
            onClicked:root.preferencesEdited(Rings.edit(root.preferences,modelData.key,checked,root.info))
        }
    }
}
