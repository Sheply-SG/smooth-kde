// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Layouts
ColumnLayout{
    id:pane
    ThemePalette{id:colors}
    property bool expanded:false
    property string meterMode:"full"
    property string gpuMode:"load"
    property string gpuDevice:""
    property var gpuDevices:[]
    property string batteryMode:"always"
    property var flags:({})
    signal meterChangedByUser(string value)
    signal gpuChangedByUser(string value)
    signal gpuDeviceChangedByUser(string value)
    signal batteryChangedByUser(string value)
    signal flagChangedByUser(string key,bool value)
    // Qt's native indexOfValue() may run before a lazy ComboBox model has
    // populated. Resolve the index from the actual JS choices, then reassert
    // the external selection after native model/count changes. The single-shot
    // timer belongs to the lazy control and cannot outlive its Loader.
    component StatusChoice: SmoothComboBox {
        id: choice
        property var options: []
        property string selectedKey: ""
        signal chosen(string value)
        textRole: "label"
        valueRole: "key"
        model: options
        readonly property int desiredIndex: Math.max(0,options.findIndex(row=>row.key===selectedKey))
        currentIndex: desiredIndex
        function reconcile() {
            if(count>0&&desiredIndex<count&&currentIndex!==desiredIndex)currentIndex=desiredIndex
        }
        function queueReconcile(){if(reconcileTimer)reconcileTimer.restart()}
        Timer{id:reconcileTimer;interval:0;repeat:false;onTriggered:choice.reconcile()}
        Component.onCompleted:queueReconcile()
        onDesiredIndexChanged:queueReconcile()
        onModelChanged:queueReconcile()
        onCountChanged:queueReconcile()
        onActivated:index=>{
            const row=options[index]
            if(row&&typeof row.key==="string"&&valueAt(index)===row.key)chosen(row.key)
            queueReconcile()
        }
    }
    GlassButton{Layout.fillWidth:true;leadingLabel:true;text:(pane.expanded?"▾ ":"▸ ")+i18n("Индикаторы панели и часы");onClicked:pane.expanded=!pane.expanded}
    Loader{active:pane.expanded;visible:active;Layout.fillWidth:true;Layout.minimumWidth:0
        sourceComponent:ColumnLayout{
            RowLayout{Layout.fillWidth:true;Layout.minimumWidth:0
                Text{Layout.fillWidth:true;Layout.minimumWidth:0;text:i18n("Вид показателей");color:colors.fg;wrapMode:Text.WordWrap}
                StatusChoice{objectName:"statusMeterChoice";Layout.maximumWidth:Math.max(105,pane.width*.6);options:[{label:i18n("Полный"),key:"full"},{label:i18n("Компактный"),key:"compact"},{label:i18n("Только число"),key:"number"}];selectedKey:pane.meterMode;onChosen:v=>pane.meterChangedByUser(v)}
            }
            RowLayout{Layout.fillWidth:true;Layout.minimumWidth:0
                Text{Layout.fillWidth:true;Layout.minimumWidth:0;text:"GPU";color:colors.fg}
                StatusChoice{objectName:"statusGpuChoice";Layout.maximumWidth:Math.max(105,pane.width*.6);options:[{label:i18n("Нагрузка"),key:"load"},{label:i18n("Видеопамять"),key:"memory"},{label:i18n("Температура"),key:"temperature"}];selectedKey:pane.gpuMode;onChosen:v=>pane.gpuChangedByUser(v)}
            }
            RowLayout{Layout.fillWidth:true;Layout.minimumWidth:0
                Text{Layout.fillWidth:true;Layout.minimumWidth:0;text:i18n("Видеокарта");color:colors.fg;wrapMode:Text.WordWrap}
                StatusChoice{objectName:"statusDeviceChoice";Layout.maximumWidth:Math.max(105,pane.width*.6);options:pane.gpuDevices;selectedKey:pane.gpuDevice;onChosen:v=>pane.gpuDeviceChangedByUser(v)}
            }
            Text{Layout.fillWidth:true;Layout.minimumWidth:0;text:i18n("Нагрузка по умолчанию — максимум по видеокартам; память и температура — первая карта. «—» означает отсутствие данных.");color:colors.muted;wrapMode:Text.WordWrap}
            RowLayout{Layout.fillWidth:true;Layout.minimumWidth:0
                Text{Layout.fillWidth:true;Layout.minimumWidth:0;text:i18n("Процент батареи");color:colors.fg;wrapMode:Text.WordWrap}
                StatusChoice{objectName:"statusBatteryChoice";Layout.maximumWidth:Math.max(105,pane.width*.6);options:[{label:i18n("Всегда"),key:"always"},{label:i18n("При 20% и ниже"),key:"low"},{label:i18n("Никогда"),key:"never"}];selectedKey:pane.batteryMode;onChosen:v=>pane.batteryChangedByUser(v)}
            }
            Repeater{model:[{key:"statusClock",label:i18n("Время")},{key:"statusWeather",label:i18n("Погода рядом с часами")},{key:"statusNetwork",label:i18n("Значок сети рядом с часами")},{key:"statusSound",label:i18n("Значок звука рядом с часами")},{key:"statusBattery",label:i18n("Батарея рядом с часами")},{key:"statusBatteryWithWeather",label:i18n("Батарея одновременно с погодой")},{key:"statusMicrophone",label:i18n("Микрофон рядом с часами (при использовании)")},{key:"statusCamera",label:i18n("Камера рядом с часами (при использовании)")}]
                SmoothCheckBox{required property var modelData;Layout.fillWidth:true;text:modelData.label;checked:pane.flags[modelData.key]===true;onToggled:pane.flagChangedByUser(modelData.key,checked)}
            }
            Text{Layout.fillWidth:true;Layout.minimumWidth:0;text:i18n("Отдельные островки и предупреждения капсулы не скрываются этими переключателями. В узкой панели видны только помещающиеся значки.");color:colors.muted;wrapMode:Text.WordWrap}
        }
    }
}
