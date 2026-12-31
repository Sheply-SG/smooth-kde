// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
Item {
    id: countdown;width:0;height:0
    property bool active:false
    property bool motion:true
    property int durationMs:15000
    property real sampledRemaining:1
    property double startedAt:0
    property double endsAt:0
    property real timeline:1
    property bool animatedSession:false
    readonly property real fraction:Math.max(0,Math.min(1,active&&animatedSession?timeline:sampledRemaining))
    readonly property bool animating:drain.running
    signal expired()
    function begin(){
        deadline.stop();timeline=1;animatedSession=active&&motion
        if(!active)return
        const ms=Math.max(1,durationMs)
        startedAt=Date.now();endsAt=startedAt+ms
        arm()
    }
    function arm(){
        if(!active)return
        const left=endsAt-Date.now()
        if(left<=0){timeline=0;expired();return}
        // Qt's frame driver can run fast/slow on some Wayland outputs.
        // Never accept an early animation-clock timeout as expiry.
        deadline.interval=Math.max(1,Math.ceil(left));deadline.restart()
    }
    function refresh(){
        if(!active)return
        const now=Date.now()
        // Existing controller uses this same wall-clock basis. A backwards
        // adjustment must not grow the strip; it may delay the wall deadline.
        timeline=Math.min(timeline,Math.max(0,Math.min(1,(endsAt-now)/(endsAt-startedAt))))
        if(now>=endsAt){deadline.stop();expired()}
    }
    onActiveChanged:begin()
    // Reduced motion stops frame updates immediately. Re-enabling applies to
    // the next card, and never resets the current deadline.
    onMotionChanged:if(!motion)animatedSession=false
    Timer{id:deadline;repeat:false;onTriggered:countdown.arm()}
    FrameAnimation{id:drain;running:countdown.active&&countdown.animatedSession;onTriggered:countdown.refresh()}
}
