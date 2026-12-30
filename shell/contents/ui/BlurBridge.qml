import QtQuick
import "blur" as NativeBlur
Item {
    id: bridge
    width: 0
    height: 0
    property Item blurAnchor
    property var blurIslands: []
    property bool blurEnabled: false
    // The existing native module compares the item list and coalesces changes.
    // A hidden zero-size marker changes list identity without changing any region,
    // allowing a radius-only appearance change to refresh the mask without rebuild,
    // disabling blur, new shader/capture or polling.
    property int shapeRevision:0
    property bool refreshMarker:false
    onShapeRevisionChanged:refreshMarker=!refreshMarker
    Item{id:revisionMarker;width:0;height:0;visible:false}

    readonly property bool blurActive: backend.active
    readonly property int regionPixels: backend.regionPixels
    readonly property int regionRects: backend.regionRects
    NativeBlur.BlurRegion {
        id: backend
        anchor: bridge.blurAnchor
        islands:bridge.refreshMarker?bridge.blurIslands.concat([revisionMarker]):bridge.blurIslands
        enabled: bridge.blurEnabled
    }
    function regionContains(x,y) {return backend.contains(x,y)}
}
