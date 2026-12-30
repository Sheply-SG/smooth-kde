// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
// Public source: neutral provider initial, no third-party brand contour.
Item{
    id:mark
    property string provider:"other"
    property string label:""
    property color ink:"white"
    Text{anchors.centerIn:parent;text:(mark.provider==="other"?mark.label:mark.provider).slice(0,1).toUpperCase()||"?";color:mark.ink;font.bold:true;font.pixelSize:Math.max(7,parent.height*.82)}
}
