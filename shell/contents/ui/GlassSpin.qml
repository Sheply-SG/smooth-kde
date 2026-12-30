import QtQuick
import QtQuick.Controls as QQC2
QQC2.SpinBox {
 id:s
 ThemePalette{id:colors}
 font.family:colors.fontFamily;font.pixelSize:colors.px(13)
 implicitHeight:Math.max(colors.unit(34),colors.line(13)+colors.unit(14))
 implicitWidth:Math.max(colors.unit(100),Math.ceil(valueMetrics.advanceWidth)+leftPadding+rightPadding+colors.unit(12))
 TextMetrics{id:valueMetrics;font:s.font;text:s.textFromValue(s.value,s.locale)}
 contentItem:TextInput{font:s.font;text:s.textFromValue(s.value,s.locale);color:colors.fg;horizontalAlignment:Text.AlignHCenter;verticalAlignment:Text.AlignVCenter;readOnly:!s.editable;validator:s.validator;selectByMouse:true}
 background:Rectangle{radius:10;color:colors.tile;border.width:1;border.color:colors.border}
 up.indicator:Rectangle{x:s.width-width;height:s.height;width:colors.unit(24);color:s.up.pressed?"#50ffffff":"transparent";radius:8;Text{text:"+";anchors.centerIn:parent;color:colors.fg;font.pixelSize:colors.px(17)}}
 down.indicator:Rectangle{x:0;height:s.height;width:colors.unit(24);color:s.down.pressed?"#50ffffff":"transparent";radius:8;Text{text:"−";anchors.centerIn:parent;color:colors.fg;font.pixelSize:colors.px(17)}}
 leftPadding:colors.unit(24);rightPadding:colors.unit(24)
}
