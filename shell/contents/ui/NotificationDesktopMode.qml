// SPDX-License-Identifier: GPL-3.0-only
// Optional public KWindowSystem singleton, used by KDE's own panel.
// Read-only explicit Show Desktop bit; false/null is never proof of absence of focus.
import QtQuick
import org.kde.kwindowsystem
import org.kde.plasma.workspace.dbus as DBus
Item {
    width:0;height:0
    DBus.DBusServiceWatcher{id:watcher;busType:DBus.BusType.Session;watchedService:"org.kde.KWin"}
    readonly property var stateValue:watcher.registered&&(KWindowSystem.isPlatformWayland||KWindowSystem.isPlatformX11)&&typeof KWindowSystem.showingDesktop==="boolean"?KWindowSystem.showingDesktop:null
}
