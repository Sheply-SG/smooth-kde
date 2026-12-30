// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import "GitHubSummaryLogic.js" as Summary
import "ScreenTimeLogic.js" as Dates

// Exact GraphQL calendar cells. Missing dates are blank, not zero contributions.
// Public recent events are a separately labelled fallback, never called contributions.
ColumnLayout {
    id:pane
    ThemePalette{id:colors}
    Layout.minimumWidth:0
    Layout.fillWidth:true
    property var calendar:({available:false})
    property var recentEvents:({available:false})
    property date now:new Date()
    readonly property var summary:calendarReady?Summary.summarize(calendar,Dates.dateKey(now)):null
    readonly property string profileUrl:calendarReady?Summary.profile(calendar.user):""
    property bool showUnavailable:false
    readonly property bool calendarReady:calendar.available===true && calendar.mode==="contribution_calendar" &&
        Number.isInteger(calendar.total) && calendar.total>=0 && Number.isInteger(calendar.week_count) &&
        calendar.week_count>=1 && calendar.week_count<=54 && Array.isArray(calendar.weeks)
    readonly property bool recentReady:recentEvents.available===true && Array.isArray(recentEvents.days)
    visible:calendarReady||recentReady||showUnavailable
    spacing:Kirigami.Units.smallSpacing
    function weekDays(index) {
        const w=(Array.isArray(calendar.weeks)?calendar.weeks:[]).find(x=>x&&x.index===index)
        return w&&Array.isArray(w.days)?w.days:[]
    }
    function dayAt(index,weekday) {
        const d=weekDays(index).find(x=>x&&x.weekday===weekday)
        return d&&Number.isInteger(d.count)&&d.count>=0&&Number.isInteger(d.level)&&d.level>=0&&d.level<=4&&
            typeof d.date==="string"&&/^\d{4}-\d{2}-\d{2}$/.test(d.date)?d:null
    }
    function tone(level) {
        if(level===0)return colors.tile
        return ["", "#9be9a8","#40c463","#30a14e","#216e39"][level]||"transparent"
    }
    readonly property var months: {
        const out=[];let last=""
        for(const week of (Array.isArray(calendar.weeks)?calendar.weeks:[])) {
            if(!week||!Number.isInteger(week.index))continue
            for(const day of (Array.isArray(week.days)?week.days:[])) {
                if(!day||typeof day.date!=="string"||!/^\d{4}-\d{2}-\d{2}$/.test(day.date))continue
                const m=day.date.slice(0,7)
                if(m!==last) {
                    const parts=m.split("-")
                    if(parts.length===2) {
                        const dt=new Date(Number(parts[0]),Number(parts[1])-1,1)
                        out.push({index:week.index,label:Qt.formatDate(dt,"MMM")})
                    }
                    last=m
                }
            }
        }
        // Two months may begin in the same week; don't overlap labels.
        return out.filter((v,i)=>i===0||v.index!==out[i-1].index)
    }
    Text {
        Layout.fillWidth:true;Layout.minimumWidth:0;visible:pane.calendarReady
        font.family:colors.fontFamily;color:colors.fg;font.bold:true
        text:i18n("GitHub · вклады: %1",pane.calendar.total??"—")
    }
    Text {
        Layout.fillWidth:true;Layout.minimumWidth:0;visible:pane.calendarReady
        font.family:colors.fontFamily;color:colors.muted;font.pixelSize:colors.px(10);wrapMode:Text.WordWrap
        text:i18n("Период: %1 — %2",pane.calendar.period_from??"—",pane.calendar.period_to??"—")
    }
    GridLayout {
        Layout.fillWidth:true;Layout.minimumWidth:0;visible:pane.calendarReady
        columns:width<colors.unit(290)?2:4
        columnSpacing:4;rowSpacing:4
        Repeater{
            model:pane.summary?[{label:i18n("Сегодня"),value:pane.summary.today.value,known:pane.summary.today.known,expected:1},
                {label:i18n("7 дней"),value:pane.summary.week.value,known:pane.summary.week.known,expected:7},
                {label:i18n("30 дней"),value:pane.summary.month.value,known:pane.summary.month.known,expected:30},
                {label:i18n("Серия"),value:pane.summary.streak.value,lower:pane.summary.streak.lowerBound}]:[]
            Rectangle{
                required property var modelData
                Layout.fillWidth:true;Layout.minimumWidth:0;Layout.preferredWidth:1
                Layout.preferredHeight:summaryCol.implicitHeight+12;radius:8;color:colors.tile;border.width:1;border.color:colors.border
                ColumnLayout{
                    id:summaryCol;anchors.fill:parent;anchors.margins:6;spacing:2
                    Text{
                        Layout.fillWidth:true;Layout.minimumWidth:0;text:modelData.value===null?"—":(modelData.lower?"≥":"")+String(modelData.value)
                        color:colors.fg;font.family:colors.fontFamily;font.pixelSize:colors.px(17);font.bold:true;elide:Text.ElideRight
                    }
                    Text{Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WordWrap;text:modelData.label;color:colors.muted;font.family:colors.fontFamily;font.pixelSize:colors.px(10)}
                }
                HoverHandler{id:summaryHover}
                QQC2.ToolTip.visible:summaryHover.hovered
                QQC2.ToolTip.text:modelData.label+" · "+(modelData.value===null?"—":(modelData.lower?"≥":"")+String(modelData.value))+" · "+(modelData.expected!==undefined?i18n("Дней с данными: %1/%2",modelData.known,modelData.expected):modelData.lower?i18n("Не менее указанного числа дней: начало серии неизвестно."):i18n("Дней подряд"))
            }
        }
    }
    GlassButton{
        Layout.fillWidth:true;visible:!!pane.profileUrl
        text:i18n("Открыть профиль GitHub: %1",pane.calendar.user??"");icon.name:"internet-services"
        onClicked:if(pane.profileUrl)Qt.openUrlExternally(pane.profileUrl)
    }
    Flickable {
        id:graph
        Layout.fillWidth:true;Layout.minimumWidth:0
        visible:pane.calendarReady
        readonly property real gap:Math.max(1,colors.unit(1))
        readonly property real cell:Math.max(colors.unit(5),Math.min(colors.unit(12),
            Math.floor((width-(Math.max(1,pane.calendar.week_count??1)-1)*gap)/Math.max(1,pane.calendar.week_count??1))))
        readonly property real step:cell+gap
        readonly property real header:colors.unit(15)
        contentWidth:Math.max(width,Math.max(1,pane.calendar.week_count??1)*step-gap)
        contentHeight:header+7*step-gap
        Layout.preferredHeight:contentHeight+colors.unit(3)
        clip:true
        flickableDirection:Flickable.HorizontalFlick
        boundsBehavior:Flickable.StopAtBounds
        interactive:contentWidth>width
        Item {
            width:graph.contentWidth;height:graph.contentHeight
            Repeater {
                model:pane.calendarReady?pane.months:[]
                Text {
                    required property var modelData
                    x:modelData.index*graph.step;y:0
                    width:Math.max(graph.step*3.5,colors.unit(18));height:graph.header
                    font.family:colors.fontFamily;font.pixelSize:colors.px(9);color:colors.muted
                    text:modelData.label;elide:Text.ElideRight;textFormat:Text.PlainText
                }
            }
            Repeater {
                model:pane.calendarReady?pane.calendar.week_count:0
                Item {
                    required property int index
                    readonly property int weekIndex:index
                    x:weekIndex*graph.step;y:graph.header;width:graph.cell;height:7*graph.step-graph.gap
                    Repeater {
                        model:7
                        Rectangle {
                            required property int index
                            readonly property var day:pane.dayAt(parent.weekIndex,index)
                            x:0;y:index*graph.step;width:graph.cell;height:graph.cell
                            radius:Math.min(colors.unit(2.5),width/3)
                            visible:day!==null
                            color:day!==null?pane.tone(day.level):"transparent"
                            border.width:colors.contrast?1:0
                            border.color:colors.border
                            Accessible.name:day!==null?i18n("%1 · вклады: %2",day.date,day.count):""
                            HoverHandler{id:cellHover}
                            QQC2.ToolTip.visible:day!==null&&cellHover.hovered
                            QQC2.ToolTip.delay:350
                            QQC2.ToolTip.text:day!==null?i18n("%1 · вклады: %2",day.date,day.count):""
                        }
                    }
                }
            }
        }
        QQC2.ScrollBar.horizontal:QQC2.ScrollBar{policy:graph.contentWidth>graph.width?QQC2.ScrollBar.AsNeeded:QQC2.ScrollBar.AlwaysOff}
    }
    RowLayout{
        Layout.fillWidth:true;Layout.minimumWidth:0;visible:pane.calendarReady
        Item{Layout.fillWidth:true}
        Text{font.family:colors.fontFamily;color:colors.muted;font.pixelSize:colors.px(10);text:i18n("Меньше")}
        Repeater{model:5;Rectangle{required property int index;Layout.preferredWidth:colors.unit(10);Layout.preferredHeight:colors.unit(10);radius:colors.unit(2);color:pane.tone(index);border.width:colors.contrast?1:0;border.color:colors.border}}
        Text{font.family:colors.fontFamily;color:colors.muted;font.pixelSize:colors.px(10);text:i18n("Больше")}
    }
    Text {
        Layout.fillWidth:true;Layout.minimumWidth:0;visible:pane.calendarReady&&pane.calendar.complete!==true
        font.family:colors.fontFamily;color:colors.muted;font.pixelSize:colors.px(10);wrapMode:Text.WordWrap
        text:i18n("Неполный календарь: неизвестные дни оставлены пустыми.")
    }
    ColumnLayout {
        Layout.fillWidth:true;Layout.minimumWidth:0;visible:!pane.calendarReady&&pane.recentReady
        Text{Layout.fillWidth:true;font.family:colors.fontFamily;color:colors.fg;font.bold:true;text:i18n("GitHub · %1 публичных событий",pane.recentEvents.count??"—")}
        RowLayout{
            Layout.fillWidth:true;Layout.minimumWidth:0
            Repeater{
                model:(pane.recentEvents.days||[]).slice(0,7)
                Rectangle{
                    required property var modelData
                    Layout.preferredWidth:colors.unit(24);Layout.preferredHeight:colors.unit(24);radius:colors.unit(5)
                    color:Qt.rgba(.35,.8,.53,Math.min(.95,.18+Math.max(0,Number(modelData.events)||0)*.1))
                    HoverHandler{id:recentHover}
                    QQC2.ToolTip.visible:recentHover.hovered
                    QQC2.ToolTip.text:i18n("%1 · события: %2",modelData.date??"—",modelData.events??"—")
                }
            }
        }
        Text{Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WordWrap;font.family:colors.fontFamily;color:colors.muted;font.pixelSize:colors.px(10);text:i18n("Это недавние публичные события, а не календарь вкладов.")}
    }
    Text {
        Layout.fillWidth:true;Layout.minimumWidth:0;visible:!pane.calendarReady&&!pane.recentReady&&pane.showUnavailable
        wrapMode:Text.WordWrap;font.family:colors.fontFamily;color:colors.muted
        text:i18n("Календарь вкладов GitHub не настроен или недоступен.")
    }
}
