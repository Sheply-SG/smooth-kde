// SPDX-License-Identifier: GPL-3.0-only
// Only capsule-local preferences. No model history/body is opened here.
import QtQuick
import QtQuick.Layouts
import "NotificationRules.js" as Rules
ColumnLayout {
    id:root
    property string appRules:"{}"
    property bool quiet:false
    readonly property var rules:Rules.clean(appRules)
    property bool isRu:Qt.locale().name.startsWith("ru")
    signal rulesEdited(string value)
    signal quietEdited(bool value)
    signal nativeSettings()
    function trLabel(ru,en){return isRu?ru:en}
    ThemePalette{id:colors}
    SmoothCheckBox{text:i18n("Тихий режим капсулы");checked:root.quiet;onClicked:root.quietEdited(checked)}
    Text{Layout.fillWidth:true;text:i18n("Правила приложений действуют только в капсуле Smooth. Общесистемные уведомления KDE не меняются. Выберите правило рядом с приложением в списке уведомлений.");font.family:colors.fontFamily;color:colors.muted;font.pixelSize:colors.px(11);wrapMode:Text.Wrap}
    Repeater {
        model:Object.keys(root.rules)
        RowLayout{
            required property string modelData
            Layout.fillWidth:true
            Text{Layout.fillWidth:true;text:modelData.split(":")[1]+" · "+(root.rules[modelData]==="mute"?i18n("не показывать"):i18n("только число"));textFormat:Text.PlainText;font.family:colors.fontFamily;color:colors.fg;wrapMode:Text.WrapAtWordBoundaryOrAnywhere;font.pixelSize:colors.px(11)}
            GlassButton{text:i18n("Сбросить");onClicked:root.rulesEdited(Rules.edit(root.appRules,modelData,"normal"))}
        }
    }
    GlassButton{Layout.fillWidth:true;text:i18n("Настройки уведомлений KDE");onClicked:root.nativeSettings()}
}
