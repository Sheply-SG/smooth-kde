// SPDX-License-Identifier: GPL-3.0-only
// Capsule-local, metadata only, never opens notification history by itself.
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
Rectangle{
    id:card
    ThemePalette{id:colors}
    property int eventGeneration:0
    property string applicationName:""
    property string iconName:"dialog-information"
    property int count:0
    property bool canMute:false
    property bool critical:false
    property bool showOpen:true
    signal dismiss(int generation)
    signal mute(int generation)
    signal openHistory()
    radius:16;color:colors.surface;border.width:1;border.color:colors.border
    implicitWidth:360
    implicitHeight:Math.max(76,content.implicitHeight+20)
    // Do not click through this local overlay into unrelated page controls.
    MouseArea{anchors.fill:parent;acceptedButtons:Qt.AllButtons;onWheel:wheel=>wheel.accepted=true}
    ColumnLayout{
        id:content
        anchors.left:parent.left;anchors.right:parent.right;anchors.top:parent.top;anchors.margins:10;spacing:5
        RowLayout{
            Layout.fillWidth:true;Layout.minimumWidth:0
            Kirigami.Icon{source:card.iconName;Layout.preferredWidth:24;Layout.preferredHeight:24;isMask:card.iconName==="dialog-information";color:isMask?colors.fg:"transparent"}
            ColumnLayout{
                Layout.fillWidth:true;Layout.minimumWidth:0;spacing:2
                AdaptiveText{Layout.fillWidth:true;Layout.minimumWidth:0;text:card.applicationName||i18n("Уведомления");color:colors.fg;font.family:colors.fontFamily;font.pixelSize:colors.px(14);font.bold:true;elide:Text.ElideRight;textFormat:Text.PlainText}
                Text{Layout.fillWidth:true;Layout.minimumWidth:0;text:i18n("Новые уведомления KDE")+" · "+card.count;color:card.critical?colors.warningText:colors.muted;font.family:colors.fontFamily;font.pixelSize:colors.px(11);wrapMode:Text.WordWrap}
            }
            GlassButton{Layout.preferredWidth:36;compactLabel:true;text:"×";Accessible.name:i18n("Скрыть текущее в капсуле");onClicked:card.dismiss(card.eventGeneration)}
        }
        ActionFlow{
            visible:card.showOpen||card.canMute;Layout.fillWidth:true;Layout.minimumWidth:0
            ActionButton{visible:card.showOpen;text:i18n("Уведомления");onClicked:card.openHistory()}
            ActionButton{visible:card.canMute;text:i18n("Скрыть приложение в капсуле");onClicked:card.mute(card.eventGeneration)}
        }
    }
}
