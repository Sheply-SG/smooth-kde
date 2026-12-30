// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import org.kde.notificationmanager as Notifications
QuickTile {
    id:quiet
    label:qsTr("Тишина")
    detail:active?qsTr("Включено"):qsTr("Выключено")
    iconSource:"notifications-disabled"
    hasDetails:false
    property date now:new Date()
    active:settings.notificationsInhibitedUntil.getTime()>now.getTime()
    Notifications.Settings{id:settings}
    Timer{interval:1000;repeat:true;running:quiet.visible;onTriggered:quiet.now=new Date()}
    onClicked:{
        settings.load()
        const on=settings.notificationsInhibitedUntil.getTime()>Date.now()
        settings.notificationsInhibitedUntil=on?new Date(0):new Date(Date.now()+3600000)
        settings.save()
        quiet.now=new Date()
    }
}
