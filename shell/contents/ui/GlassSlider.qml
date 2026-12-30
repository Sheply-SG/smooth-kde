import QtQuick
import QtQuick.Controls as QQC2
QQC2.Slider {
 id:s
 property color accent:"#8b72ff"
 ThemePalette{id:colors}
 implicitHeight:32;opacity:enabled?1:.45
 background:Rectangle{x:s.leftPadding;y:s.topPadding+s.availableHeight/2-height/2;width:s.availableWidth;height:26;radius:13;color:colors.hover
  Rectangle{width:s.visualPosition*parent.width;height:parent.height;radius:13;color:s.accent}}
 handle:Rectangle{x:s.leftPadding+s.visualPosition*(s.availableWidth-width);y:s.topPadding+s.availableHeight/2-height/2;width:14;height:14;radius:7;color:s.pressed?"#b69aff":colors.light?"#ffffff":"#eee5ff";border.color:"#70a88bff";scale:s.pressed?1.12:1;Behavior on scale{SpringAnimation{spring:3;damping:.35}}}
}
