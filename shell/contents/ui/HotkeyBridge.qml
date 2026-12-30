import QtQuick
import "hotkeys" as NativeHotkeys
Item {
    id: bridge
    width:0;height:0
    property bool hotkeysEnabled:false
    readonly property var registered: backend.registered
    readonly property var unavailable: backend.unavailable
    readonly property var requested: backend.requested
    signal invoked(string action)
    NativeHotkeys.SmoothHotkeys {
        id:backend
        enabled:bridge.hotkeysEnabled
        onInvoked:action=>bridge.invoked(action)
    }
}
