// SPDX-License-Identifier: GPL-3.0-only
// Original overlay.rs carry() and motion.rs wave/emerge, adapted to the own Plasma panel surface.
// Native reveal signals are used where available. A separately enabled local pointer-entry
// approximation covers compositors that keep auto-hidden panel windows mapped.
import QtQuick
import "VisualMath.js" as Visual

Item {
    id:reveal
    width:0;height:0
    property bool motionEnabled:true
    property bool pointerFallback:false
    property bool departureEnabled:false
    property bool nativeShown:false
    property bool vertical:false
    property string edge:"bottom"
    property real extent:0
    property real depth:0
    property real motionScale:1
    property var ranges:[]
    property var rangeProvider:null
    readonly property bool running:animation.running||departureAnimation.running
    readonly property bool departureRunning:departureAnimation.running
    readonly property real departureDuration:Math.max(220,Math.min(400,Math.round(350*Math.max(.5,Math.min(2,motionScale)))))
    property real departureElapsed:400
    property real finalDistance:0
    property real elapsed:600
    property real pivot:0
    property real firstDistance:0
    property bool observedHidden:false
    readonly property real duration:Math.round(520*Math.max(.5,Math.min(2,motionScale)))
    property double lastStart:0
    property bool ready:false
    Component.onCompleted:{ready=true;observedHidden=!nativeShown}
    function distance(start,size,x){return Math.max(0,start-x,x-(start+size))}
    function begin(at){
        if(typeof rangeProvider==="function")ranges=rangeProvider()
        if(!motionEnabled||!nativeShown||extent<=0||ranges.length===0||running)return false
        if(Date.now()-lastStart<550*Math.max(.5,motionScale))return false
        pivot=Math.max(0,Math.min(extent,Number.isFinite(at)?at:extent/2))
        firstDistance=Math.min(...ranges.map(r=>distance(r.start,r.size,pivot)))
        observedHidden=false
        lastStart=Date.now();wait.stop();elapsed=0
        animation.restart();return true
    }
    function enter(at){
        cancelDeparture()
        if(motionEnabled&&nativeShown&&(observedHidden||pointerFallback))begin(at)
    }
    // A real native hide transition is not exposed by Plasma's Wayland protocol.
    // This opt-in, reversible departure cue ends before Plasma's normal 500ms
    // restoreAutoHide timer. It must not hide a still mapped, interactive panel.
    function beginDeparture(at){
        if(!departureEnabled||!motionEnabled||!nativeShown||extent<=0||running)return false
        if(typeof rangeProvider==="function")ranges=rangeProvider()
        if(ranges.length===0)return false
        pivot=Math.max(0,Math.min(extent,Number.isFinite(at)?at:extent/2))
        finalDistance=Math.max(...ranges.map(r=>distance(r.start,r.size,pivot)))
        wait.stop();departureElapsed=0;departureAnimation.restart();return true
    }
    function cancelDeparture(){
        departureAnimation.stop();departureElapsed=departureDuration
    }
    function cancel(){
        wait.stop();animation.stop();elapsed=duration;cancelDeparture()
    }
    onDepartureEnabledChanged:if(!departureEnabled)cancelDeparture()
    onMotionEnabledChanged:if(!motionEnabled){cancel();observedHidden=false}
    onNativeShownChanged:{
        if(!ready)return
        if(!nativeShown){cancel();observedHidden=true}
        else if(motionEnabled&&observedHidden){wait.restart()}
    }
    Timer{id:wait;interval:85;repeat:false;onTriggered:reveal.begin(reveal.extent/2)}
    NumberAnimation{id:animation;target:reveal;property:"elapsed";from:0;to:reveal.duration;duration:reveal.duration;easing.type:Easing.Linear}
    NumberAnimation{id:departureAnimation;target:reveal;property:"departureElapsed";from:0;to:reveal.departureDuration;duration:reveal.departureDuration;easing.type:Easing.Linear}
    function state(start,size) {
        if(!running||!motionEnabled)return {scale:1,along:0,perp:0,opacity:1}
        const f=distance(start,size,pivot), k=Math.max(.5,Math.min(2,motionScale))
        if(departureRunning){
            // Upstream reverse timing: farthest islands first, sink critical damping.
            // Unlike full upstream hide, cap displacement and opacity, and return
            // completely to rest before the native visibility decision.
            const delay=Math.max(0,Math.min(95,(finalDistance-f)*.4/8*k))
            const t=Math.max(0,departureElapsed-delay)/1000/k
            const sinking=Math.max(0,Math.min(1,Visual.springSample(18,1,t)[0]))
            const returnPart=Math.max(0,Math.min(1,(departureDuration-departureElapsed)/110))
            const amount=sinking*returnPart
            const direction=edge==="top"||edge==="left"?-1:1
            return {scale:1-.05*amount,along:0,perp:direction*Math.min(3,Math.max(0,depth*.06))*amount,opacity:1-.12*amount}
        }
        const near=Math.max(0,1-f/600)
        const delay=Math.max(0,Math.min(120,(f-firstDistance)/8))*k
        const local=Math.max(0,elapsed-delay)/1000/k
        // Original spring constants, with exact reset when the one-shot animation ends.
        const emerge=Visual.springSample(23+4*near,.78-.24*near,local)[0]
        const pos=Math.max(-.15,Math.min(1.15,emerge))
        const pull=Math.max(-150,Math.min(150,(pivot-(start+size/2))*.24))
        const away=(edge==="top"||edge==="left"?-1:1)*(Math.min(68,Math.max(14,depth))+12)
        const alpha=Math.min(1,Math.max(0,(elapsed-delay)/(150*k)))
        return {scale:1-(1-(.66-.36*near))*(1-pos),along:pull*(1-pos),perp:away*(1-pos),opacity:alpha}
    }
}
