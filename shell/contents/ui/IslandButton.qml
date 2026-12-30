// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid
import "VisualMath.js" as Visual
Item {
 id:b
 ThemePalette{id:colors}
 property var iconSource
 // Only explicitly designated system glyphs use the Smooth foreground.
 property bool symbolic:false
 property string startStyle:"squares"
 property string startPicture:""
 property string label:""
 property bool selected:false
 property bool animated:true
 property color accent:colors.accentColor
 property int hopMs:Math.round(520*colors.motionScale)
 readonly property bool vertical:Plasmoid.location===PlasmaCore.Types.LeftEdge||Plasmoid.location===PlasmaCore.Types.RightEdge
 readonly property real direction:Plasmoid.location===PlasmaCore.Types.TopEdge||Plasmoid.location===PlasmaCore.Types.LeftEdge?1:-1
 property real leap:0
 property real wide:1
 property real high:1
 readonly property var rise:[.2,.75,.45,1,1,1]
 readonly property var fall:[.55,0,.8,.25,1,1]
 signal clicked()
 implicitWidth:38;implicitHeight:40
 Accessible.role:Accessible.Button;Accessible.name:label;activeFocusOnTab:true
 Keys.onReturnPressed:click()
 Keys.onSpacePressed:click()
 function click(){if(b.animated&&!colors.calm&&b.hopMs>0)hop.restart();b.clicked()}
 Rectangle{anchors.fill:parent;anchors.margins:2;radius:14;color:mouse.containsMouse?colors.hover:"transparent";Behavior on color{enabled:b.animated;ColorAnimation{duration:Math.round(140*colors.motionScale)}}}
 Item{
  id:art;anchors.centerIn:parent;width:25;height:25
  scale:mouse.pressed?(colors.calm?.92:.86):mouse.containsMouse?(colors.calm?1.06:1.13):1
  Behavior on scale{enabled:b.animated;NumberAnimation{duration:Math.round(160*colors.motionScale);easing.type:Easing.OutCubic}}
  transform:[Translate{x:b.vertical?b.leap*b.direction:0;y:b.vertical?0:b.leap*b.direction},Scale{origin.x:b.vertical?(b.direction>0?0:art.width):art.width/2;origin.y:b.vertical?art.height/2:(b.direction>0?0:art.height);xScale:b.vertical?b.high:b.wide;yScale:b.vertical?b.wide:b.high}]
  SystemGlyph{id:icon;anchors.fill:parent;source:b.iconSource;useVector:b.symbolic||b.iconSource==="user-desktop";fallbackMask:b.symbolic;ink:colors.fg;visible:b.iconSource!=="start-here-kde"&&valid}
  StartButtonArt{visible:b.iconSource==="start-here-kde";anchors.fill:parent;style:b.startStyle;picture:b.startPicture;accent:b.accent}
  Text{font.family:colors.fontFamily;visible:b.iconSource!=="start-here-kde"&&!icon.valid;anchors.centerIn:parent;text:b.label.slice(0,1).toUpperCase();color:b.symbolic?colors.fg:b.accent;font.pixelSize:colors.px(17);font.bold:true}
 }
 Rectangle{anchors.horizontalCenter:parent.horizontalCenter;anchors.bottom:parent.bottom;anchors.bottomMargin:2;width:b.selected?13:0;height:3;radius:1.5;color:b.accent
 Behavior on width{enabled:b.animated;NumberAnimation{duration:Math.round(160*colors.motionScale);easing.type:Easing.OutCubic}}}
 // Exact upstream hop keyframe fractions (play.rs), including squashing on two landings.
 ParallelAnimation{
  id:hop
  SequentialAnimation{
   NumberAnimation{target:b;property:"leap";to:0;duration:Math.round(b.hopMs*.08);easing.type:Easing.BezierSpline;easing.bezierCurve:b.fall}
   NumberAnimation{target:b;property:"leap";to:5;duration:Math.round(b.hopMs*.28);easing.type:Easing.BezierSpline;easing.bezierCurve:b.rise}
   NumberAnimation{target:b;property:"leap";to:0;duration:Math.round(b.hopMs*.28);easing.type:Easing.BezierSpline;easing.bezierCurve:b.fall}
   NumberAnimation{target:b;property:"leap";to:.8;duration:Math.round(b.hopMs*.16);easing.type:Easing.BezierSpline;easing.bezierCurve:b.rise}
   NumberAnimation{target:b;property:"leap";to:0;duration:Math.round(b.hopMs*.20);easing.type:Easing.BezierSpline;easing.bezierCurve:b.fall}
  }
  SequentialAnimation{
   NumberAnimation{target:b;property:"wide";to:1.08;duration:Math.round(b.hopMs*.08);easing.type:Easing.BezierSpline;easing.bezierCurve:b.fall}
   NumberAnimation{target:b;property:"wide";to:.95;duration:Math.round(b.hopMs*.16);easing.type:Easing.BezierSpline;easing.bezierCurve:b.rise}
   NumberAnimation{target:b;property:"wide";to:.98;duration:Math.round(b.hopMs*.36);easing.type:Easing.BezierSpline;easing.bezierCurve:b.fall}
   NumberAnimation{target:b;property:"wide";to:1.10;duration:Math.round(b.hopMs*.10);easing.type:Easing.BezierSpline;easing.bezierCurve:b.rise}
   NumberAnimation{target:b;property:"wide";to:1;duration:Math.round(b.hopMs*.30);easing.type:Easing.BezierSpline;easing.bezierCurve:b.rise}
  }
  SequentialAnimation{
   NumberAnimation{target:b;property:"high";to:.88;duration:Math.round(b.hopMs*.08);easing.type:Easing.BezierSpline;easing.bezierCurve:b.fall}
   NumberAnimation{target:b;property:"high";to:1.07;duration:Math.round(b.hopMs*.16);easing.type:Easing.BezierSpline;easing.bezierCurve:b.rise}
   NumberAnimation{target:b;property:"high";to:1.02;duration:Math.round(b.hopMs*.36);easing.type:Easing.BezierSpline;easing.bezierCurve:b.fall}
   NumberAnimation{target:b;property:"high";to:.88;duration:Math.round(b.hopMs*.10);easing.type:Easing.BezierSpline;easing.bezierCurve:b.rise}
   NumberAnimation{target:b;property:"high";to:1;duration:Math.round(b.hopMs*.30);easing.type:Easing.BezierSpline;easing.bezierCurve:b.rise}
  }
 }
 MouseArea{id:mouse;anchors.fill:parent;hoverEnabled:true;cursorShape:Qt.PointingHandCursor;onClicked:b.click()}
 QQC2.ToolTip.visible:mouse.containsMouse&&label.length>0
 QQC2.ToolTip.delay:550
 QQC2.ToolTip.text:label
}
