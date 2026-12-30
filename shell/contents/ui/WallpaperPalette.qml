// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import "VisualMath.js" as Visual
Canvas {
 id:sampler
 property url localImage:""
 property color tint:"transparent"
 property bool available:false
 property real outputAspect:16/9
 property string preview:""
 width:64;height:Math.max(16,Math.min(96,Math.round(64/Math.max(.5,outputAspect))));canvasSize:Qt.size(width,height)
 opacity:.001;visible:true
 renderTarget:Canvas.Image
 onLocalImageChanged:{available=false;preview="";if(String(localImage).startsWith("file:///"))loadImage(localImage)}
 onImageLoaded:requestPaint()
 onPaint:{
  if(!localImage||!isImageLoaded(localImage))return
  const ctx=getContext("2d");ctx.reset();ctx.drawImage(localImage,0,0,width,height)
  const c=Visual.wallpaperAccent(ctx.getImageData(0,0,width,height).data)
  tint=c?Visual.qt(c,1):"transparent";available=!!c
  const sampled=String(localImage);Qt.callLater(()=>{if(String(sampler.localImage)===sampled){sampler.preview=sampler.toDataURL("image/png");sampler.unloadImage(sampler.localImage)}})
 }
}
