// SPDX-License-Identifier: GPL-3.0-only
// Smooth 0.7.1 radial light: quarter/edge fade, pointed at the click, clipped to button.
import QtQuick
import "VisualMath.js" as Visual
Item{
 id:bloom
 property real corner:11
 property color tint:"#a88bff"
 property bool animated:true
 property real duration:420
 property real progress:1
 property real clickX:width/2
 property real clickY:height/2
 visible:progress<1
 function trigger(x,y){
  if(!animated)return
  clickX=Visual.clamp(x,0,width);clickY=Visual.clamp(y,0,height)
  pulse.stop();progress=0;pulse.restart()
 }
 function lum(t){return t<.15?.7+.3*t/.15:t<.4?1-.25*(t-.15)/.25:.75*(1-t)/.6}
 NumberAnimation{id:pulse;target:bloom;property:"progress";from:0;to:1;duration:Math.round(bloom.duration)}
 Canvas{
  id:paint;anchors.fill:parent
  onPaint:{
   const ctx=getContext("2d");ctx.reset();if(width<2||height<2||bloom.progress>=1)return
   const x=bloom.clickX,y=bloom.clickY,dist=Math.sqrt(Math.pow(Math.max(x,width-x),2)+Math.pow(Math.max(y,height-y),2))*1.35
   const rr=Math.max(1,dist*(.12+.88*bloom.progress)),a=.28*bloom.lum(bloom.progress)
   const gr=ctx.createRadialGradient(x,y,0,x,y,rr)
   gr.addColorStop(0,Qt.rgba(bloom.tint.r,bloom.tint.g,bloom.tint.b,a));gr.addColorStop(.35,Qt.rgba(bloom.tint.r,bloom.tint.g,bloom.tint.b,a*.62));gr.addColorStop(.7,Qt.rgba(bloom.tint.r,bloom.tint.g,bloom.tint.b,a*.18));gr.addColorStop(1,"transparent")
   Visual.roundedPath(ctx,0,0,width,height,bloom.corner);ctx.clip();ctx.fillStyle=gr;ctx.fillRect(0,0,width,height)
  }
  onWidthChanged:requestPaint()
  onHeightChanged:requestPaint()
 }
 onProgressChanged:paint.requestPaint()
}
