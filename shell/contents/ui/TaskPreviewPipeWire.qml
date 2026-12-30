// SPDX-License-Identifier: GPL-3.0-only
// KDE Task Manager screencasting contract (LGPL-2.0-or-later):
// SPDX-FileCopyrightText: 2020 Aleix Pol Gonzalez <aleixpol@kde.org>
// Source: plasma-desktop/applets/taskmanager/package/contents/ui/PipeWireThumbnail.qml
import QtQuick
import org.kde.pipewire as PipeWire
import org.kde.taskmanager as Tasks

PipeWire.PipeWireSourceItem {
    id: preview
    required property string windowUuid
    // Plasma 6.7 provides a stable object serial; a recycled node ID must
    // not point at another stream. Older native versions retain nodeId.
    readonly property bool serialSupported: request["objectSerial"] !== undefined && preview["objectSerial"] !== undefined
    readonly property bool available: ready && streamSize.width > 0 && streamSize.height > 0
    nodeId: serialSupported ? 0 : request.nodeId
    function updateSerial() {
        if (serialSupported) preview["objectSerial"] = request["objectSerial"]
    }
    Component.onCompleted: updateSerial()
    Connections {
        target: request
        ignoreUnknownSignals: true
        function onObjectSerialChanged() { preview.updateSerial() }
    }
    Tasks.ScreencastingRequest {
        id: request
        uuid: preview.windowUuid
    }
}
