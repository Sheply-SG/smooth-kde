// SPDX-License-Identifier: GPL-3.0-only
// The current four squares remain the default. Optional upstream app mark
// (upstream Smooth 0.7.1 smooth.ico, GPL) and consciously selected local art.
import QtQuick
import "StartMenuLogic.js" as StartMenu
Item {
    id:art
    property string style:"squares"
    property string picture:""
    property color accent:"#a88bff"
    readonly property string effectiveStyle:StartMenu.buttonStyle(style)
    readonly property string pictureSource:StartMenu.pictureUrl(picture)
    readonly property bool imageReady:effectiveStyle!=="squares"&&image.status===Image.Ready
    implicitWidth:25;implicitHeight:25
    Image{
        id:image;anchors.fill:parent
        source:art.effectiveStyle==="smooth"?Qt.resolvedUrl("start-assets/smooth.png"):art.effectiveStyle==="picture"?art.pictureSource:""
        sourceSize:Qt.size(64,64);asynchronous:true;cache:false;fillMode:Image.PreserveAspectFit;smooth:true
        visible:art.imageReady
    }
    Grid{
        visible:!art.imageReady
        anchors.centerIn:parent;columns:2;spacing:2
        Repeater{model:4;Rectangle{width:Math.min(10,Math.max(1,(art.width-2)/2));height:width;radius:3;color:[art.accent,"#f1e9ff","#dad1f9",art.accent][index]}}
    }
}
