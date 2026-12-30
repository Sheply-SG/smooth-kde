import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
Item {
    id: metric
 ThemePalette{id:colors}
    property string label
    property var value: null
    property color accent: "#a88bff"
    property bool animated: true
    property bool compact:false
    readonly property bool validValue:value!==null&&value!==undefined&&Number.isFinite(Number(value))
    readonly property real fraction:validValue?Math.max(0,Math.min(1,Number(value)/100)):0
    readonly property string valueText:validValue?Math.round(Number(value))+"%":"—"
    readonly property bool stacked:width<nameMeasure.advanceWidth+valueMeasure.advanceWidth+7
    readonly property int labelPx:compact?colors.panelPx(11,height,stacked?2:1,7):colors.px(11)
    readonly property int valuePx:compact?colors.panelPx(12,height,stacked?2:1,7):colors.px(12)
    TextMetrics{id:nameMeasure;font.family:colors.fontFamily;font.pixelSize:colors.px(11);text:metric.label}
    TextMetrics{id:valueMeasure;font.family:colors.fontFamily;font.pixelSize:colors.px(12);font.bold:true;text:metric.valueText}
    implicitWidth:Math.max(colors.unit(70),Math.ceil(nameMeasure.advanceWidth+valueMeasure.advanceWidth+7))
    implicitHeight:Math.max(colors.unit(34),colors.line(stacked?12:12)*(stacked?2:1)+8)
    HoverHandler{id:metricHover}
    QQC2.ToolTip.visible:metricHover.hovered
    QQC2.ToolTip.delay:500
    QQC2.ToolTip.text:metric.label+" "+metric.valueText
    ColumnLayout {
        // A compact capsule has a fully rounded silhouette. Centre the
        // text+track block instead of stretching it to the outer bottom rim.
        anchors.centerIn: parent
        width:parent.width
        height:metric.compact?Math.min(parent.height,implicitHeight):parent.height
        spacing:3
        GridLayout {Layout.minimumWidth:0;
            Layout.fillWidth:true;columns:metric.stacked?1:2;rowSpacing:0;columnSpacing:4
            AdaptiveText {font.family:colors.fontFamily;text:metric.label;color:colors.muted;font.pixelSize:metric.labelPx;Layout.fillWidth:true;Layout.minimumWidth:0;horizontalAlignment:metric.stacked?Text.AlignHCenter:Text.AlignLeft;elide:Text.ElideRight}
            AdaptiveText {font.family:colors.fontFamily;text:metric.valueText;color:colors.fg;font.bold:true;font.pixelSize:metric.valuePx;Layout.fillWidth:metric.stacked;Layout.minimumWidth:0;horizontalAlignment:metric.stacked?Text.AlignHCenter:Text.AlignRight;elide:Text.ElideRight}
        }
        Rectangle {
            objectName:"metricTrack"
            Layout.fillWidth:true
            Layout.leftMargin:metric.compact?1:0;Layout.rightMargin:metric.compact?1:0
            Layout.minimumHeight:4;Layout.preferredHeight:4;Layout.maximumHeight:4
            radius:Math.min(height,width)/2;antialiasing:true;color:colors.hover
            Rectangle {
                objectName:"metricFill"
                height:parent.height;radius:Math.min(height,width)/2;antialiasing:true;color:metric.accent
                width:parent.width*metric.fraction
                visible:width>0
                Behavior on width { enabled: metric.animated; NumberAnimation { duration:250; easing.type:Easing.OutCubic } }
            }
        }
    }
}
