// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import QtQuick.Dialogs as QD
ColumnLayout {
    id: root
    property int inkChoice:0
    property url source: ""
    property var strokes: []
    property bool busy: false
    property string status: ""
    signal saveRequested(string sourcePath, string destinationPath, int imageWidth, int imageHeight, string marks)
    signal screenshotRequested()
    function clear() { source = ""; strokes = []; busy = false; status = ""; overlay.requestPaint() }
    function select(url) {
        if (busy || !String(url).startsWith("file:///")) return
        clear(); source = url
    }
    function path(url) { return decodeURIComponent(String(url).replace(/^file:\/\//, "")) }
    function encodedMarks() {
        return strokes.map(s => s.color + ":" + s.points.map(p => p[0] + "," + p[1]).join(";")).join("|")
    }
    ThemePalette { id: colors }
    QD.FileDialog {
        id: picker; title: i18n("Выбрать локальное изображение")
        fileMode: QD.FileDialog.OpenFile
        nameFilters: ["Images (*.png *.jpg *.jpeg *.webp)"]
        onAccepted: root.select(selectedFile)
    }
    QD.FileDialog {
        id: saver; title: i18n("Сохранить новую размеченную копию SVG")
        fileMode: QD.FileDialog.SaveFile; nameFilters: ["SVG (*.svg)"]; defaultSuffix: "svg"
        onAccepted: {
            if (root.busy || !String(selectedFile).startsWith("file:///")) return
            root.busy = true
            root.saveRequested(root.path(root.source), root.path(selectedFile), picture.sourceSize.width, picture.sourceSize.height, root.encodedMarks())
        }
    }
    ActionFlow {Layout.minimumWidth:0;
        Layout.fillWidth: true
        ActionButton { text: i18n("Снимок"); onClicked: root.screenshotRequested() }
        ActionButton { text: i18n("Выбрать изображение"); enabled: !root.busy; onClicked: picker.open() }
        ActionButton { text: "×"; enabled: !root.busy; onClicked: root.clear() }
    }
    Text {Layout.minimumWidth:0;font.family:colors.fontFamily; Layout.fillWidth: true; text: i18n("Разметка только выбранного файла. Сохраняется новая самостоятельная SVG-копия; оригинал не изменяется."); color: colors.muted; wrapMode: Text.WordWrap }
    RowLayout {Layout.minimumWidth:0;
        visible: picture.status === Image.Ready
        Layout.fillWidth: true
        SmoothComboBox { id: ink; model: [i18n("Красный"), i18n("Жёлтый"), i18n("Синий"), i18n("Белый")];syncIndex:root.inkChoice;onActivated:root.inkChoice=currentIndex }
        GlassButton { text: i18n("Отмена"); enabled: root.strokes.length > 0 && !root.busy; onClicked: { root.strokes = root.strokes.slice(0,-1); overlay.requestPaint() } }
        GlassButton { text: i18n("Сохранить копию"); enabled: root.strokes.length > 0 && !root.busy; onClicked: saver.open() }
    }
    Item {
        Layout.fillWidth: true; Layout.preferredHeight: 230
        visible: String(root.source) !== ""
        Image { id: picture; anchors.fill: parent; source: root.source; fillMode: Image.PreserveAspectFit; asynchronous: true; cache: false; onStatusChanged: overlay.requestPaint() }
        Canvas {
            id: overlay
            width: picture.paintedWidth; height: picture.paintedHeight
            anchors.centerIn: parent
            visible: picture.status === Image.Ready
            onPaint: {
                const ctx = getContext("2d"); ctx.reset()
                for (const stroke of root.strokes) {
                    ctx.strokeStyle = ["#ed343c","#ffe44a","#42a4ff","#ffffff"][stroke.color]
                    ctx.lineWidth = Math.max(2, Math.min(width,height) * 0.008)
                    ctx.lineCap = "round"; ctx.lineJoin = "round"; ctx.beginPath()
                    stroke.points.forEach((p,i) => {if (i===0) ctx.moveTo(p[0]*width/10000,p[1]*height/10000); else ctx.lineTo(p[0]*width/10000,p[1]*height/10000)})
                    ctx.stroke()
                }
            }
            MouseArea {
                anchors.fill: parent; enabled: !root.busy
                property bool drawing: false
                onReleased: drawing = false
                onCanceled: drawing = false
                function point(x,y) { return [Math.round(Math.max(0,Math.min(1,x/width))*10000),Math.round(Math.max(0,Math.min(1,y/height))*10000)] }
                onPressed: function(m) {
                    drawing = root.strokes.length < 24
                    if (!drawing) return
                    root.strokes = root.strokes.concat([{color:ink.currentIndex, points:[point(m.x,m.y),point(m.x,m.y)]}])
                    overlay.requestPaint()
                }
                onPositionChanged: function(m) {
                    if (!pressed || !drawing || !root.strokes.length) return
                    const a = root.strokes.slice(); const s=a[a.length-1]
                    if (s.points.length>=60) return
                    s.points.push(point(m.x,m.y)); root.strokes=a; overlay.requestPaint()
                }
            }
        }
    }
    Text {font.family:colors.fontFamily; visible: picture.status === Image.Error; color:colors.errorText; text:i18n("Изображение не удалось открыть") }
    Text {Layout.minimumWidth:0;font.family:colors.fontFamily; visible: !!root.status; Layout.fillWidth:true; wrapMode:Text.WordWrap; color:colors.muted; text:root.status }
}
