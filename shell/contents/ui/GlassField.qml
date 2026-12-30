import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
QQC2.TextField {
 id:f
 ThemePalette{id:colors}
 Layout.minimumWidth:Math.min(implicitWidth,colors.unit(70))
 font.family:colors.fontFamily
 implicitHeight:Math.max(colors.unit(40),Math.ceil(contentHeight)+topPadding+bottomPadding)
 topPadding:colors.unit(8);bottomPadding:colors.unit(8)
 property string fullHint:""
 property string shortHint:""
 placeholderText:fullHint?(shortHint&&placeholderMetrics.advanceWidth>Math.max(0,width-leftPadding-rightPadding)?shortHint:fullHint):""
 Accessible.name:fullHint||placeholderText
 TextMetrics{id:placeholderMetrics;font:f.font;text:f.fullHint||f.placeholderText}
 QQC2.ToolTip.visible:f.hovered&&!f.text&&(placeholderMetrics.advanceWidth>Math.max(0,f.width-f.leftPadding-f.rightPadding)||f.fullHint&&f.placeholderText!==f.fullHint)
 QQC2.ToolTip.delay:500
 QQC2.ToolTip.text:f.fullHint||f.placeholderText
 color:colors.fg;placeholderTextColor:colors.muted
 selectionColor:"#7d56d9";selectedTextColor:"white"
 font.pixelSize:colors.px(14);leftPadding:colors.unit(12);rightPadding:colors.unit(12)
 background:Rectangle{radius:13;color:colors.field;border.width:1;border.color:f.activeFocus?"#bd9cff":colors.border;Behavior on border.color{ColorAnimation{duration:120}}}
}
