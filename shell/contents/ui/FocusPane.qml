// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Layouts
import org.kde.notificationmanager as Notifications
import org.kde.plasma.plasmoid
HomeValueRow {
    id: focus
 ThemePalette{id:colors}
    property date now: new Date()
    property color accent: "#a88bff"
    property double focusEnd: 0
    readonly property int remaining: Math.max(0, Math.ceil((focusEnd-now.getTime())/1000))
    signal changed(double newEnd)
    function currentUntil() {
        const d = settings.notificationsInhibitedUntil
        return d && Number.isFinite(d.getTime()) ? d.getTime() : 0
    }
    function start(minutes) {
        const end = Date.now() + Math.max(1, Math.min(120, minutes)) * 60000
        settings.load()
        const previous = currentUntil()
        if (previous < end) {
            Plasmoid.configuration.focusPreviousDnd = String(previous)
            Plasmoid.configuration.focusOwnedDnd = String(end)
            settings.notificationsInhibitedUntil = new Date(end)
            settings.save()
        } else {
            // Do not change a longer manually enabled DND session.
            Plasmoid.configuration.focusOwnedDnd = "0"
            Plasmoid.configuration.focusPreviousDnd = "0"
        }
        changed(end)
    }
    function stop() {
        settings.load()
        const owned=Number(Plasmoid.configuration.focusOwnedDnd)||0
        if(owned && Math.abs(currentUntil()-owned)<1000) {
            const previous=Number(Plasmoid.configuration.focusPreviousDnd)||0
            settings.notificationsInhibitedUntil = new Date(previous>Date.now()?previous:0)
            settings.save()
        }
        Plasmoid.configuration.focusOwnedDnd="0"
        Plasmoid.configuration.focusPreviousDnd="0"
        changed(0)
    }
    Notifications.Settings { id: settings }
    title:qsTr("Фокус")
    value:focus.remaining?Math.floor(focus.remaining/60)+":"+("0"+focus.remaining%60).slice(-2):qsTr("Не беспокоить")
    valueColor:focus.accent
    valueSize:colors.px(12)
    wrapValue:true
    actions:[
    GlassSpin { id:focusMinutes;from:1;to:120;value:25;enabled:focus.remaining===0;width:Math.min(implicitWidth,parent.width);height:implicitHeight },
    ActionButton { text:focus.remaining?qsTr("Стоп"):qsTr("Фокус");onClicked:focus.remaining?focus.stop():focus.start(focusMinutes.value) }
    ]
}
