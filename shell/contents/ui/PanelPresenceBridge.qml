import QtQuick
import "presence" as Native
Item{
    id:bridge;width:0;height:0
    property Item anchorItem
    property bool watchEnabled:false
    readonly property bool available:backend.available
    readonly property bool nativeAutoHide:backend.autoHide
    readonly property bool exposed:backend.exposed
    signal localLeft(point position)
    signal localEntered(point position)
    signal suspended()
    Native.PanelPresence{
        id:backend;anchor:bridge.anchorItem;enabled:bridge.watchEnabled
        onLocalLeft:position=>bridge.localLeft(position)
        onLocalEntered:position=>bridge.localEntered(position)
        onSuspended:bridge.suspended()
    }
}
