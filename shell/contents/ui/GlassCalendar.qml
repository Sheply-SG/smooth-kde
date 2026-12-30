import QtQuick
import QtQuick.Layouts
import "CalendarWeekLogic.js" as CalendarWeek
Item {
 id:c
 ThemePalette{id:colors}
 property date selected:new Date()
 property int year: selected.getFullYear()
 property int month:selected.getMonth()
 property var externalEvents:[]
 property var altDays:({})
 property var primaryGrid:null
 property bool usePrimary:false
 property int weekStart:0
 // Keep headers aligned with the previous primary grid until the matching new grid arrives.
 readonly property int displayedWeekStart:usePrimary&&primaryGrid?CalendarWeek.checked(primaryGrid.week_start):CalendarWeek.checked(weekStart)
 signal shiftPrimary(int delta)
 signal selectPrimary(date chosen)
 function dateKey(key){const a=String(key).split("-").map(Number);return new Date(a[0],a[1]-1,a[2])}

 property color accent:"#a88bff"
 implicitHeight:Math.max(colors.unit(245),colors.unit(40)+colors.line(11)+6*(colors.line(12)+colors.line(10)+8))
 function monthTitle(){const name=Qt.locale().standaloneMonthName(c.month,Locale.LongFormat);return name.charAt(0).toLocaleUpperCase()+name.slice(1)+" "+c.year}
 function shift(n){if(usePrimary){shiftPrimary(n);return}const d=new Date(year,month+n,1);year=d.getFullYear();month=d.getMonth()}
 ColumnLayout{
   anchors.fill:parent;spacing:4
   RowLayout{Layout.minimumWidth:0;Layout.fillWidth:true
     GlassButton{text:"‹";enabled:!c.usePrimary||!!c.primaryGrid.prev;onClicked:c.shift(-1)}
     Text{Layout.minimumWidth:0;wrapMode:Text.WrapAtWordBoundaryOrAnywhere;font.family:colors.fontFamily;text:c.usePrimary?c.primaryGrid.title:c.monthTitle();color:colors.fg;font.bold:true;font.pixelSize:colors.px(13);horizontalAlignment:Text.AlignHCenter;Layout.fillWidth:true}
     GlassButton{text:"›";enabled:!c.usePrimary||!!c.primaryGrid.next;onClicked:c.shift(1)}
   }
   GridLayout{Layout.minimumWidth:0;
     Layout.fillWidth:true;Layout.fillHeight:true;columns:7;rowSpacing:3;columnSpacing:3
     Repeater{model:CalendarWeek.headers(c.displayedWeekStart).map(d=>Qt.locale().dayName(d,Locale.ShortFormat));Text{Layout.minimumWidth:0;wrapMode:Text.WrapAtWordBoundaryOrAnywhere;font.family:colors.fontFamily;text:modelData;color:colors.muted;font.pixelSize:colors.px(11);horizontalAlignment:Text.AlignHCenter;Layout.fillWidth:true}}
     Repeater{model:42;Rectangle{
       readonly property var primaryRow:c.usePrimary?c.primaryGrid.days[index]:null
       readonly property date dayDate:primaryRow?c.dateKey(primaryRow.date):CalendarWeek.dayAt(c.year,c.month,c.displayedWeekStart,index)
       readonly property bool inMonth:primaryRow?primaryRow.in_month:dayDate.getMonth()===c.month
       readonly property bool current:dayDate.toDateString()===c.selected.toDateString()
       readonly property var extra:c.altDays[Qt.formatDate(dayDate,"yyyy-MM-dd")]??null
       readonly property bool today:dayDate.toDateString()===(new Date()).toDateString()
       Layout.fillWidth:true;Layout.fillHeight:true;radius:7
       color:current?(colors.light?"#50805cf6":"#67538b"):dayMouse.containsMouse?colors.hover:inMonth?colors.tile:"transparent"
       border.width:today?1:0;border.color:c.accent
       Rectangle{anchors.horizontalCenter:parent.horizontalCenter;anchors.bottom:parent.bottom;anchors.bottomMargin:2;width:4;height:4;radius:2;color:c.accent;visible:c.externalEvents.some(e=>{const d=Qt.formatDate(parent.dayDate,"yyyy-MM-dd");return e.start.slice(0,10)<=d&&e.end.slice(0,10)>=d})}
       Column{anchors.centerIn:parent;spacing:0
         Text{font.family:colors.fontFamily;anchors.horizontalCenter:parent.horizontalCenter;text:parent.parent.primaryRow?parent.parent.primaryRow.number:parent.parent.dayDate.getDate();font.pixelSize:colors.px(12);color:parent.parent.inMonth?colors.fg:colors.subtle}
         Text{font.family:colors.fontFamily;anchors.horizontalCenter:parent.horizontalCenter;visible:c.usePrimary||parent.parent.extra!==null;text:c.usePrimary?String(parent.parent.dayDate.getDate()):parent.parent.extra?.number??"";font.pixelSize:colors.px(10);color:parent.parent.extra?.marked?c.accent:colors.muted}
       }
       MouseArea{id:dayMouse;anchors.fill:parent;hoverEnabled:true;onClicked:{c.selected=parent.dayDate;if(!parent.inMonth){if(c.usePrimary)c.selectPrimary(c.selected);else{c.year=c.selected.getFullYear();c.month=c.selected.getMonth()}}}}
     }}
   }
 }
}
