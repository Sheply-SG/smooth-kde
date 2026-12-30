// SPDX-License-Identifier: GPL-3.0-or-later
// Native host/model contract adapted from KDE KWin Thumbnail Grid (GPL-2.0-or-later).
// SPDX-FileCopyrightText: 2020 Chris Holland <zrenfire@gmail.com>
// SPDX-FileCopyrightText: 2023 Nate Graham <nate@kde.org>
// Smooth visual layout is an independent implementation.
import QtQuick
import org.kde.plasma.core as PlasmaCore
import org.kde.kwin as KWin
import org.kde.kirigami as Kirigami
import QtQuick.Controls as QQC2
import "SwitcherPreferences.js" as Preferences
import "SwitcherPlacement.js" as Placement

KWin.TabBoxSwitcher {
    id: switcher
    // KWin owns its own process and system locale; load only the matching
    // app-local script font. Other locales retain native font bindings.
    readonly property string scriptLocale:Qt.locale().name.toLowerCase().split(/[-_]/)[0]
    readonly property string scriptExpected:scriptLocale==="bn"?"Noto Sans Bengali":scriptLocale==="ko"?"Noto Sans KR":""
    readonly property bool scriptFontReady:scriptExpected.length>0&&scriptFont.status===FontLoader.Ready&&scriptFont.name.startsWith(scriptExpected)&&(scriptLocale!=="ko"||(scriptBoldFont.status===FontLoader.Ready&&scriptBoldFont.name.startsWith(scriptExpected)))
    FontLoader {
        id:scriptFont
        source:switcher.scriptLocale==="bn"?Qt.resolvedUrl("../fonts/NotoSansBengali.ttf"):switcher.scriptLocale==="ko"?Qt.resolvedUrl("../fonts/NotoSansKR-Regular.otf"):""
    }
    FontLoader {
        id:scriptBoldFont
        source:switcher.scriptLocale==="ko"?Qt.resolvedUrl("../fonts/NotoSansKR-Bold.otf"):""
    }

    Instantiator {
        active: switcher.visible
        delegate: PlasmaCore.Dialog {
            id: popup
            location: PlasmaCore.Types.Floating
            flags: Qt.Popup | Qt.X11BypassWindowManagerHint
            visible: true
            x: Placement.position(switcher.screenGeometry, panel.width, panel.height, Preferences.placement, Preferences.gap).x
            y: Placement.position(switcher.screenGeometry, panel.width, panel.height, Preferences.placement, Preferences.gap).y

            mainItem: FocusScope {
                id: panel
                focus: true
                property string searchText: ""
                property int matchedCount: 0
                property bool pointerReady: false
                property bool pointerSeeded: false
                // Ignore synthetic pointer notifications while the new popup settles.
                Timer { interval: 150; running: true; repeat: false; onTriggered: { panel.pointerSeeded = false; panel.pointerReady = true } }
                property point lastPointer: Qt.point(0,0)
                function hoverIndex(row, caption, point, buttons, inside) {
                    if (!pointerReady || !inside || Preferences.selection !== "hover") return
                    const moved = pointerSeeded && (point.x !== lastPointer.x || point.y !== lastPointer.y)
                    pointerSeeded = true
                    lastPointer = point
                    if (moved && buttons === Qt.NoButton && row >= 0 && row < grid.count
                            && matches(caption) && grid.currentIndex !== row)
                        grid.currentIndex = row
                }
                function matches(caption) {
                    return searchText.length === 0 || String(caption).toLocaleLowerCase().includes(searchText.toLocaleLowerCase())
                }
                function updateSearch(selectFirst) {
                    let first = -1, count = 0
                    for (let i=0; i<searchRows.count; ++i) {
                        const item=searchRows.objectAt(i)
                        if (item && matches(item.title)) { ++count; if (first < 0) first=i }
                    }
                    matchedCount=count
                    if (selectFirst && first >= 0) grid.currentIndex=first
                }
                function nextMatch(direction) {
                    if (searchRows.count <= 0) return
                    for (let i=1; i<=searchRows.count; ++i) {
                        const row=(grid.currentIndex+direction*i+searchRows.count)%searchRows.count
                        const item=searchRows.objectAt(row)
                        if (item && matches(item.title)) {grid.currentIndex=row;return}
                    }
                }
                function matchingEdge(reverse) {
                    for (let i=0; i<searchRows.count; ++i) {
                        const row=reverse?searchRows.count-1-i:i
                        const item=searchRows.objectAt(row)
                        if(item&&matches(item.title)){grid.currentIndex=row;return true}
                    }
                    return false
                }
                function matchingRow(row,expectedId) {
                    if(!Number.isInteger(row)||row<0||row>=grid.count)return null
                    const item=searchRows.objectAt(row)
                    if(!item||!matches(item.title))return null
                    if(expectedId!==undefined&&String(item.windowId)!==String(expectedId))return null
                    return item
                }
                function activateIndex(row,expectedId) {
                    if(!matchingRow(row,expectedId)||typeof switcher.model.activate!=="function")return false
                    grid.currentIndex=row
                    switcher.model.activate(row);return true
                }
                function closeIndex(row,expectedId) {
                    const item=matchingRow(row,expectedId)
                    if(item&&item.closeable&&typeof switcher.model.close==="function"){
                        switcher.model.close(row);return true
                    }
                    return false
                }
                Instantiator {
                    id: searchRows
                    model: switcher.model
                    delegate: QtObject {
                        required property var model
                        readonly property string title: model.caption || ""
                        readonly property bool closeable: model.closeable === true
                        readonly property var windowId: model.windowId
                    }
                    onObjectAdded: panel.updateSearch(false)
                    onObjectRemoved: Qt.callLater(function() {panel.updateSearch(false)})
                }
                readonly property int inset: 14
                readonly property int availableW: Math.max(100, Math.floor(switcher.screenGeometry.width * 0.88) - inset * 2)
                readonly property int availableH: Math.max(100, Math.floor(switcher.screenGeometry.height * 0.72) - inset * 2 - 46)
                readonly property int cardW: Math.min(244, availableW)
                readonly property int cardH: Math.min(172, Math.max(108, Math.floor(cardW * 0.68)), availableH)
                readonly property int columns: Math.max(1, Math.min(5, grid.count, Math.floor(availableW / cardW)))
                readonly property int rows: Math.max(1, Math.ceil(grid.count / columns))
                width: columns * cardW + inset * 2
                height: Math.min(rows * cardH, availableH) + inset * 2 + 46

                Rectangle {
                    anchors.fill: parent
                    radius: 19
                    color: "#e51b152b"
                    border.width: 1
                    border.color: "#8e7366b6"
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: "#e52b2140" }
                        GradientStop { position: 1.0; color: "#e5120f20" }
                    }
                }

                Text {

                    Binding on font.family { when:switcher.scriptFontReady; value:switcher.scriptExpected; restoreMode:Binding.RestoreBindingOrValue }
                    anchors.left: parent.left
                    anchors.leftMargin: panel.inset + 8
                    anchors.top: parent.top
                    anchors.topMargin: 13
                    text: panel.searchText.length ? qsTr("Поиск: ") + panel.searchText : qsTr("Windows")
                    width: Math.max(50, panel.width - 98)
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                    color: "#efe9ff"
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                }
                Text {
                    Binding on font.family { when:switcher.scriptFontReady; value:switcher.scriptExpected; restoreMode:Binding.RestoreBindingOrValue }
                    anchors.right: parent.right
                    anchors.rightMargin: panel.inset + 8
                    anchors.top: parent.top
                    anchors.topMargin: 14
                    text: panel.searchText.length ? panel.matchedCount + " / " + grid.count : grid.count > 0 ? (grid.currentIndex + 1) + " / " + grid.count : ""
                    color: "#c5b7df"
                    font.pixelSize: 13
                }

                GridView {
                    id: grid
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.leftMargin: panel.inset
                    anchors.rightMargin: panel.inset
                    anchors.topMargin: panel.inset + 30
                    anchors.bottomMargin: panel.inset + 16
                    model: switcher.model
                    currentIndex: switcher.currentIndex
                    cellWidth: panel.cardW
                    cellHeight: panel.cardH
                    clip: true
                    focus: true
                    keyNavigationWraps: true
                    highlightMoveDuration: 0
                    boundsBehavior: Flickable.StopAtBounds
                    onCurrentIndexChanged: {
                        if (currentIndex >= 0 && currentIndex < count && currentIndex !== switcher.currentIndex)
                            switcher.currentIndex = currentIndex
                    }

                    // Native Alt+Tab may continue after a mouse or keyboard index assignment
                    // replaces the initial QML binding. Never hold a second filtered model.
                    Connections {
                        target: switcher
                        function onCurrentIndexChanged() {
                            if (switcher.currentIndex >= 0 && switcher.currentIndex < grid.count && grid.currentIndex !== switcher.currentIndex)
                                grid.currentIndex = switcher.currentIndex
                        }
                    }

                    Keys.onPressed: function(event) {
                        if (event.key === Qt.Key_Escape && panel.searchText.length) {
                            panel.searchText=""; panel.updateSearch(false)
                        } else if (event.key === Qt.Key_Backspace && panel.searchText.length) {
                            panel.searchText=panel.searchText.slice(0,-1);panel.updateSearch(true)
                        } else if ((event.key === Qt.Key_Delete || (event.key === Qt.Key_W && (event.modifiers & Qt.ControlModifier))) && currentIndex >= 0) {
                            panel.closeIndex(currentIndex)
                        } else if (!panel.searchText.length && event.key >= Qt.Key_1 && event.key <= Qt.Key_9) {
                            const row=event.key-Qt.Key_1
                            if (row < count) panel.activateIndex(row)
                        } else if (event.key === Qt.Key_Left) {
                            if (panel.searchText.length) panel.nextMatch(-1); else moveCurrentIndexLeft()
                        } else if (event.key === Qt.Key_Right) {
                            if (panel.searchText.length) panel.nextMatch(1); else moveCurrentIndexRight()
                        } else if (event.key === Qt.Key_Up) {
                            if (panel.searchText.length) panel.nextMatch(-1); else moveCurrentIndexUp()
                        } else if (event.key === Qt.Key_Down) {
                            if (panel.searchText.length) panel.nextMatch(1); else moveCurrentIndexDown()
                        } else if (event.key === Qt.Key_Home && count > 0) panel.matchingEdge(false)
                        else if (event.key === Qt.Key_End && count > 0) panel.matchingEdge(true)
                        else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && currentIndex >= 0) {
                            panel.activateIndex(currentIndex)
                        } else if (event.text && event.text.length && !/[\x00-\x1f\x7f]/.test(event.text) && !(event.modifiers & Qt.ControlModifier)) {
                            if (panel.searchText.length < 80) panel.searchText += event.text
                            panel.updateSearch(true)
                        } else return
                        event.accepted = true
                    }

                    delegate: Item {
                        id: entry
                        required property int index
                        required property var model
                        // KWin's native tabbox role is the real window identifier,
                        // not a screenshot file or a guessed process ID.
                        width: grid.cellWidth
                        height: grid.cellHeight
                        opacity: panel.matches(model.caption) ? 1 : 0.3
                        Accessible.name: model.caption
                        Accessible.role: Accessible.ListItem

                        Rectangle {
                            id: card
                            anchors.fill: parent
                            anchors.margins: 5
                            radius: 12
                            color: entry.GridView.isCurrentItem ? "#995c417e" : mouse.containsMouse ? "#664d3c65" : "#50322649"
                            border.color: entry.GridView.isCurrentItem ? "#d7b4ff" : "#4c8f73bc"
                            border.width: entry.GridView.isCurrentItem ? 2 : 1

                            Rectangle {
                                id: preview
                                anchors.top: parent.top
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: caption.top
                                anchors.margins: 9
                                radius: 7
                                color: "#b3131020"
                                clip: true

                                KWin.WindowThumbnail {
                                    anchors.fill: parent
                                    wId: entry.model.windowId
                                }
                            }

                            Row {
                                id: caption
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                anchors.leftMargin: 9
                                anchors.rightMargin: 9
                                anchors.bottomMargin: 7
                                height: 23
                                spacing: 7

                                Kirigami.Icon {
                                    width: 21
                                    height: 21
                                    source: entry.model.icon
                                }

                                Text {

                                    Binding on font.family { when:switcher.scriptFontReady; value:switcher.scriptExpected; restoreMode:Binding.RestoreBindingOrValue }
                                    width: Math.max(0, caption.width - 53)
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: entry.model.caption
                                    textFormat: Text.PlainText
                                    color: "#fff3ff"
                                    font.pixelSize: 12
                                    elide: Text.ElideRight
                                }
                            }

                            MouseArea {
                                id: mouse
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                                // Do not change choice just because the popup appears under a stationary cursor.
                                // In hover mode only actual pointer motion selects the native row; KWin
                                // still owns activation on release, and click remains explicit.
                                onPositionChanged: function(event) {
                                    panel.hoverIndex(entry.index, entry.model.caption, mouse.mapToItem(panel,event.x,event.y), event.buttons, containsMouse)
                                }
                                onClicked: function(event) {
                                    if (event.button === Qt.MiddleButton) panel.closeIndex(entry.index,entry.model.windowId)
                                    else panel.activateIndex(entry.index,entry.model.windowId)
                                }
                            }
                            Text {
                                Binding on font.family { when:switcher.scriptFontReady; value:switcher.scriptExpected; restoreMode:Binding.RestoreBindingOrValue }
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                anchors.margins: 11
                                visible: entry.index < 9 && !closeControl.visible && !panel.searchText.length
                                text: String(entry.index + 1)
                                color: "#b7a3d8"
                                font.pixelSize: 11
                            }
                            QQC2.ToolButton {
                                id: closeControl
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.margins: 8
                                width: 25
                                height: 25
                                visible: panel.matches(entry.model.caption) && entry.model.closeable === true && (mouse.containsMouse || hovered || entry.GridView.isCurrentItem)
                                icon.name: "window-close-symbolic"
                                onClicked: panel.closeIndex(entry.index,entry.model.windowId)
                                Accessible.name: qsTr("Закрыть окно")
                            }
                        }
                    }
                }

                Text {

                    Binding on font.family { when:switcher.scriptFontReady; value:switcher.scriptExpected; restoreMode:Binding.RestoreBindingOrValue }
                    anchors.centerIn: grid
                    visible: grid.count === 0 || (panel.searchText.length > 0 && panel.matchedCount === 0)
                    text: grid.count === 0 ? qsTr("Нет окон") : qsTr("Ничего не найдено")
                    color: "#d6c6ec"
                    font.pixelSize: 14
                }
                Text {
                    Binding on font.family { when:switcher.scriptFontReady; value:switcher.scriptExpected; restoreMode:Binding.RestoreBindingOrValue }
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 8
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: qsTr("← → ↑ ↓  ·  Enter  ·  1–9  ·  Del  ·  ввод для поиска")
                    color: "#b4a1d1"
                    font.pixelSize: 11
                }
            }

        }
    }
}
