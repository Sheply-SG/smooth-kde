// SPDX-License-Identifier: GPL-3.0-only
// Exact keyframe fractions/easing from Smooth 0.7.1 crates/compose/src/play.rs hop.
// Launch repetition from crates/shell/src/app.rs; LEAP=15, STEP=6 from surface.rs.
import QtQuick
import org.kde.kirigami as Kirigami
import "VisualMath.js" as Visual

Item {
    id: art
    property var iconSource
    property bool pressed:false
    property bool hovered:false
    property bool animated:true
    property bool calmMotion:false
    property real motionScale:1
    property int hopMs:Math.round(520*motionScale)
    property bool vertical:false
    property int inward:-1
    property int windowCount:0
    property int remaining:0
    property int had:0
    property real safeAreaWidth:width
    property real safeAreaHeight:height
    property real interactionScale
    readonly property real scaleX:Math.max(0,Math.min(interactionScale*(vertical?high:wide),safeAreaWidth/Math.max(1,width)))
    readonly property real scaleY:Math.max(0,Math.min(interactionScale*(vertical?wide:high),safeAreaHeight/Math.max(1,height)))
    readonly property real marginX:Math.max(0,(safeAreaWidth-width)/2)
    readonly property real marginY:Math.max(0,(safeAreaHeight-height)/2)
    readonly property real naturalX:(vertical?(inward>0?0:width-width*scaleX):(width-width*scaleX)/2)+(vertical?leap*inward:0)
    readonly property real naturalY:(vertical?(height-height*scaleY)/2:(inward>0?0:height-height*scaleY))+(vertical?0:leap*inward)
    readonly property real visualX:Math.max(-marginX,Math.min(width+marginX-width*scaleX,naturalX))
    readonly property real visualY:Math.max(-marginY,Math.min(height+marginY-height*scaleY,naturalY))
    readonly property rect inkBounds:Qt.rect(visualX,visualY,width*scaleX,height*scaleY)
    property real amplitude:15
    property real leap:0
    property real wide:1
    property real high:1
    readonly property bool motionAllowed:animated&&!calmMotion&&hopMs>0
    readonly property int duration:Math.max(1,Math.round(hopMs*Math.sqrt(amplitude/15)))
    readonly property var rise:[.2,.75,.45,1,1,1]
    readonly property var fall:[.55,0,.8,.25,1,1]
    readonly property bool hopping: hop.running
    function span(a,b){return Math.round(b*duration)-Math.round(a*duration)}
    function clear(){repeatDelay.stop();hop.stop();remaining=0;leap=0;wide=1;high=1}
    function nextHop(){
        if(!motionAllowed||remaining<=0||windowCount>had){remaining=0;return}
        remaining--;hop.restart()
    }
    function startLaunch(){
        clear();if(!motionAllowed)return
        amplitude=15;had=windowCount;remaining=had>0?2:8;nextHop()
    }
    function startActivate(){
        clear();if(!motionAllowed)return
        amplitude=6;had=windowCount;remaining=1;nextHop()
    }
    onMotionAllowedChanged:if(!motionAllowed)clear()
    onWindowCountChanged:if(windowCount>had){remaining=0;repeatDelay.stop()}

    // Press feedback is the original 0.8. The neutral hover magnification is
    // retained from KDE port and spring-shaped using upstream motion tokens.
    interactionScale:!animated?1:pressed?(calmMotion?.92:.8):hovered?(calmMotion?1.06:1.12):1
    Behavior on interactionScale {
        enabled:art.animated
        NumberAnimation {
            duration:Math.max(1,Math.round((art.pressed?110:160)*art.motionScale))
            easing.type:Easing.BezierSpline
            easing.bezierCurve:Visual.springBezier((art.pressed?32:25)/Math.max(.1,art.motionScale),art.pressed||art.calmMotion?1:.42,duration)
        }
    }
    // Apply the original squash/stretch and leap within the actual available cell.
    // The full-size idle art never loses room to a fixed 15px launch hop.
    Item{
        x:art.visualX;y:art.visualY;width:art.width;height:art.height
        transform:Scale{origin.x:0;origin.y:0;xScale:art.scaleX;yScale:art.scaleY}
        Kirigami.Icon{anchors.fill:parent;source:art.iconSource}
    }
    Timer{id:repeatDelay;interval:40;onTriggered:art.nextHop()}
    ParallelAnimation {
        id:hop
        onFinished:if(art.motionAllowed&&art.remaining>0&&art.windowCount<=art.had)repeatDelay.restart()
        SequentialAnimation {
            NumberAnimation{target:art;property:"leap";to:0;duration:art.span(0,.08);easing.type:Easing.BezierSpline;easing.bezierCurve:art.fall}
            NumberAnimation{target:art;property:"leap";to:art.amplitude;duration:art.span(.08,.36);easing.type:Easing.BezierSpline;easing.bezierCurve:art.rise}
            NumberAnimation{target:art;property:"leap";to:0;duration:art.span(.36,.64);easing.type:Easing.BezierSpline;easing.bezierCurve:art.fall}
            NumberAnimation{target:art;property:"leap";to:art.amplitude*.16;duration:art.span(.64,.8);easing.type:Easing.BezierSpline;easing.bezierCurve:art.rise}
            NumberAnimation{target:art;property:"leap";to:0;duration:art.span(.8,1);easing.type:Easing.BezierSpline;easing.bezierCurve:art.fall}
        }
        SequentialAnimation {
            NumberAnimation{target:art;property:"wide";to:1.08;duration:art.span(0,.08);easing.type:Easing.BezierSpline;easing.bezierCurve:art.fall}
            NumberAnimation{target:art;property:"wide";to:.95;duration:art.span(.08,.24);easing.type:Easing.BezierSpline;easing.bezierCurve:art.rise}
            NumberAnimation{target:art;property:"wide";to:.98;duration:art.span(.24,.60);easing.type:Easing.BezierSpline;easing.bezierCurve:art.fall}
            NumberAnimation{target:art;property:"wide";to:1.10;duration:art.span(.60,.70);easing.type:Easing.BezierSpline;easing.bezierCurve:art.rise}
            NumberAnimation{target:art;property:"wide";to:1;duration:art.span(.70,1);easing.type:Easing.BezierSpline;easing.bezierCurve:art.rise}
        }
        SequentialAnimation {
            NumberAnimation{target:art;property:"high";to:.88;duration:art.span(0,.08);easing.type:Easing.BezierSpline;easing.bezierCurve:art.fall}
            NumberAnimation{target:art;property:"high";to:1.07;duration:art.span(.08,.24);easing.type:Easing.BezierSpline;easing.bezierCurve:art.rise}
            NumberAnimation{target:art;property:"high";to:1.02;duration:art.span(.24,.60);easing.type:Easing.BezierSpline;easing.bezierCurve:art.fall}
            NumberAnimation{target:art;property:"high";to:.88;duration:art.span(.60,.70);easing.type:Easing.BezierSpline;easing.bezierCurve:art.rise}
            NumberAnimation{target:art;property:"high";to:1;duration:art.span(.70,1);easing.type:Easing.BezierSpline;easing.bezierCurve:art.rise}
        }
    }
}
