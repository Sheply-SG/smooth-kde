import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import "VisualMath.js" as Visual
QQC2.Button {
 id:b
 ThemePalette{id:colors}
 property color accent:colors.accentColor
 property real clickX:width/2
 property real clickY:height/2
 // Wrap resource labels before raising a button's height. Native Qt applies DPI.
 property bool compactLabel:false
 property bool leadingLabel:false
 property bool centeredIconOnly:false
 font.family:colors.fontFamily
 font.pixelSize:colors.px(12)
 font.weight:Font.Medium
 Accessible.name:text
 leftPadding:colors.unit(10);rightPadding:colors.unit(10)
 topPadding:colors.unit(6);bottomPadding:colors.unit(6)
 TextMetrics{id:labelMetrics;font:label.font;text:b.text}
 // Exact text metrics, including glyph extent, and a small rounding guard.
 readonly property real naturalLabelWidth:Math.ceil(Math.max(labelMetrics.advanceWidth,labelMetrics.boundingRect.width,labelMetrics.tightBoundingRect.width))+colors.unit(2)
 readonly property bool labelClipped:label.truncated
 implicitWidth:Math.max(colors.unit(34),(compactLabel?naturalLabelWidth:Math.ceil(labelMetrics.advanceWidth))+leftPadding+rightPadding+(icon.name?(compactLabel?colors.unit(18)+(text?colors.unit(6):0):colors.unit(24)):0))
 implicitHeight:Math.max(colors.unit(34),Math.ceil(label.implicitHeight)+topPadding+bottomPadding,icon.name?colors.unit(18)+topPadding+bottomPadding:0)
 Layout.minimumWidth:Math.min(implicitWidth,colors.unit(34))
 QQC2.ToolTip.visible:hovered&&labelClipped
 QQC2.ToolTip.delay:500
 QQC2.ToolTip.text:text
 hoverEnabled:true
 opacity:enabled?1:.4
 scale:b.down&&colors.motionAllowed&&!colors.contrast?.965:1
 Behavior on scale{enabled:colors.motionAllowed;NumberAnimation{duration:Math.round(155*colors.motionScale);easing.type:Easing.BezierSpline;easing.bezierCurve:Visual.springBezier(32/colors.motionScale,1,155*colors.motionScale)}}
 PointHandler{id:pressObserver;acceptedButtons:Qt.LeftButton;onActiveChanged:if(active){b.clickX=point.position.x;b.clickY=point.position.y}}
 Connections{target:b;function onClicked(){bloom.trigger(b.clickX,b.clickY)}}
 background:Rectangle{
   radius:11
   color:b.down?Qt.rgba(b.accent.r,b.accent.g,b.accent.b,.22):b.checked?Qt.rgba(b.accent.r,b.accent.g,b.accent.b,.20):b.hovered?colors.hover:colors.tile
   border.width:colors.contrast?2:1
   border.color:colors.contrast?colors.border:b.checked?b.accent:b.hovered?Qt.rgba(b.accent.r,b.accent.g,b.accent.b,.4):colors.border
   Behavior on color{enabled:colors.motionAllowed;ColorAnimation{duration:Math.round(140*colors.motionScale)}}
   ClickBloom{id:bloom;anchors.fill:parent;corner:parent.radius;tint:b.accent;animated:colors.motionAllowed&&!colors.contrast;duration:420*colors.motionScale}
 }
 contentItem:RowLayout{
   spacing:colors.unit(6)
   Item{visible:!!b.icon.name;Layout.preferredWidth:colors.unit(18);Layout.preferredHeight:colors.unit(18);Layout.fillWidth:b.centeredIconOnly&&!b.text
       SystemGlyph{anchors.centerIn:parent;width:colors.unit(18);height:colors.unit(18);source:b.icon.name;ink:colors.fg;fallbackColor:ink}
   }
   Text{id:label;font:b.font;text:b.text;textFormat:Text.PlainText;visible:!!text;color:colors.fg;horizontalAlignment:b.leadingLabel?(b.mirrored?Text.AlignRight:Text.AlignLeft):Text.AlignHCenter;verticalAlignment:Text.AlignVCenter
        wrapMode:b.compactLabel?Text.NoWrap:Text.WrapAtWordBoundaryOrAnywhere
        elide:b.compactLabel?Text.ElideRight:Text.ElideNone
        Layout.fillWidth:true;Layout.minimumWidth:0
   }
 }
}
