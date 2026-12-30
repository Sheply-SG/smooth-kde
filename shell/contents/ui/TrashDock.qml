// SPDX-License-Identifier: GPL-3.0-only
// Optional native module isolated from root imports; missing KDE plugin fails
// closed for destructive operations, with a non-destructive open fallback.
// No native model is created or read.
import QtQuick
import org.kde.plasma.core as PlasmaCore
Item{
    id:slot
    property bool optedIn:false
    property bool interactionEnabled:true
    property color accent:"#a88bff"
    property int panelLocation:PlasmaCore.Types.BottomEdge
    // Resolve the optional module without instantiating or logging a Loader
    // import error on versions that no longer ship the private interface.
    property var nativeComponent:null
    property var nativeService:null
    function releaseNative(){
        if(nativeService){nativeService.destroy();nativeService=null}
        nativeComponent=null
    }
    function loadNative(){
        if(!optedIn||nativeService)return
        // Synchronous local QML only; a missing private module yields Error.
        nativeComponent=Qt.createComponent(Qt.resolvedUrl("TrashNativeBridge.qml"))
        if(nativeComponent.status===Component.Ready){
            const candidate=nativeComponent.createObject(slot)
            if(candidate&&candidate.available===true)nativeService=candidate
            else if(candidate)candidate.destroy()
        }
    }
    onOptedInChanged:if(optedIn)loadNative();else releaseNative()
    Component.onCompleted:if(optedIn&&!nativeComponent)loadNative()
    QtObject{
        id:openOnly
        readonly property bool available:true
        readonly property bool supportsOperations:false
        function openTrash(){return Qt.openUrlExternally("trash:/")}
    }
    TrashEntry{
        anchors.fill:parent;optedIn:slot.optedIn;interactionEnabled:slot.interactionEnabled
        accent:slot.accent;panelLocation:slot.panelLocation
        service:slot.nativeService||openOnly
    }
}
