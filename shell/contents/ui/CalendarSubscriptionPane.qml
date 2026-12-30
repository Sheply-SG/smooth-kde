// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

// UI only; parent owns the selected month/range and backend request lifecycle.
// No URL/token/path is displayed or accepted here. No calendar write or CalDAV action.
ColumnLayout {
    id:pane
    ThemePalette{id:colors}
    Layout.fillWidth:true
    Layout.minimumWidth:0
    spacing:Kirigami.Units.smallSpacing
    property bool syncEnabled:false
    property bool busy:false
    property bool checkedOnce:false
    property var status:({available:false,sources:[]})
    signal syncToggled(bool enabled)
    signal refreshRequested()
    signal nativeCalendarRequested()
    readonly property bool ready:status.available===true && Number.isInteger(status.total) && status.total>=0
    readonly property bool partial:ready&&status.partial===true
    readonly property bool failed:syncEnabled&&checkedOnce&&!busy&&!ready
    readonly property bool notConfigured:status.reason==="not_configured"||status.reason==="disabled"
    Text {
        Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WrapAtWordBoundaryOrAnywhere
        font.family:colors.fontFamily;color:colors.fg;font.bold:true
        text:i18n("Подписки iCalendar (HTTPS)")
    }
    RowLayout{
        Layout.fillWidth:true;Layout.minimumWidth:0
        SmoothCheckBox {
            Layout.fillWidth:true;Layout.minimumWidth:0
            text:i18n("Получать события из настроенных подписок")
            checked:pane.syncEnabled
            enabled:!pane.busy||pane.syncEnabled
            onToggled:pane.syncToggled(checked)
        }
        GlassButton {
            text:i18n("Обновить")
            enabled:pane.syncEnabled&&!pane.busy
            onClicked:pane.refreshRequested()
        }
    }
    Text {
        Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WordWrap
        font.family:colors.fontFamily;color:colors.muted;font.pixelSize:colors.px(10)
        text:i18n("Явные источники из calendar-subscriptions.json. Только чтение, без записи в календарь.")
    }
    Text {
        Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WordWrap
        font.family:colors.fontFamily;color:colors.muted
        visible:pane.busy||!pane.syncEnabled||!pane.checkedOnce||pane.failed
        text:pane.busy?i18n("Обновление подписок…"):
            !pane.syncEnabled?i18n("Синхронизация подписок выключена."):
            !pane.checkedOnce?i18n("Подписки ещё не проверены."):
            pane.notConfigured?i18n("Источники подписок не настроены или выключены."):
            i18n("Не удалось обновить подписки.")
    }
    Text {
        Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WordWrap
        font.family:colors.fontFamily;color:colors.fg
        visible:pane.syncEnabled&&!pane.busy&&pane.ready
        text:i18n("События за выбранный период: %1",pane.status.total??"—")
    }
    Text {
        Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WordWrap
        font.family:colors.fontFamily;color:colors.muted
        visible:pane.syncEnabled&&!pane.busy&&pane.partial
        text:i18n("Часть подписок недоступна. Показаны только полученные события.")
    }
    Text {
        Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WordWrap
        font.family:colors.fontFamily;color:colors.muted
        visible:pane.syncEnabled&&!pane.busy&&pane.ready&&pane.status.truncated===true
        text:i18n("Список событий сокращён до 500 записей.")
    }
    Repeater {
        model:pane.syncEnabled&&!pane.busy&&Array.isArray(pane.status.sources)?pane.status.sources:[]
        RowLayout {
            required property var modelData
            Layout.fillWidth:true;Layout.minimumWidth:0
            Text{
                Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WrapAtWordBoundaryOrAnywhere
                font.family:colors.fontFamily;color:colors.fg;textFormat:Text.PlainText
                text:typeof modelData.label==="string"?modelData.label:"—"
            }
            Text{
                font.family:colors.fontFamily;color:colors.muted
                text:modelData.available===true&&Number.isInteger(modelData.count)?i18n("События: %1",modelData.count):i18n("Недоступно")
            }
        }
    }
    RowLayout{
        Layout.fillWidth:true;Layout.minimumWidth:0
        Text{
            Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WordWrap
            font.family:colors.fontFamily;color:colors.muted;font.pixelSize:colors.px(10)
            text:i18n("Для CalDAV и редактирования используйте календарь KDE.")
        }
        GlassButton{text:i18n("Календарь KDE");onClicked:pane.nativeCalendarRequested()}
    }
}
