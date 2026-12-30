import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
Item {
    id: metric
    property string label
    property var value: null
    property color accent: "#a88bff"
    property bool animated: true
    implicitWidth: 70
    implicitHeight: 34
    ColumnLayout {
        anchors.fill: parent
        spacing: 3
        RowLayout {
            Layout.fillWidth: true
            Text { text: metric.label; color: "#d8d2e8"; font.pixelSize: 11; Layout.fillWidth: true }
            Text { text: metric.value === null || metric.value === undefined ? "—" : Math.round(metric.value) + "%"; color: "#ffffff"; font.bold: true; font.pixelSize:12 }
        }
        Rectangle {
            Layout.fillWidth: true; Layout.preferredHeight: 4; radius:2; color:"#36ffffff"
            Rectangle {
                height: parent.height; radius: 2; color: metric.accent
                width: metric.value === null || metric.value === undefined ? 0 : parent.width * Math.min(1, Math.max(0, metric.value/100))
                Behavior on width { enabled: metric.animated; NumberAnimation { duration:250; easing.type:Easing.OutCubic } }
            }
        }
    }
}
