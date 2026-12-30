// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import org.kde.plasma.plasmoid
import "VisualMath.js" as Visual
Rectangle {
 id:g
 ThemePalette{id:colors}
 property real alphaGlass:0.62
 property color accent:colors.baseAccent
 property color wallpaperTint:"transparent"
 property bool wallpaperBackdrop:false
 property string wallpaperPreview:""
 property rect wallpaperScreen:Qt.rect(0,0,0,0)

 property bool highlighted:false
 property bool animated:true
 readonly property bool solid:colors.contrast||Plasmoid.configuration.glassMode==="solid"
 readonly property var glassColors:Visual.glass(wallpaperTint.a>0?wallpaperTint:accent,alphaGlass,colors.light,solid)
 // Keep each old component's radius as its base (horizontal pill, vertical 12/14, popup 24).
 property real shapeBaseRadius:height/2
 readonly property real cornerScale:Visual.cornerFactor(Plasmoid.configuration.glassCorners)
 readonly property string rimMode:Visual.borderMode(Plasmoid.configuration.glassBorderMode)
 readonly property var effectiveRim:Visual.rimColors(glassColors,rimMode,colors.light)
 readonly property real shadowStrength:colors.contrast?0:Visual.shadowFactor(Plasmoid.configuration.glassShadowStrength)
 readonly property real shadowLayerAlpha:colors.contrast?0:Visual.shadowLayer(Plasmoid.configuration.glassShadowStrength,colors.light)
 radius:shapeBaseRadius*cornerScale
 gradient:Gradient{GradientStop{position:0;color:colors.contrast?colors.surface:g.glassColors.top} GradientStop{position:1;color:colors.contrast?colors.surface:g.glassColors.bottom}}
 border.width:colors.contrast?2:highlighted?1:0
 border.color:colors.contrast?colors.border:Qt.rgba(accent.r,accent.g,accent.b,.7)
 Behavior on border.color {enabled:g.animated;ColorAnimation{duration:Math.round(160*colors.motionScale)}}
 // Own static layers, no layout participation or compositor/capture cost.
 Repeater{
   model:g.shadowStrength>0&&g.width>0&&g.height>0?[6,4,2]:[]
   Rectangle{
     required property int modelData
     z:-1;x:-modelData;y:2-modelData;width:g.width+2*modelData;height:g.height+2*modelData
     radius:g.radius+modelData;color:Qt.rgba(0,0,0,g.shadowLayerAlpha);antialiasing:true
   }
 }
 Canvas{
   id:backdropCanvas;anchors.fill:parent;visible:g.wallpaperBackdrop&&!!g.wallpaperPreview&&!g.solid
   onVisibleChanged:if(visible&&g.wallpaperPreview)loadImage(g.wallpaperPreview)
   onImageLoaded:requestPaint()
   onPaint:{
     if(!visible||!g.wallpaperPreview||!isImageLoaded(g.wallpaperPreview)||width<2||height<2)return
     const c=getContext("2d");c.reset();Visual.roundedPath(c,0,0,width,height,g.radius);c.clip()
     const pos=g.mapToGlobal(0,0),screen=g.wallpaperScreen
     if(screen.width>0&&screen.height>0){
       const w=64,h=Math.max(16,Math.min(96,Math.round(64/Math.max(.5,screen.width/screen.height))))
       const sx=Visual.clamp((pos.x-screen.x)/screen.width*w,0,w-1),sy=Visual.clamp((pos.y-screen.y)/screen.height*h,0,h-1)
       const sw=Math.max(1,Math.min(w-sx,width/screen.width*w)),sh=Math.max(1,Math.min(h-sy,height/screen.height*h))
       c.drawImage(g.wallpaperPreview,sx,sy,sw,sh,0,0,width,height)
     }else c.drawImage(g.wallpaperPreview,0,0,width,height)
     const grad=c.createLinearGradient(0,0,0,height);grad.addColorStop(0,g.glassColors.top);grad.addColorStop(1,g.glassColors.bottom);c.fillStyle=grad;c.fillRect(0,0,width,height)
   }
   onWidthChanged:requestPaint()
   onHeightChanged:requestPaint()
   Connections{target:g;function onWallpaperPreviewChanged(){if(g.wallpaperPreview)backdropCanvas.loadImage(g.wallpaperPreview)}
    function onWallpaperScreenChanged(){backdropCanvas.requestPaint()} function onGlassColorsChanged(){backdropCanvas.requestPaint()} function onRadiusChanged(){backdropCanvas.requestPaint()}}
 }
 Canvas{
   id:rim;anchors.fill:parent;visible:!colors.contrast&&g.rimMode!=="off";antialiasing:true
   onVisibleChanged:if(visible)requestPaint()
   onPaint:{
    if(width<2||height<2)return
    const c=getContext("2d");c.reset();const grad=c.createLinearGradient(0,0,0,height)
    grad.addColorStop(0,g.effectiveRim.top);grad.addColorStop(1,g.effectiveRim.bottom)
    c.strokeStyle=grad;c.lineWidth=1;Visual.roundedPath(c,.5,.5,width-1,height-1,Math.max(0,g.radius-.5));c.stroke()
   }
   onWidthChanged:requestPaint()
   onHeightChanged:requestPaint()
   Connections{target:g;function onEffectiveRimChanged(){rim.requestPaint()} function onRadiusChanged(){rim.requestPaint()}}
 }
}
