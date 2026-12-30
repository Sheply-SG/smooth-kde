// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Templates as T
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import "VisualMath.js" as Visual
T.ComboBox {
    id: control
    // Use Qt's actual ComboBox state machine and model/navigation semantics,
    // but no platform delegate/background that can contradict Smooth's theme.
    ThemePalette { id: colors; nativeHighlight: control.parent ? control.parent.Kirigami.Theme.highlightColor : control.Kirigami.Theme.highlightColor }
    font.family: colors.fontFamily
    font.pixelSize: colors.px(12)
    focusPolicy: Qt.StrongFocus
    hoverEnabled: true
    Accessible.name: displayText
    padding: colors.unit(10)
    spacing: colors.unit(6)
    topPadding: colors.unit(6)
    bottomPadding: topPadding
    leftPadding: padding + (mirrored ? indicator.width + spacing : 0)
    rightPadding: padding + (mirrored ? 0 : indicator.width + spacing)
    readonly property real rowHeight: Math.max(colors.unit(32), colors.line(12) + colors.unit(12))
    // External selection for translated/dynamic JS models. Native ComboBox may
    // reset to index 0 when a model's labels are rebuilt even with the same keys.
    // Opt-in per control; never emit activated or write any external state here.
    property var syncKey: undefined
    property int syncIndex: -2 // -2 is unmanaged; -1 is an intentional empty selection.
    readonly property int syncWanted: {
        if (syncKey === undefined) return syncIndex
        const rows=model,ready=count
        if (!ready) return 0
        if (typeof rows?.findIndex!=="function") return Math.max(0,indexOfValue(syncKey))
        return Math.max(0,rows.findIndex(row=>valueRole ? !!row&&row[valueRole]===syncKey : row===syncKey))
    }
    function reconcileSelection(){
        const wanted=syncWanted
        if(wanted>=-1&&wanted<count&&currentIndex!==wanted)currentIndex=wanted
    }
    function queueSelectionSync(){if(syncWanted>=-1&&selectionSync)selectionSync.restart()}
    Timer{id:selectionSync;interval:0;repeat:false;onTriggered:control.reconcileSelection()}
    Component.onCompleted:queueSelectionSync()
    onSyncWantedChanged:queueSelectionSync()
    onModelChanged:queueSelectionSync()
    onCountChanged:queueSelectionSync()
    readonly property color ink: colors.fg
    readonly property color popupInk: colors.fg
    readonly property color focusRing: colors.contrast ? colors.border : colors.accentColor
    readonly property color highlightFill: colors.contrast ? colors.nativeHighlight
        : Qt.rgba(colors.accentColor.r, colors.accentColor.g, colors.accentColor.b, colors.light ? .14 : .23)
    // Keep the native highlighted text if readable. Some native schemes use a
    // white label over a bright blue highlight (<4.5:1); high contrast needs
    // the stronger black/white alternative in that case, not a different fill.
    readonly property color highlightInk: {
        if (!colors.contrast) return colors.fg
        const preferred = control.parent ? control.parent.Kirigami.Theme.highlightedTextColor
                                         : control.Kirigami.Theme.highlightedTextColor
        const bg = Visual.rgb(highlightFill)
        if (Visual.contrast(Visual.rgb(preferred), bg) >= 4.5) return preferred
        return Visual.contrast([0,0,0], bg) >= Visual.contrast([1,1,1], bg) ? "#000000" : "#ffffff"
    }
    TextMetrics { id: metrics; font: control.font; text: control.displayText }
    implicitWidth: Math.max(colors.unit(70), Math.min(colors.unit(320),
        Math.ceil(metrics.advanceWidth) + leftPadding + rightPadding + 2))
    implicitHeight: Math.max(colors.unit(34), colors.line(12) + topPadding + bottomPadding)
    Layout.minimumWidth: Math.min(implicitWidth, colors.unit(70))
    QQC2.ToolTip.visible: hovered && !popup.visible && label.truncated
    QQC2.ToolTip.text: displayText
    QQC2.ToolTip.delay: 500

    background: Rectangle {
        radius: 11
        color: control.down || control.popup.visible ? control.highlightFill
              : control.hovered && !colors.contrast ? colors.hover : colors.tile
        border.width: control.visualFocus || colors.contrast ? 2 : 1
        border.color: control.visualFocus || control.popup.visible ? control.focusRing : colors.border
        opacity: control.enabled ? 1 : .55
    }
    contentItem: Text {
        id: label
        text: control.displayText
        textFormat: Text.PlainText
        color: colors.contrast && (control.down || control.popup.visible)
               ? control.highlightInk : control.ink
        opacity: control.enabled ? 1 : .60
        font: control.font
        elide: Text.ElideRight
        verticalAlignment: Text.AlignVCenter
        maximumLineCount: 1
        horizontalAlignment: control.mirrored ? Text.AlignRight : Text.AlignLeft
    }
    indicator: Item {
        x: control.mirrored ? control.padding : control.width - width - control.padding
        y: Math.round((control.height - height) / 2)
        width: colors.unit(12)
        height: colors.unit(12)
        opacity: control.enabled ? 1 : .55
        rotation: control.popup.visible ? 180 : 0
        Rectangle { width: parent.width * .55; height: 1.5; radius: height / 2
            color: label.color; x: parent.width * .05; y: parent.height / 2; rotation: 45 }
        Rectangle { width: parent.width * .55; height: 1.5; radius: height / 2
            color: label.color; x: parent.width * .40; y: parent.height / 2; rotation: -45 }
    }

    delegate: T.ItemDelegate {
        id: option
        required property int index
        required property var model
        width: ListView.view ? ListView.view.width : control.width
        height: control.rowHeight
        text: { const data = model; return control.textAt(index) }
        font: control.font
        highlighted: control.highlightedIndex === index
        hoverEnabled: control.hoverEnabled
        leftPadding: colors.unit(10)
        rightPadding: colors.unit(26)
        Accessible.name: text
        contentItem: Text {
            text: option.text
            textFormat: Text.PlainText
            font.family: option.font.family
            font.pixelSize: option.font.pixelSize
            font.weight: option.index === control.currentIndex ? Font.DemiBold : Font.Normal
            color: colors.contrast && (option.highlighted || option.hovered) ? control.highlightInk : control.popupInk
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
            maximumLineCount: 1
        }
        background: Rectangle {
            radius: 8
            color: option.highlighted || option.hovered ? control.highlightFill : "transparent"
            Text {
                anchors.right: parent.right; anchors.rightMargin: colors.unit(9)
                anchors.verticalCenter: parent.verticalCenter
                visible: option.index === control.currentIndex
                text: "✓"
                font: control.font
                color: colors.contrast && (option.highlighted || option.hovered) ? control.highlightInk : colors.accentColor
            }
        }
        QQC2.ToolTip.visible: hovered && contentItem.truncated
        QQC2.ToolTip.text: text
        QQC2.ToolTip.delay: 500
    }

    popup: T.Popup {
        id: choices
        // Qt positions/flips the popup inside this window's overlay. No native
        // desktop theme or new top-level window is created.
        popupType: T.Popup.Item
        y: control.height + 4
        width: Math.min(Math.max(control.width, colors.unit(140)),
                        Math.max(0, control.Window.width - leftMargin - rightMargin))
        height: Math.min(control.count * control.rowHeight + topPadding + bottomPadding,
                         Math.max(0, control.Window.height - topMargin - bottomMargin))
        padding: colors.unit(5)
        margins: 6
        focus: true
        background: Rectangle {
            radius: 12
            color: colors.surface
            border.width: colors.contrast ? 2 : 1
            border.color: colors.border
        }
        contentItem: ListView {
            clip: true
            model: choices.visible ? control.delegateModel : null
            currentIndex: control.highlightedIndex
            highlightMoveDuration: 0
            boundsBehavior: Flickable.StopAtBounds
            QQC2.ScrollIndicator.vertical: QQC2.ScrollIndicator {
                visible: size < .999
                contentItem: Rectangle {
                    implicitWidth: 3
                    implicitHeight: 3
                    radius: 2
                    color: colors.muted
                }
            }
        }
    }
}
