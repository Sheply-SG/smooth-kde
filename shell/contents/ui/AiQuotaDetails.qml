// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Layouts
import "AiQuotaLogic.js" as Quota
ColumnLayout{
    id:pane
    property var plans:[]
    property bool grouped:false
    property string detailMode:"current"
    property string countMode:"left"
    property color accent:"#a88bff"
    readonly property var visiblePlans:Quota.panel(plans,grouped)
    ThemePalette{id:colors}
    Repeater{model:pane.visiblePlans;ColumnLayout{
        id:planCard
        required property int index
        required property var modelData
        property var plan:modelData
        Layout.fillWidth:true;Layout.minimumWidth:0
        Text{Layout.fillWidth:true;visible:pane.grouped&&(planCard.index===0||pane.visiblePlans[planCard.index-1]?.groupKey!==planCard.plan.groupKey);text:planCard.plan.groupLabel;textFormat:Text.PlainText;font.family:colors.fontFamily;color:colors.muted;font.bold:true;wrapMode:Text.WordWrap}
        RowLayout{Layout.fillWidth:true;Layout.minimumWidth:0
            AiQuotaMark{provider:planCard.plan.provider;label:planCard.plan.label;ink:colors.fg;visible:pane.detailMode!=="current";Layout.preferredWidth:18;Layout.preferredHeight:18}
            AdaptiveText{Layout.fillWidth:true;Layout.minimumWidth:0;font.family:colors.fontFamily;text:planCard.plan.label+(planCard.plan.origin==="status"?" · "+planCard.plan.maker:"");textFormat:Text.PlainText;color:colors.fg;font.bold:true;elide:Text.ElideRight}
        }
        Text{Layout.fillWidth:true;Layout.minimumWidth:0;font.family:colors.fontFamily;visible:planCard.plan.sessions?.available===true;text:planCard.plan.sessions?.stale?i18n("Статус устарел"):i18n("Работают %1 · ожидают %2 · завершили %3",planCard.plan.sessions?.working??0,planCard.plan.sessions?.waiting??0,planCard.plan.sessions?.done??0);color:colors.muted;wrapMode:Text.WordWrap}
        AdaptiveText{Layout.fillWidth:true;visible:!!planCard.plan.balance;text:planCard.plan.balance?i18n("Баланс по экспорту: %1",Quota.balanceText(planCard.plan.balance,Qt.locale())):"";textFormat:Text.PlainText;color:planCard.plan.balance?.amount<=0?colors.warningText:colors.fg;wrapMode:Text.WordWrap}
        Text{visible:!!planCard.plan.balance&&planCard.plan.balanceObserved!==null;Layout.fillWidth:true;wrapMode:Text.WordWrap;font.family:colors.fontFamily;color:colors.muted;text:visible?i18n("Наблюдение: %1",Qt.formatDateTime(new Date(planCard.plan.balanceObserved*1000),"dd.MM HH:mm")):""}
        Repeater{model:planCard.plan.windows;ColumnLayout{
            required property var modelData
            Layout.fillWidth:true;Layout.minimumWidth:0
            readonly property bool oldBar:pane.detailMode==="current"&&pane.countMode==="left"&&planCard.plan.origin!=="status"
            MetricBar{visible:parent.oldBar;label:modelData.label;value:modelData.left===null?null:100-modelData.left;accent:pane.accent;Layout.fillWidth:true}
            RowLayout{visible:!parent.oldBar;Layout.fillWidth:true;Layout.minimumWidth:0
                AiQuotaDisplayRing{amounts:[{value:Quota.value(modelData,pane.countMode),left:modelData.left}];showNumber:true;accent:pane.accent;Layout.preferredWidth:32;Layout.preferredHeight:32}
                AdaptiveText{Layout.fillWidth:true;Layout.minimumWidth:0;text:(modelData.label?modelData.label+" · ":"")+(Number.isFinite(Quota.value(modelData,pane.countMode))?(pane.countMode==="used"?i18n("Израсходовано %1%",Math.round(Quota.value(modelData,pane.countMode))):i18n("Осталось %1%",Math.round(modelData.left))):i18n("Нет актуальных данных"));textFormat:Text.PlainText;color:colors.fg;elide:Text.ElideRight}
            }
            Text{visible:modelData.reset!==null;text:modelData.reset!==null?i18n("Сброс: %1",Qt.formatDateTime(new Date(modelData.reset*1000),"dd.MM HH:mm")):"";font.family:colors.fontFamily;color:colors.muted}
            Text{Layout.fillWidth:true;Layout.minimumWidth:0;visible:modelData.pace!==null&&modelData.projected!==null;text:visible?i18n("Скорость %1%/ч · прогноз к сбросу %2%",modelData.pace.toFixed(1),Math.round(modelData.projected)):"";color:colors.muted;font.family:colors.fontFamily;wrapMode:Text.WordWrap}
            Text{Layout.fillWidth:true;Layout.minimumWidth:0;visible:modelData.exhaustion!==null;text:visible?i18n("Примерное исчерпание: %1",Qt.formatDateTime(new Date(modelData.exhaustion*1000),"dd.MM HH:mm")):"";color:colors.warningText;font.family:colors.fontFamily;wrapMode:Text.WordWrap}
        }}
    }}
}
