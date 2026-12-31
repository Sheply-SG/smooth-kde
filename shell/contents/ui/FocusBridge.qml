// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import "focus" as NativeFocus
Item {
    id:bridge;width:0;height:0
    property bool receiverEnabled:false
    readonly property string evidence:backend.state
    readonly property string readiness:backend.readiness
    NativeFocus.FocusEvidence{id:backend;enabled:bridge.receiverEnabled}
}
