// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Layouts
import QtQuick.Dialogs as QD
import org.kde.kirigami as Kirigami
ColumnLayout {
    id: root
    property var urls: []
    signal addRequested(var urls)
    signal removeRequested(string url)
    signal openRequested(string url)
    signal annotateRequested(string url)
    function local(v) { return String(v).startsWith("file:///") && !/[\r\n]/.test(String(v)) }
    function name(v) { const n = String(v).split("/").pop(); try { return decodeURIComponent(n) } catch(e) { return n } }
    function picture(v) { return /\.(png|jpg|jpeg|webp)$/i.test(name(v)) }
    ThemePalette { id: colors }
    QD.FileDialog {
        id: picker; title: i18n("Закрепить локальные файлы"); fileMode: QD.FileDialog.OpenFiles
        onAccepted: root.addRequested(selectedFiles.filter(root.local))
    }
    RowLayout {Layout.minimumWidth:0;
        Layout.fillWidth: true
        Text {Layout.minimumWidth:0;wrapMode:Text.WrapAtWordBoundaryOrAnywhere;font.family:colors.fontFamily; text: i18n("Закреплённые файлы"); color: colors.fg; font.bold: true; Layout.fillWidth: true }
        GlassButton { text: "+"; onClicked: picker.open() }
    }
    Rectangle {
        Layout.fillWidth: true; Layout.preferredHeight: 48; radius: 10
        color: drop.containsDrag ? colors.hover : colors.tile; border.color: colors.border
        Text {font.family:colors.fontFamily; anchors.centerIn: parent; text: i18n("Перетащи файлы сюда"); color: colors.muted }
        DropArea {
            id: drop; anchors.fill: parent
            onDropped: function(event) {
                if (!event.hasUrls) return
                const valid = event.urls.filter(root.local)
                if (valid.length) { root.addRequested(valid); event.accept(Qt.CopyAction) }
            }
        }
    }
    Repeater {
        model: root.urls.filter(root.local)
        RowLayout {Layout.minimumWidth:0;
            id: row
            required property string modelData
            Layout.fillWidth: true
            Item {
                id: dragTile
                Layout.fillWidth: true; Layout.preferredHeight: 34
                Drag.active: drag.active
                Drag.dragType: Drag.Automatic
                Drag.supportedActions: Qt.CopyAction
                Drag.proposedAction: Qt.CopyAction
                Drag.mimeData: ({ "text/uri-list": row.modelData + "\r\n" })
                DragHandler { id: drag; target: null }
                RowLayout {
                    anchors.fill: parent
                    Kirigami.Icon { source: root.picture(row.modelData) ? "image-x-generic" : "text-x-generic"; Layout.preferredWidth: 22; Layout.preferredHeight: 22 }
                    AdaptiveText {Layout.minimumWidth:0;font.family:colors.fontFamily; text: root.name(row.modelData); textFormat: Text.PlainText; elide: Text.ElideRight; color: colors.fg; Layout.fillWidth: true }
                }
            }
            GlassButton { text: i18n("Открыть"); onClicked: root.openRequested(row.modelData) }
            GlassButton { text: "✎"; visible: root.picture(row.modelData); onClicked: root.annotateRequested(row.modelData) }
            GlassButton { text: "×"; onClicked: root.removeRequested(row.modelData) }
        }
    }
}
