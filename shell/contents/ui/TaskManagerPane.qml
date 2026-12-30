// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts

ColumnLayout {
    id: root
    property var taskData: ({groups: []})
    property var startupData: ({items: []})
    property var metrics: ({})
    property bool active: visible
    property var shown: []
    property string sortMode:"cpu"
    property bool ascending:false
    property string extraMode:"none"
    readonly property bool resourceEnabled:extraMode!=="none"&&active&&visible&&tabs.currentIndex===0
    property string filterMode:"all"
    readonly property var sortKeys:["cpu","rss_kib","gpu_peak","read_bytes_sec","write_bytes_sec","pid","name"]
    readonly property var extraKeys:["gpu_peak","read_bytes_sec","write_bytes_sec","none"]
    readonly property string extraTitle:extraMode==="gpu_peak"?"GPU":extraMode==="read_bytes_sec"?i18n("Чтение диска"):i18n("Запись на диск")
    function extraValue(rows){
        if(extraMode==="gpu_peak")return peakMetric(rows)
        return sumMetric(rows,extraMode)
    }
    function peakMetric(rows){const v=rows.map(p=>p.gpu_peak).filter(x=>Number.isFinite(x)&&x>=0);return v.length?Math.max(...v):null}
    function extraText(value){return extraMode==="gpu_peak"?percent(value):rate(value)}
    function sortValue(g){const rows=g.processes||[];if(sortMode==="pid")return rows[0]?.pid??null;if(sortMode==="gpu_peak")return peakMetric(rows);return sumMetric(rows,sortMode)}

    property var expanded: ({})
    property var selected: null
    property var startupSelected: null
    property string resultMessage: ""
    property var histories: ({})
    property color accent: "#a88bff"
    signal refreshRequested()
    signal resourceRefreshRequested()
    function refreshList(){if(resourceEnabled)resourceRefreshRequested();else refreshRequested()}
    function chooseExtra(mode){
        if(!extraKeys.includes(mode)||extraMode===mode)return
        extraMode=mode
        if(mode==="none"){if(extraKeys.includes(sortMode))sortMode="cpu";if(filterMode==="gpu")filterMode="all";updateRows(true)}
        if(active&&visible&&tabs.currentIndex===0)Qt.callLater(()=>{if(active&&visible&&tabs.currentIndex===0)refreshList()})
    }
    signal startupsRequested()
    signal nativeStartupsRequested()
    signal terminateRequested(int pid, string start)
    signal startupSetRequested(string token, string state)
    spacing: 8

    ThemePalette { id: colors }
    // One logical table geometry for headers, group rows and nested process rows.
    // FontMetrics reflects the actual selected font and user text scale; Qt handles DPR.
    FontMetrics { id: columnFont; font.family:colors.fontFamily; font.pixelSize:colors.px(12) }
    readonly property real columnGap: colors.unit(6)
    readonly property real actionColumn: Math.max(colors.unit(34),Math.ceil(columnFont.advanceWidth("×")+colors.unit(20)))
    readonly property var metricColumns: {
        // Observe typeface/size changes even when the data model is unchanged.
        const fontFamily=columnFont.font.family, fontSize=columnFont.font.pixelSize
        let cpu=Math.max(colors.unit(62),columnFont.advanceWidth("CPU"))
        let ram=Math.max(colors.unit(89),columnFont.advanceWidth("RAM"))
        let extra=Math.max(colors.unit(65),columnFont.advanceWidth(extraTitle))
        // Measure both group totals and every process, even collapsed ones. Expanding
        // or filtering a group must not move the column boundaries.
        for(const g of shown) {
            const rows=Array.isArray(g.processes)?g.processes:[]
            cpu=Math.max(cpu,columnFont.advanceWidth(percent(sumMetric(rows,"cpu"))))
            ram=Math.max(ram,columnFont.advanceWidth(rss(sumMetric(rows,"rss_kib"))))
            if(extraMode!=="none")extra=Math.max(extra,columnFont.advanceWidth(extraText(extraValue(rows))))
            for(const p of rows) {
                cpu=Math.max(cpu,columnFont.advanceWidth(percent(p.cpu)))
                ram=Math.max(ram,columnFont.advanceWidth(rss(p.rss_kib)))
                if(extraMode!=="none")extra=Math.max(extra,columnFont.advanceWidth(extraText(p[extraMode])))
            }
        }
        return {cpu:Math.ceil(cpu+colors.unit(4)),ram:Math.ceil(ram+colors.unit(4)),extra:Math.ceil(extra+colors.unit(4))}
    }
    readonly property bool stackedRows: processScroll.usableWidth <
        colors.unit(116)+metricColumns.cpu+metricColumns.ram+actionColumn+3*columnGap+(extraMode!=="none"?metricColumns.extra+columnGap:0)
    function sumMetric(rows,key) {
        return rows.length&&rows.every(p=>Number.isFinite(p[key])&&p[key]>=0)?
            rows.reduce((sum,p)=>sum+p[key],0):null
    }
    function groups() { return taskData && Array.isArray(taskData.groups) ? taskData.groups : [] }
    function updateRows(force) {
        if (rowHover.hovered && !force) return
        shown=groups().map(g=>({g:g,value:sortMode==="name"?null:sortValue(g)})).sort((a,b)=>{
            if(sortMode==="name")return (ascending?1:-1)*a.g.name.localeCompare(b.g.name)||a.g.key.localeCompare(b.g.key)
            const av=a.value,bv=b.value,an=Number.isFinite(av),bn=Number.isFinite(bv)
            if(an!==bn)return an?-1:1 // missing values always last, never treated as zero
            return (an?(ascending?av-bv:bv-av):0)||a.g.name.localeCompare(b.g.name)||a.g.key.localeCompare(b.g.key)
        }).map(x=>x.g)
    }
    function rate(v) { return !Number.isFinite(v)||v<0 ? "—" : (v / 1048576).toFixed(2) + " MiB/s" }
    function percent(v) { return Number.isFinite(v)&&v>=0 ? Number(v).toFixed(1) + "%" : "—" }
    function rss(v) { return Number.isFinite(v)&&v>=0 ? (v / 1024).toFixed(1) + " MiB" : "—" }
    function matches(p) {
        let q = query.text.trim().toLowerCase()
        return !q || p.name.toLowerCase().includes(q) || String(p.pid).includes(q)
    }
    function groupMatches(g) {
        const rows=g.processes||[]
        if(filterMode==="grouped"&&rows.length<2||filterMode==="single"&&rows.length!==1||filterMode==="gpu"&&peakMetric(rows)===null)return false
        return rows.some(p => matches(p))
    }
    function toggle(k) {
        let e = Object.assign({}, expanded)
        e[k] = !e[k]; expanded = e
    }
    function sampleHistory() {
        let h = Object.assign({}, histories)
        for (let key of ["cpu", "ram", "gpu", "disk_read_bytes_sec", "disk_write_bytes_sec", "rx_bytes_sec", "tx_bytes_sec"]) {
            let v = metrics[key], previous = (h[key] || []).slice(-29)
            previous.push(v === undefined || v === null || !isFinite(v) ? null : Number(v))
            h[key] = previous
        }
        histories = h
    }
    onTaskDataChanged: updateRows(false)
    onMetricsChanged: if (active) sampleHistory()
    onActiveChanged: if (active) { refreshRequested(); startupsRequested(); updateRows(true) }
    Component.onCompleted: if (active) { updateRows(true); refreshRequested(); startupsRequested() }

    Timer {
        interval: 2000; repeat: true; running: root.active && root.visible && tabs.currentIndex === 0
        onTriggered: root.refreshList()
    }
    RowLayout {Layout.minimumWidth:0;
        Layout.fillWidth: true
        Text {Layout.minimumWidth:0;wrapMode:Text.WrapAtWordBoundaryOrAnywhere;font.family:colors.fontFamily; text: i18n("Диспетчер задач"); color: colors.fg; font.bold: true; font.pixelSize:colors.px(17); Layout.fillWidth: true }
        GlassButton { text: i18n("Обновить"); onClicked: tabs.currentIndex === 0 ? root.refreshList() : root.startupsRequested() }
    }
    ActionFlow {Layout.minimumWidth:0;
        Layout.fillWidth: true
        id: tabs
        property int currentIndex: 0
        ActionButton {  text: i18n("Процессы"); onClicked: tabs.currentIndex = 0 }
        ActionButton {  text: i18n("Ресурсы"); onClicked: tabs.currentIndex = 1 }
        ActionButton {  text: i18n("Автозапуск"); onClicked: { tabs.currentIndex = 2; root.startupsRequested() } }
    }
    ColumnLayout {Layout.minimumWidth:0;
        visible: tabs.currentIndex === 0; Layout.fillWidth: true; Layout.fillHeight: true
        GlassField {
            id: query; placeholderText: i18n("Поиск по имени или PID…")
            Layout.fillWidth: true
            onTextChanged: root.updateRows(true)
        }
        RowLayout{Layout.minimumWidth:0;Layout.fillWidth:true;Text{Layout.minimumWidth:0;wrapMode:Text.WrapAtWordBoundaryOrAnywhere;font.family:colors.fontFamily;Layout.fillWidth:true;color:colors.muted;text:i18n("Сортировка")}
          SmoothComboBox{Layout.minimumWidth:0;model:["CPU","RAM","GPU",i18n("Чтение диска"),i18n("Запись на диск"),"PID",i18n("Имя")];currentIndex:Math.max(0,root.sortKeys.indexOf(root.sortMode));onActivated:{root.sortMode=root.sortKeys[currentIndex];root.ascending=root.sortMode==="name"||root.sortMode==="pid";if(root.extraKeys.includes(root.sortMode))root.chooseExtra(root.sortMode);root.updateRows(true)}}
          GlassButton{text:root.ascending?"↑":"↓";QQC2.ToolTip.visible:hovered;QQC2.ToolTip.text:root.ascending?i18n("По возрастанию"):i18n("По убыванию");onClicked:{root.ascending=!root.ascending;root.updateRows(true)}}
        }
        RowLayout{Layout.minimumWidth:0;Layout.fillWidth:true
          SmoothComboBox{Layout.minimumWidth:0;Layout.fillWidth:true;model:[i18n("Все процессы"),i18n("Группы приложений"),i18n("Одиночные процессы"),i18n("С данными GPU")];currentIndex:Math.max(0,["all","grouped","single","gpu"].indexOf(root.filterMode));onActivated:{root.filterMode=["all","grouped","single","gpu"][currentIndex];if(root.filterMode==="gpu")root.chooseExtra("gpu_peak");root.updateRows(true)}}
          SmoothComboBox{Layout.minimumWidth:0;Layout.fillWidth:true;model:["GPU",i18n("Чтение диска"),i18n("Запись на диск"),i18n("Без доп. столбца")];currentIndex:Math.max(0,root.extraKeys.indexOf(root.extraMode));onActivated:root.chooseExtra(root.extraKeys[currentIndex])}
        }
        SmoothScrollView {
            id: processScroll
            Layout.fillWidth:true; Layout.fillHeight:true; Layout.preferredHeight:356
            HoverHandler { id: rowHover; onHoveredChanged: if (!hovered) root.updateRows(false) }
            ColumnLayout {
                // Header is inside the same viewport and exact usable width as every
                // row, so a visible scrollbar cannot shift only the data columns.
                width:processScroll.usableWidth; spacing:5
                RowLayout {
                    Layout.minimumWidth:0;Layout.fillWidth:true;spacing:root.columnGap
                    Text {font.family:colors.fontFamily;font.pixelSize:colors.px(12);color:colors.muted;text:i18n("Группа / процесс");Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WrapAtWordBoundaryOrAnywhere}
                    Text {
                        objectName:"taskHeaderCpu";visible:!root.stackedRows
                        font.family:colors.fontFamily;font.pixelSize:colors.px(12);color:colors.muted;text:"CPU"
                        Layout.minimumWidth:root.metricColumns.cpu;Layout.preferredWidth:root.metricColumns.cpu;Layout.maximumWidth:root.metricColumns.cpu
                        horizontalAlignment:Text.AlignRight;textFormat:Text.PlainText
                    }
                    Text {
                        objectName:"taskHeaderRam";visible:!root.stackedRows
                        font.family:colors.fontFamily;font.pixelSize:colors.px(12);color:colors.muted;text:"RAM"
                        Layout.minimumWidth:root.metricColumns.ram;Layout.preferredWidth:root.metricColumns.ram;Layout.maximumWidth:root.metricColumns.ram
                        horizontalAlignment:Text.AlignRight;textFormat:Text.PlainText
                    }
                    Text {objectName:"taskHeaderExtra";visible:!root.stackedRows&&root.extraMode!=="none";font.family:colors.fontFamily;font.pixelSize:colors.px(12);color:colors.muted;text:root.extraTitle;Layout.minimumWidth:root.metricColumns.extra;Layout.preferredWidth:root.metricColumns.extra;Layout.maximumWidth:root.metricColumns.extra;horizontalAlignment:Text.AlignRight;textFormat:Text.PlainText}
                    Item {visible:!root.stackedRows;Layout.minimumWidth:root.actionColumn;Layout.preferredWidth:root.actionColumn;Layout.maximumWidth:root.actionColumn}
                }
                Repeater {
                    model:root.shown.filter(g=>root.groupMatches(g))
                    ColumnLayout {
                        id:group
                        required property var modelData
                        Layout.minimumWidth:0;Layout.fillWidth:true;spacing:3
                        readonly property var processes:modelData.processes
                        readonly property bool opened:root.expanded[modelData.key]||query.text.trim().length>0
                        readonly property string cpuText:root.percent(root.sumMetric(processes,"cpu"))
                        readonly property string ramText:root.rss(root.sumMetric(processes,"rss_kib"))
                        readonly property string extra:root.extraText(root.extraValue(processes))
                        RowLayout {
                            Layout.minimumWidth:0;Layout.fillWidth:true;spacing:root.columnGap
                            GlassButton {
                                text:(group.opened?"▾ ":"▸ ")+group.modelData.name+" ("+group.processes.length+")";compactLabel:true;leadingLabel:true
                                Layout.minimumWidth:0;Layout.fillWidth:true
                                onClicked:root.toggle(group.modelData.key)
                            }
                            Text {
                                objectName:"taskGroupCpu";visible:!root.stackedRows
                                font.family:colors.fontFamily;font.pixelSize:colors.px(12);color:colors.fg;text:group.cpuText
                                Layout.minimumWidth:root.metricColumns.cpu;Layout.preferredWidth:root.metricColumns.cpu;Layout.maximumWidth:root.metricColumns.cpu
                                horizontalAlignment:Text.AlignRight;textFormat:Text.PlainText
                            }
                            Text {
                                objectName:"taskGroupRam";visible:!root.stackedRows
                                font.family:colors.fontFamily;font.pixelSize:colors.px(12);color:colors.fg;text:group.ramText
                                Layout.minimumWidth:root.metricColumns.ram;Layout.preferredWidth:root.metricColumns.ram;Layout.maximumWidth:root.metricColumns.ram
                                horizontalAlignment:Text.AlignRight;textFormat:Text.PlainText
                            }
                            Text {objectName:"taskGroupExtra";visible:!root.stackedRows&&root.extraMode!=="none";font.family:colors.fontFamily;font.pixelSize:colors.px(12);color:colors.fg;text:group.extra;Layout.minimumWidth:root.metricColumns.extra;Layout.preferredWidth:root.metricColumns.extra;Layout.maximumWidth:root.metricColumns.extra;horizontalAlignment:Text.AlignRight;textFormat:Text.PlainText}
                            Item {visible:!root.stackedRows;Layout.minimumWidth:root.actionColumn;Layout.preferredWidth:root.actionColumn;Layout.maximumWidth:root.actionColumn}
                        }
                        TaskMetricStack {
                            visible:root.stackedRows;Layout.fillWidth:true;Layout.minimumWidth:0
                            cpuText:group.cpuText;ramText:group.ramText;extraTitle:root.extraMode==="none"?"":root.extraTitle;extraText:group.extra;valueColor:colors.fg
                        }
                        Repeater {
                            model:group.opened?group.processes.filter(p=>root.matches(p)):[]
                            ColumnLayout {
                                required property var modelData
                                Layout.minimumWidth:0;Layout.fillWidth:true;spacing:2
                                RowLayout {
                                    Layout.minimumWidth:0;Layout.fillWidth:true;spacing:root.columnGap
                                    AdaptiveText {
                                        Layout.minimumWidth:0;Layout.fillWidth:true;Layout.leftMargin:root.stackedRows?0:colors.unit(12)
                                        font.family:colors.fontFamily;font.pixelSize:colors.px(12);text:modelData.name+" · "+modelData.pid
                                        color:colors.fg;elide:Text.ElideRight;textFormat:Text.PlainText
                                    }
                                    Text {
                                        objectName:"taskProcessCpu";visible:!root.stackedRows
                                        font.family:colors.fontFamily;font.pixelSize:colors.px(12);text:root.percent(modelData.cpu);color:colors.muted
                                        Layout.minimumWidth:root.metricColumns.cpu;Layout.preferredWidth:root.metricColumns.cpu;Layout.maximumWidth:root.metricColumns.cpu
                                        horizontalAlignment:Text.AlignRight;textFormat:Text.PlainText
                                    }
                                    Text {
                                        objectName:"taskProcessRam";visible:!root.stackedRows
                                        font.family:colors.fontFamily;font.pixelSize:colors.px(12);text:root.rss(modelData.rss_kib);color:colors.muted
                                        Layout.minimumWidth:root.metricColumns.ram;Layout.preferredWidth:root.metricColumns.ram;Layout.maximumWidth:root.metricColumns.ram
                                        horizontalAlignment:Text.AlignRight;textFormat:Text.PlainText
                                    }
                                    Text {objectName:"taskProcessExtra";visible:!root.stackedRows&&root.extraMode!=="none";font.family:colors.fontFamily;font.pixelSize:colors.px(12);color:colors.muted;text:root.extraText(modelData[root.extraMode]);Layout.minimumWidth:root.metricColumns.extra;Layout.preferredWidth:root.metricColumns.extra;Layout.maximumWidth:root.metricColumns.extra;horizontalAlignment:Text.AlignRight;textFormat:Text.PlainText}
                                    GlassButton {
                                        text:"×";enabled:modelData.can_terminate===true
                                        Layout.minimumWidth:root.actionColumn;Layout.preferredWidth:root.actionColumn;Layout.maximumWidth:root.actionColumn
                                        QQC2.ToolTip.visible:hovered
                                        QQC2.ToolTip.text:enabled?i18n("Завершить выбранный процесс"):i18n("Системный или непроверенный процесс")
                                        onClicked:{root.selected=modelData;confirm.visible=true}
                                    }
                                }
                                TaskMetricStack {
                                    visible:root.stackedRows;Layout.fillWidth:true;Layout.minimumWidth:0
                                    cpuText:root.percent(modelData.cpu);ramText:root.rss(modelData.rss_kib);extraTitle:root.extraMode==="none"?"":root.extraTitle;extraText:root.extraText(modelData[root.extraMode]);valueColor:colors.muted
                                }
                            }
                        }
                    }
                }
                Text {
                    Layout.minimumWidth:0;Layout.fillWidth:true;wrapMode:Text.WrapAtWordBoundaryOrAnywhere
                    font.family:colors.fontFamily;visible:root.shown.filter(g=>root.groupMatches(g)).length===0
                    color:colors.muted;text:i18n("Нет подходящих процессов")
                }
            }
        }
        Rectangle {
            id: confirm; visible: false; color: colors.surface; radius: 12; border.color: colors.border
            Layout.fillWidth: true; implicitHeight: confirmContents.implicitHeight + 20
            ColumnLayout {
                id: confirmContents; anchors.fill: parent; anchors.margins: 10
                Text {Layout.minimumWidth:0;font.family:colors.fontFamily;
                    Layout.fillWidth: true; wrapMode: Text.WordWrap; color: colors.fg; textFormat: Text.PlainText
                    text: root.selected ? i18n("Завершить процесс") + " " + root.selected.name + " (PID " + root.selected.pid + ")? " + i18n("Несохранённые данные могут быть потеряны. Отправляется только мягкий SIGTERM.") : ""
                }
                RowLayout {Layout.minimumWidth:0;
                    Layout.fillWidth: true
                    GlassButton { text: i18n("Отмена"); Layout.fillWidth: true; onClicked: { confirm.visible = false; root.selected = null } }
                    GlassButton {
                        text: i18n("Завершить"); Layout.fillWidth: true
                        onClicked: {
                            if (root.selected && root.selected.can_terminate)
                                root.terminateRequested(root.selected.pid, String(root.selected.start))
                            confirm.visible = false; root.selected = null
                        }
                    }
                }
            }
        }
        Text {Layout.minimumWidth:0;font.family:colors.fontFamily; Layout.fillWidth: true; visible: root.resultMessage.length > 0; text: root.resultMessage; color: colors.muted; wrapMode: Text.WordWrap; textFormat: Text.PlainText }
        Text {Layout.minimumWidth:0;font.family:colors.fontFamily; Layout.fillWidth: true; color: colors.muted; wrapMode: Text.WordWrap; text: i18n("Только процессы текущего пользователя. Защищённые и неподтверждённые процессы недоступны для завершения. CPU — доля общей мощности системы; RAM может включать общие страницы.") }
        Text {visible:root.extraMode!=="none";Layout.minimumWidth:0;Layout.fillWidth:true;font.family:colors.fontFamily;color:colors.muted;wrapMode:Text.WordWrap;text:i18n("GPU — пик наблюдаемой активности DRM-клиента, не сумма по приложению. Общие клиенты, неподдерживаемые драйверы и недоступные счётчики — «—». Диск — только счётчики чтения и записи в хранилище; сеть по процессам недоступна.")}
    }
    QQC2.ScrollView {
        Layout.fillWidth: true; Layout.fillHeight: true; Layout.preferredHeight: 370
        visible: tabs.currentIndex === 1; clip: true
        ColumnLayout {
            width: parent.width
            Repeater {
                model: [
                    {key:"cpu", name:"CPU", units:"%"},
                    {key:"ram", name:"RAM", units:"%"},
                    {key:"gpu", name:"GPU", units:"%"},
                    {key:"disk_read_bytes_sec", name:i18n("Диск · чтение"), units:"rate"},
                    {key:"disk_write_bytes_sec", name:i18n("Диск · запись"), units:"rate"},
                    {key:"rx_bytes_sec", name:i18n("Сеть · приём"), units:"rate"},
                    {key:"tx_bytes_sec", name:i18n("Сеть · отправка"), units:"rate"}
                ]
                ColumnLayout {Layout.minimumWidth:0;
                    id: chart
                    required property var modelData
                    Layout.fillWidth: true
                    property var values: root.histories[modelData.key] || []
                    RowLayout {
                        Text {Layout.minimumWidth:0;wrapMode:Text.WrapAtWordBoundaryOrAnywhere;font.family:colors.fontFamily; Layout.fillWidth: true; text: chart.modelData.name; color: colors.fg }
                        Text {font.family:colors.fontFamily; color: colors.muted; text: chart.modelData.units === "%" ? root.percent(root.metrics[chart.modelData.key]) : root.rate(root.metrics[chart.modelData.key]) }
                    }
                    Row {
                        Layout.fillWidth: true; spacing: 2; height: 33
                        Repeater {
                            model: chart.values
                            Rectangle {
                                required property var modelData
                                property real highest: chart.modelData.units === "%" ? 100 : Math.max(1, ...chart.values.filter(v=>v !== null))
                                width: Math.max(2, (parent.width - 58)/30); height: 33; radius: 3; color: colors.border
                                Rectangle {
                                    anchors.bottom: parent.bottom; width: parent.width
                                    height: modelData === null ? 0 : Math.max(1, parent.height * modelData / parent.highest)
                                    color: root.accent; radius: 3
                                }
                            }
                        }
                    }
                }
            }
            Text {Layout.minimumWidth:0;font.family:colors.fontFamily; Layout.fillWidth: true; color: colors.muted; wrapMode: Text.WordWrap; text: i18n("Нет данных = «—». Для скорости передачи шкала автоматически подстраивается к истории.") }
        }
    }
    ColumnLayout {Layout.minimumWidth:0;
        visible: tabs.currentIndex === 2; Layout.fillWidth: true; Layout.fillHeight: true
        GlassButton { text: i18n("Открыть настройки автозапуска KDE"); Layout.fillWidth: true; onClicked: root.nativeStartupsRequested() }
        Text {Layout.minimumWidth:0;font.family:colors.fontFamily; Layout.fillWidth: true; color: colors.muted; wrapMode: Text.WordWrap; text: i18n("Переключатели записей пользователя изменяют только флаг Hidden. Фактический запуск зависит и от других условий. Системные записи и сценарии запуска управляются в штатном редакторе KDE.") }
        QQC2.ScrollView {
            Layout.fillWidth: true; Layout.fillHeight: true; Layout.preferredHeight: 350; clip: true
            ColumnLayout {
                width: parent.width
                Repeater {
                    model: root.startupData && Array.isArray(root.startupData.items) ? root.startupData.items : []
                    RowLayout {Layout.minimumWidth:0;
                        required property var modelData
                        Layout.fillWidth: true
                        AdaptiveText {Layout.minimumWidth:0;font.family:colors.fontFamily; Layout.fillWidth: true; color: colors.fg; text: modelData.name; textFormat: Text.PlainText; elide: Text.ElideRight }
                        QQC2.Switch {
                            visible: modelData.custom === true && typeof modelData.token === "string"
                            checked: !modelData.hidden
                            text: modelData.hidden ? i18n("Скрыта") : i18n("Разрешена")
                            onClicked: {
                                // The button is only a request. Restore the verified state until confirmation and backend refresh.
                                checked = !modelData.hidden
                                root.startupSelected = modelData
                                startupConfirm.visible = true
                            }
                        }
                        Text {font.family:colors.fontFamily; visible: modelData.custom !== true; color: colors.muted; text: modelData.hidden ? i18n("Скрыта") : i18n("Запись есть") }
                    }
                }
            }
        }
        Rectangle {
            id: startupConfirm; visible: false; color: colors.surface; radius: 12; border.color: colors.border
            Layout.fillWidth: true; implicitHeight: startupConfirmContents.implicitHeight + 20
            ColumnLayout {
                id: startupConfirmContents; anchors.fill: parent; anchors.margins: 10
                Text {Layout.minimumWidth:0;font.family:colors.fontFamily;
                    Layout.fillWidth: true; wrapMode: Text.WordWrap; color: colors.fg; textFormat: Text.PlainText
                    text: root.startupSelected ? (root.startupSelected.hidden ? i18n("Разрешить запись автозапуска") : i18n("Скрыть запись автозапуска")) + " «" + root.startupSelected.name + "»? " + i18n("Будет изменён только флаг Hidden, исходный файл сохранится в закрытой резервной копии.") : ""
                }
                RowLayout {Layout.minimumWidth:0;
                    Layout.fillWidth: true
                    GlassButton { text: i18n("Отмена"); Layout.fillWidth: true; onClicked: { startupConfirm.visible = false; root.startupSelected = null } }
                    GlassButton {
                        text: i18n("Подтвердить"); Layout.fillWidth: true
                        onClicked: {
                            if (root.startupSelected && root.startupSelected.custom === true && /^[0-9a-f]{16}$/.test(root.startupSelected.token))
                                root.startupSetRequested(root.startupSelected.token, root.startupSelected.hidden ? "allowed" : "hidden")
                            startupConfirm.visible = false; root.startupSelected = null
                        }
                    }
                }
            }
        }
        Text {Layout.minimumWidth:0;font.family:colors.fontFamily; Layout.fillWidth: true; visible: root.resultMessage.length > 0; text: root.resultMessage; color: colors.muted; wrapMode: Text.WordWrap; textFormat: Text.PlainText }
    }
}
