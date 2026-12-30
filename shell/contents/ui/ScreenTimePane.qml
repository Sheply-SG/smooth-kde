// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import "ScreenTimeLogic.js" as ScreenTime

ColumnLayout {
    id:pane
    Layout.fillWidth:true;Layout.minimumWidth:0
    ThemePalette{id:colors}
    property bool tracking:false
    property var records:({})
    property date now:new Date()
    readonly property string today:ScreenTime.dateKey(now)
    property string selected:""
    property bool expanded:false
    readonly property var dates:tracking?ScreenTime.available(records,today):[]
    readonly property string dayKey:dates.includes(selected)?selected:today
    readonly property int index:dates.indexOf(dayKey)
    readonly property var day:tracking?ScreenTime.day(records,dayKey):({known:false,total:null,rows:[]})
    readonly property var days:tracking?ScreenTime.week(records,dayKey,today,Qt.locale().firstDayOfWeek):[]
    readonly property int knownDays:days.filter(d=>d.known).length
    readonly property real weekTotal:days.reduce((s,d)=>s+(d.known?d.total:0),0)
    readonly property real weekMax:Math.max(3600,...days.map(d=>d.known?d.total:0))
    visible:tracking
    spacing:Kirigami.Units.smallSpacing
    onDayKeyChanged:expanded=false
    onTrackingChanged:if(!tracking){selected="";expanded=false}
    function duration(n){
        if(!Number.isFinite(n))return "—"
        if(n>0&&n<60)return i18n("< 1 мин.")
        return i18n("%1 ч %2 мин.",Math.floor(n/3600),Math.floor(n/60)%60)
    }
    function dateLabel(k){
        if(k===today)return i18n("Сегодня")
        if(k===ScreenTime.shift(today,-1))return i18n("Вчера")
        return Qt.formatDate(ScreenTime.localDate(k),"d MMM yyyy")
    }
    RowLayout{
        Layout.fillWidth:true;Layout.minimumWidth:0
        Text{Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WordWrap;font.family:colors.fontFamily;color:colors.fg;font.bold:true;text:i18n("Экранное время")}
        GlassButton{text:"‹";enabled:pane.index>0;Accessible.name:i18n("Предыдущий день");onClicked:pane.selected=pane.dates[pane.index-1]}
        GlassButton{text:"›";enabled:pane.index>=0&&pane.index<pane.dates.length-1;Accessible.name:i18n("Следующий день");onClicked:pane.selected=pane.dates[pane.index+1]}
    }
    Text{Layout.fillWidth:true;Layout.minimumWidth:0;font.family:colors.fontFamily;color:colors.fg;font.pixelSize:colors.px(25);font.bold:true;text:pane.duration(pane.day.total)}
    Text{Layout.fillWidth:true;Layout.minimumWidth:0;font.family:colors.fontFamily;color:colors.muted;wrapMode:Text.WordWrap;text:pane.dateLabel(pane.dayKey)+" · "+(pane.day.known?i18n("Приблизительное активное время"):i18n("Нет записей за этот день"))}
    RowLayout{
        Layout.fillWidth:true;Layout.minimumWidth:0;spacing:Math.max(2,colors.unit(3))
        Repeater{
            model:pane.days
            QQC2.AbstractButton{
                id:bar
                required property var modelData
                Layout.fillWidth:true;Layout.minimumWidth:0;Layout.preferredWidth:1
                Layout.preferredHeight:colors.unit(100)
                enabled:!modelData.future&&(modelData.known||modelData.key===pane.today)
                hoverEnabled:true
                Accessible.name:pane.dateLabel(modelData.key)+" · "+(modelData.known?pane.duration(modelData.total):i18n("Нет данных"))
                onClicked:pane.selected=modelData.key
                background:Rectangle{color:"transparent";radius:6;border.width:bar.modelData.key===pane.dayKey?2:0;border.color:colors.accentColor}
                contentItem:ColumnLayout{
                    spacing:3
                    Rectangle{
                        Layout.fillWidth:true;Layout.fillHeight:true;Layout.minimumWidth:0
                        color:bar.modelData.known?colors.tile:"transparent";radius:5
                        border.width:1;border.color:colors.border
                        Rectangle{
                            visible:bar.modelData.known
                            anchors.bottom:parent.bottom;anchors.left:parent.left;anchors.right:parent.right
                            anchors.margins:2
                            height:bar.modelData.known?(bar.modelData.total>0?Math.max(5,(parent.height-4)*bar.modelData.total/pane.weekMax):3):0
                            color:bar.modelData.key===pane.dayKey?colors.accentColor:Qt.rgba(colors.accentColor.r,colors.accentColor.g,colors.accentColor.b,.65)
                            radius:3
                        }
                        Text{visible:!bar.modelData.known;anchors.centerIn:parent;text:"—";color:colors.muted;font.family:colors.fontFamily;font.pixelSize:colors.px(10)}
                    }
                    Text{
                        Layout.fillWidth:true;Layout.minimumWidth:0;text:Qt.formatDate(ScreenTime.localDate(bar.modelData.key),"ddd")
                        horizontalAlignment:Text.AlignHCenter;elide:Text.ElideRight;font.family:colors.fontFamily;font.pixelSize:colors.px(9)
                        color:bar.modelData.key===pane.dayKey?colors.fg:colors.muted;font.bold:bar.modelData.key===pane.dayKey
                    }
                }
                QQC2.ToolTip.visible:hovered
                QQC2.ToolTip.text:Accessible.name
            }
        }
    }
    Text{Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WordWrap;font.family:colors.fontFamily;color:colors.muted;text:i18n("Учтено за неделю: %1 · дней с данными: %2/7",pane.knownDays?pane.duration(pane.weekTotal):"—",pane.knownDays)}
    Repeater{
        model:pane.day.known?(pane.expanded?pane.day.rows:pane.day.rows.slice(0,6)):[]
        RowLayout{
            required property var modelData
            Layout.fillWidth:true;Layout.minimumWidth:0
            Text{Layout.fillWidth:true;Layout.minimumWidth:0;text:modelData.name;textFormat:Text.PlainText;elide:Text.ElideRight;font.family:colors.fontFamily;color:colors.fg}
            Text{text:pane.duration(modelData.seconds);font.family:colors.fontFamily;color:colors.accentColor}
        }
    }
    GlassButton{visible:pane.day.rows.length>6;Layout.fillWidth:true;text:pane.expanded?i18n("Свернуть список"):i18n("Показать все приложения (%1)",pane.day.rows.length);onClicked:pane.expanded=!pane.expanded}
}
