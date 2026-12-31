// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import QtQuick.Window
import org.kde.kirigami as Kirigami
Item {
    id:card
    ThemePalette{id:colors}
    property string appName:""
    property string iconName:"dialog-information"
    property string title:""
    property string body:""
    property bool critical:false
    property bool hasDefault:false
    property real remaining:1
    property bool animated:true
    property bool countingDown:false
    property int countdownMs:15000
    signal expired()
    NotificationCountdown{id:countdown;active:card.countingDown;motion:card.animated&&colors.motionAllowed;durationMs:card.countdownMs;sampledRemaining:card.remaining;onExpired:card.expired()}
    signal dismiss()
    signal activate(var activationWindow)
    implicitWidth:colors.unit(372)
    implicitHeight:box.implicitHeight+30
    // High-opacity, theme-aware glass. No desktop capture or private image access.
    Rectangle{anchors.fill:parent;anchors.margins:5;radius:23;color:colors.light?"#16000000":"#48000000"}
    Rectangle {
        anchors.fill:parent;anchors.margins:2;radius:21
        border.width:1;border.color:colors.contrast?colors.border:(colors.light?"#d3c9e6":"#787089")
        gradient:Gradient{
            GradientStop{position:0;color:colors.contrast?colors.surface:Qt.tint(colors.surface,Qt.rgba(colors.accentColor.r,colors.accentColor.g,colors.accentColor.b,.08))}
            GradientStop{position:1;color:colors.surface}
        }
        Rectangle{anchors.left:parent.left;anchors.right:parent.right;anchors.bottom:parent.bottom;anchors.leftMargin:18;anchors.rightMargin:18;anchors.bottomMargin:6;height:3;radius:2;color:colors.field
            Rectangle{objectName:"notificationTimerStrip";width:parent.width*countdown.fraction;height:parent.height;radius:2;color:card.critical?colors.warningText:colors.accentColor}
        }
        QQC2.Button {
            id:cardAction
            objectName:"notificationCardAction"
            anchors.fill:parent
            hoverEnabled:true
            focusPolicy:Qt.StrongFocus
            text:""
            Accessible.name:(card.hasDefault?i18n("Открыть в приложении"):i18n("Уведомления"))+" · "+card.appName
            Accessible.description:card.title
            onClicked:card.activate(card.Window.window)
            Keys.priority:Keys.BeforeItem
            Keys.onPressed:event=>{
                if([Qt.Key_Return,Qt.Key_Enter,Qt.Key_Space].includes(event.key)){
                    event.accepted=true
                    if(!event.isAutoRepeat)card.activate(card.Window.window)
                }
            }
            contentItem:Item{}
            background:Rectangle{
                radius:21;color:cardAction.down?colors.hover:"transparent"
                border.width:cardAction.activeFocus?2:cardAction.hovered?1:0
                border.color:colors.accentColor
            }
        }
        HoverHandler{cursorShape:Qt.PointingHandCursor}
        ColumnLayout {
            id:box;anchors.left:parent.left;anchors.right:parent.right;anchors.top:parent.top;anchors.margins:13;spacing:7
            RowLayout {
                Layout.fillWidth:true;spacing:10
                Rectangle{Layout.preferredWidth:42;Layout.preferredHeight:42;radius:13;color:colors.tile;border.width:1;border.color:colors.border
                    Kirigami.Icon{id:appGlyph;anchors.centerIn:parent;width:30;height:30;source:card.iconName==="dialog-information"?"":card.iconName}
                    Text{anchors.centerIn:parent;visible:card.iconName==="dialog-information"||!appGlyph.valid||appGlyph.status!==Kirigami.Icon.Ready||appGlyph.paintedWidth<=0
                        text:Array.from(card.appName.trim())[0]?.toUpperCase()||"•";textFormat:Text.PlainText
                        font.family:colors.fontFamily;font.pixelSize:colors.px(21);font.bold:colors.headingBold;color:colors.accentColor}
                }
                ColumnLayout{
                    Layout.fillWidth:true;Layout.minimumWidth:0;spacing:2
                    Text{Layout.fillWidth:true;font.family:colors.fontFamily;font.pixelSize:colors.px(15);font.bold:colors.headingBold;color:colors.fg;text:card.appName||i18n("Уведомления");textFormat:Text.PlainText;elide:Text.ElideRight}
                    Text{Layout.fillWidth:true;font.family:colors.fontFamily;font.pixelSize:colors.px(11);color:card.critical?colors.warningText:colors.muted;text:i18n("Новое уведомление");textFormat:Text.PlainText;elide:Text.ElideRight}
                }
                GlassButton{objectName:"notificationCardClose";Layout.preferredWidth:34;text:"×";compactLabel:true;Accessible.name:i18n("Скрыть текущее в капсуле");onClicked:card.dismiss()}
            }
            Text{visible:!!card.title;Layout.fillWidth:true;Layout.minimumWidth:0;font.family:colors.fontFamily;font.pixelSize:colors.px(14);font.bold:colors.headingBold;color:colors.fg;text:card.title;textFormat:Text.PlainText;wrapMode:Text.WrapAtWordBoundaryOrAnywhere;maximumLineCount:2;elide:Text.ElideRight}
            Text{visible:!!card.body;Layout.fillWidth:true;Layout.minimumWidth:0;font.family:colors.fontFamily;font.pixelSize:colors.px(12);color:colors.muted;text:card.body;textFormat:Text.PlainText;wrapMode:Text.WrapAtWordBoundaryOrAnywhere;maximumLineCount:4;elide:Text.ElideRight}
        }
    }
}
