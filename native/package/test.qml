import QtQuick
import QtQuick.Window
Window {
    width: 380; height: 150; visible: true; color:"transparent"
    Item { id: panel; anchors.fill: parent
        Rectangle { id: a;x:20;y:20;width:100;height:40;radius:20;color:"#66ffffff" }
        Rectangle { id: b;x:140;y:20;width:70;height:40;radius:10;color:"#66ffffff" }
        Rectangle { id: hidden;x:230;y:20;width:50;height:40;radius:10;visible:false }
        BlurBridge { id: bridge;blurAnchor:panel;blurIslands:[a,b,hidden,foreign];blurEnabled:true }
    }
    Rectangle { id: foreign; x:290;y:20;width:60;height:40;radius:10 }
    Timer { interval:150;running:true; repeat:true; property int phase:0
        onTriggered: {
            console.log("phase",phase,"active",bridge.blurActive,"pixels",bridge.regionPixels,"rects",bridge.regionRects)
            if(phase===0){
                if(!bridge.regionContains(70,40)||!bridge.regionContains(175,40)||bridge.regionContains(20,20)||bridge.regionContains(130,40)||bridge.regionContains(250,40)||bridge.regionContains(320,40)){console.error("FAIL regions");Qt.exit(4);return}
                a.x=40;b.visible=false;phase++
            }else if(phase===1){
                if(!bridge.regionContains(90,40)||bridge.regionContains(20,40)||bridge.regionContains(175,40)){console.error("FAIL geometry update");Qt.exit(5);return}
                if(bridge.regionContains(40,20)){console.error("FAIL rounded before radius change");Qt.exit(7);return}
                a.radius=0;bridge.shapeRevision++;phase++
            }else if(phase===2){
                if(!bridge.regionContains(40,20)||!bridge.regionContains(90,40)){console.error("FAIL radius-only refresh");Qt.exit(8);return}
                a.radius=20;bridge.shapeRevision++;phase++
            }else if(phase===3){
                if(bridge.regionContains(40,20)){console.error("FAIL rounded restore");Qt.exit(9);return}
                bridge.blurEnabled=false;phase++
            }else{
                if(bridge.regionPixels!==0||bridge.blurActive){console.error("FAIL disable");Qt.exit(6);return}
                console.log("PASS independent rounded regions, dynamic radius-only update, transparent gap, clipping ownership, visibility and removal");Qt.exit(0)
            }
        }
    }
}
