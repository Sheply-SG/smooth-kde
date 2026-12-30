// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Layouts
import "IslandGroupLogic.js" as Groups
ColumnLayout {
    id:pane
    Layout.fillWidth:true;Layout.minimumWidth:0
    ThemePalette{id:colors}
    property bool grouped:false
    property bool vertical:false
    property var order:[]
    property var catalog:[]
    property var groups:({start:[],middle:[],end:[]})
    signal modeChangedByUser(bool enabled)
    signal groupChangedByUser(string key,string zone)
    signal presetRequested(string mode)
    SmoothCheckBox{Layout.fillWidth:true;text:i18n("Размещать островки по трём группам");checked:pane.grouped;onToggled:pane.modeChangedByUser(checked)}
    Text{visible:pane.grouped;Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WordWrap;font.family:colors.fontFamily;color:colors.muted;font.pixelSize:colors.px(11);text:i18n("Крайние группы у границ панели, средняя по центру. Когда места мало, группы сближаются, а часть второстепенных островков временно скрывается. Обычный порядок сохраняется.")}
    ActionFlow{visible:pane.grouped;Layout.fillWidth:true
        ActionButton{text:i18n("Все по центру");onClicked:pane.presetRequested("middle")}
        ActionButton{text:i18n("Как в Windows");onClicked:pane.presetRequested("windows")}
    }
    Repeater{
        model:pane.grouped?pane.order:[]
        RowLayout{
            required property string modelData
            Layout.fillWidth:true;Layout.minimumWidth:0
            Text{Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WordWrap;text:pane.catalog.find(x=>x.key===modelData)?.label??modelData;font.family:colors.fontFamily;color:colors.fg}
            SmoothComboBox{
                Layout.fillWidth:true;textRole:"label";valueRole:"key";model:[{key:"start",label:pane.vertical?i18n("Сверху"):i18n("Слева")},{key:"middle",label:i18n("По центру")},{key:"end",label:pane.vertical?i18n("Снизу"):i18n("Справа")}]
                currentIndex:Math.max(0,indexOfValue(Groups.zone(pane.groups,modelData)))
                onActivated:pane.groupChangedByUser(modelData,currentValue)
            }
        }
    }
}
