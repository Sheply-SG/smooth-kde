// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Layouts
ColumnLayout{
    id:pane
    property var plans:[]
    property string detailMode:"current"
    property string windowMode:"first"
    property string countMode:"left"
    property bool both:false
    property bool grouped:false
    property bool expanded:false
    signal detailRequested(string value)
    signal windowRequested(string value)
    signal countRequested(string value)
    signal bothRequested(bool value)
    signal groupedRequested(bool value)
    signal seatRequested(string key,string seat)
    ThemePalette{id:colors}
    ActionButton{Layout.fillWidth:true;text:i18n("Отображение лимитов ИИ");checkable:true;checked:pane.expanded;onClicked:pane.expanded=!pane.expanded}
    ColumnLayout{
        visible:pane.expanded;Layout.fillWidth:true;Layout.minimumWidth:0
        RowLayout{Layout.fillWidth:true;Layout.minimumWidth:0
            Text{Layout.fillWidth:true;Layout.minimumWidth:0;text:i18n("Вид островка");color:colors.fg;wrapMode:Text.WordWrap}
            SmoothComboBox{Layout.maximumWidth:Math.max(100,pane.width*.6);textRole:"label";valueRole:"key";model:[{label:i18n("Как сейчас"),key:"current"},{label:i18n("Только кольца"),key:"rings"},{label:i18n("Кольцо на аккаунт"),key:"apart"},{label:i18n("Числа"),key:"numbers"},{label:i18n("Значки и числа"),key:"marks"},{label:i18n("Названия и числа"),key:"names"}];currentIndex:Math.max(0,indexOfValue(pane.detailMode));onActivated:pane.detailRequested(currentValue)}
        }
        RowLayout{Layout.fillWidth:true;Layout.minimumWidth:0
            Text{Layout.fillWidth:true;Layout.minimumWidth:0;text:i18n("Какой лимит показывать");color:colors.fg;wrapMode:Text.WordWrap}
            SmoothComboBox{Layout.maximumWidth:Math.max(100,pane.width*.6);enabled:!pane.both;textRole:"label";valueRole:"key";model:[{label:i18n("Первый"),key:"first"},{label:i18n("Самый израсходованный"),key:"fullest"},{label:i18n("Сессия"),key:"session"},{label:i18n("Неделя"),key:"week"}];currentIndex:Math.max(0,indexOfValue(pane.windowMode));onActivated:pane.windowRequested(currentValue)}
        }
        RowLayout{Layout.fillWidth:true;Layout.minimumWidth:0
            Text{Layout.fillWidth:true;Layout.minimumWidth:0;text:i18n("Числа показывают");color:colors.fg;wrapMode:Text.WordWrap}
            SmoothComboBox{textRole:"label";valueRole:"key";model:[{label:i18n("Остаток"),key:"left"},{label:i18n("Израсходовано"),key:"used"}];currentIndex:Math.max(0,indexOfValue(pane.countMode));onActivated:pane.countRequested(currentValue)}
        }
        SmoothCheckBox{Layout.fillWidth:true;text:i18n("Сессия и неделя вместе");checked:pane.both;onToggled:pane.bothRequested(checked)}
        AdaptiveText{Layout.fillWidth:true;visible:pane.both;text:i18n("Внешнее кольцо — короткий период, внутреннее — недельный.");color:colors.muted;wrapMode:Text.WordWrap}
        SmoothCheckBox{Layout.fillWidth:true;text:i18n("Группировать аккаунты по сервису");checked:pane.grouped;onToggled:pane.groupedRequested(checked)}
        Text{Layout.fillWidth:true;text:i18n("Где показывать аккаунт");color:colors.fg;font.bold:true;wrapMode:Text.WordWrap}
        Repeater{model:pane.plans;RowLayout{
            required property var modelData;Layout.fillWidth:true;Layout.minimumWidth:0
            AiQuotaMark{provider:modelData.provider;label:modelData.label;ink:colors.fg;Layout.preferredWidth:18;Layout.preferredHeight:18}
            AdaptiveText{Layout.fillWidth:true;Layout.minimumWidth:0;text:modelData.label+" · "+modelData.maker;textFormat:Text.PlainText;color:colors.fg;elide:Text.ElideRight}
            SmoothComboBox{textRole:"label";valueRole:"key";model:[{label:i18n("На панели"),key:"bar"},{label:i18n("В окне ИИ"),key:"panel"},{label:i18n("Скрыт"),key:"hidden"}];currentIndex:Math.max(0,indexOfValue(modelData.seat));onActivated:pane.seatRequested(modelData.key,currentValue)}
        }}
    }
}
