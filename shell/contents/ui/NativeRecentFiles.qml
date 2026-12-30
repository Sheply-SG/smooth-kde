// SPDX-License-Identifier: GPL-3.0-only
// KDE Plasma's native recent documents model, instantiated only after opt-in.
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.plasma.private.kicker as Kicker
ColumnLayout {
    id:pane
    required property var isCurrent
    signal opened()
    readonly property int count:Math.min(6,recent.count)
    ThemePalette{id:colors}
    Kicker.RecentUsageModel{
        id:recent
        shownItems:Kicker.RecentUsageModel.OnlyDocs
        ordering:Kicker.RecentUsageModel.Recent
    }
    Text{Layout.fillWidth:true;Layout.minimumWidth:0;text:i18n("Недавние файлы KDE");color:colors.muted;wrapMode:Text.WordWrap;font.family:colors.fontFamily}
    AdaptiveText{visible:recent.count===0;Layout.fillWidth:true;text:i18n("Нет недавних файлов KDE");color:colors.muted;wrapMode:Text.WordWrap}
    Repeater{
        model:recent
        QQC2.ItemDelegate{
            required property int index
            required property var model
            readonly property bool localFile:String(model.url||"").startsWith("file:///")
            visible:index<6&&localFile
            enabled:visible&&pane.isCurrent()
            Layout.fillWidth:true;Layout.minimumWidth:0
            implicitHeight:Math.max(colors.unit(37),contentItem.implicitHeight+12)
            QQC2.ToolTip.visible:hovered
            QQC2.ToolTip.text:String(model.display||"")
            QQC2.ToolTip.delay:550
            contentItem:RowLayout{
                Kirigami.Icon{source:model.decoration||"text-x-generic";Layout.preferredWidth:24;Layout.preferredHeight:24}
                AdaptiveText{Layout.fillWidth:true;Layout.minimumWidth:0;text:String(model.display||"");textFormat:Text.PlainText;font.family:colors.fontFamily;color:colors.fg;elide:Text.ElideRight}
            }
            onClicked:{
                if(index>=0&&index<pane.count&&localFile&&pane.isCurrent()&&recent.trigger(index,"",null))pane.opened()
            }
        }
    }
}
