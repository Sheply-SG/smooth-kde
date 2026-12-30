// SPDX-License-Identifier: GPL-3.0-only
// Only user-selected local task metadata. Native navigation never includes prompts or arbitrary commands.
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
ColumnLayout {
    id:root
    property var targetData: null
    property bool loading:false
    property bool selected:false
    property var proposal:null
    property string resultMessage:""
    signal chooseRequested()
    signal reloadRequested()
    signal exportRequested()
    signal openRequested(string token,string action)
    signal clearRequested()
    ThemePalette{id:colors}
    function clear(){proposal=null}
    function statusName(s){
        switch(s){
        case "working": return i18n("Работает")
        case "waiting": return i18n("Ожидает")
        case "done": return i18n("Завершено")
        case "failed": return i18n("Ошибка")
        case "idle": return i18n("Неактивно")
        default: return i18n("Неизвестно")
        }
    }
    function providerName(s){
        switch(s){
        case "t3":return "T3 Code"
        case "opencode":return "OpenCode"
        case "codex":return "Codex"
        case "claude":return "Claude"
        case "copilot":return "GitHub Copilot"
        case "gemini":return "Gemini"
        case "antigravity":return "Antigravity"
        default:return i18n("Другой провайдер")
        }
    }
    function propose(row,action){
        if(!row||!/^[a-f0-9]{16}$/.test(String(row.token)))return
        if(action==="task"&&row.can_open_task===true||action==="workspace"&&row.can_open_workspace===true)
            proposal={row:row,action:action}
    }
    onTargetDataChanged:proposal=null
    Text{Layout.minimumWidth:0;Layout.fillWidth:true;font.family:colors.fontFamily;color:colors.fg;font.bold:true;font.pixelSize:colors.px(16);text:i18n("Локальные задачи ИИ")}
    Text{Layout.minimumWidth:0;Layout.fillWidth:true;font.family:colors.fontFamily;color:colors.muted;font.pixelSize:colors.px(12);wrapMode:Text.WordWrap
        text:i18n("Выбери специально подготовленный smooth-agent-targets-v1 JSON только с локальными ID и статусами. Smooth не читает историю диалогов, аккаунты или содержимое проектов.")
    }
    RowLayout{Layout.minimumWidth:0;Layout.fillWidth:true
        GlassButton{text:i18n("Выбрать экспорт задач");Layout.fillWidth:true;onClicked:root.chooseRequested()}
        GlassButton{text:i18n("Сбросить");enabled:root.selected;onClicked:root.clearRequested()}
    }
    RowLayout{Layout.minimumWidth:0;Layout.fillWidth:true;visible:root.selected
        GlassButton{text:i18n("Обновить");enabled:!root.loading;Layout.fillWidth:true;onClicked:root.reloadRequested()}
        GlassButton{text:i18n("Экспорт только числа задач");enabled:root.targetData?.ok===true&&!root.loading;Layout.fillWidth:true;onClicked:root.exportRequested()}
    }
    Text{Layout.minimumWidth:0;Layout.fillWidth:true;visible:root.loading;font.family:colors.fontFamily;color:colors.muted;text:i18n("Проверка выбранного файла…")}
    Text{Layout.minimumWidth:0;Layout.fillWidth:true;visible:root.selected&&!root.loading&&root.targetData?.ok!==true;font.family:colors.fontFamily;color:colors.muted;wrapMode:Text.WordWrap
        text:i18n("Файл не прошёл проверку. Нужен свежий локальный экспорт с известными полями и доступными папками проектов.")
    }
    Text{Layout.minimumWidth:0;Layout.fillWidth:true;visible:root.targetData?.ok===true&&root.targetData?.stale===true;font.family:colors.fontFamily;color:colors.muted;wrapMode:Text.WordWrap
        text:i18n("Экспорт устарел: действия недоступны. Подготовь новый экспорт.")
    }
    Text{Layout.minimumWidth:0;Layout.fillWidth:true;visible:root.targetData?.ok===true&&Number.isFinite(root.targetData?.observed_at);font.family:colors.fontFamily;color:colors.muted;wrapMode:Text.WordWrap
        text:root.targetData?.observed_at?i18n("Наблюдение: %1",Qt.formatDateTime(new Date(root.targetData.observed_at*1000),"dd.MM HH:mm")):""
    }
    Repeater {
        model:root.targetData?.ok===true?root.targetData.items||[]:[]
        Rectangle {
            id:panel
            required property var modelData
            Layout.minimumWidth:0;Layout.fillWidth:true;implicitHeight:contents.implicitHeight+colors.unit(12)
            color:colors.tile;border.color:colors.border;radius:colors.unit(10)
            ColumnLayout{id:contents;anchors.fill:parent;anchors.margins:colors.unit(6);spacing:colors.unit(5)
                AdaptiveText{Layout.minimumWidth:0;Layout.fillWidth:true;font.family:colors.fontFamily;color:colors.fg;elide:Text.ElideRight;text:root.providerName(panel.modelData.provider)+" · "+i18n("Задача %1",panel.modelData.ordinal)+" · "+root.statusName(panel.modelData.status)}
                RowLayout{Layout.minimumWidth:0;Layout.fillWidth:true
                    GlassButton{text:i18n("Открыть задачу");Layout.fillWidth:true;enabled:panel.modelData.can_open_task===true&&!root.loading;onClicked:root.propose(panel.modelData,"task")}
                    GlassButton{text:i18n("Папка проекта");Layout.fillWidth:true;enabled:panel.modelData.can_open_workspace===true&&!root.loading;onClicked:root.propose(panel.modelData,"workspace")}
                }
                Text{Layout.minimumWidth:0;Layout.fillWidth:true;visible:panel.modelData.can_open_task!==true&&root.targetData?.stale!==true;font.family:colors.fontFamily;color:colors.muted;font.pixelSize:colors.px(11);wrapMode:Text.WordWrap
                    text:panel.modelData.can_open_workspace===true?i18n("Нативная навигация не подтверждена; можно открыть только проверенную папку проекта."):i18n("Локальная навигация недоступна на этой системе.")}
            }
        }
    }
    Text{Layout.minimumWidth:0;Layout.fillWidth:true;visible:root.targetData?.ok===true&&root.targetData.items?.length===0;color:colors.muted;font.family:colors.fontFamily;text:i18n("Нет задач в экспорте")}
    Rectangle{
        visible:root.proposal!==null;Layout.fillWidth:true;Layout.minimumWidth:0;color:colors.tile;border.color:colors.border;radius:colors.unit(10);implicitHeight:confirmBox.implicitHeight+colors.unit(12)
        ColumnLayout{id:confirmBox;anchors.fill:parent;anchors.margins:colors.unit(6)
            Text{Layout.minimumWidth:0;Layout.fillWidth:true;wrapMode:Text.WordWrap;color:colors.fg;font.family:colors.fontFamily
                text:root.proposal?(root.proposal.action==="task"?i18n("Открыть выбранную задачу в приложении %1? Запрос модели не отправляется.",root.providerName(root.proposal.row.provider)):i18n("Открыть локальную папку выбранного проекта?")):""}
            RowLayout{Layout.minimumWidth:0;Layout.fillWidth:true
                GlassButton{text:i18n("Отмена");Layout.fillWidth:true;onClicked:root.proposal=null}
                GlassButton{objectName:"confirmTarget";text:i18n("Открыть");Layout.fillWidth:true
                    onClicked:{let p=root.proposal;root.proposal=null;if(p&&/^[a-f0-9]{16}$/.test(String(p.row.token)))root.openRequested(p.row.token,p.action)}}
            }
        }
    }
    Text{Layout.minimumWidth:0;Layout.fillWidth:true;visible:root.resultMessage.length>0;font.family:colors.fontFamily;color:colors.muted;wrapMode:Text.WordWrap;text:root.resultMessage;textFormat:Text.PlainText}
    Text{Layout.minimumWidth:0;Layout.fillWidth:true;font.family:colors.fontFamily;color:colors.muted;font.pixelSize:colors.px(11);wrapMode:Text.WordWrap
        text:i18n("Экспорт итогов содержит только количество задач по провайдерам и статусам, без ID, путей и токенов. Наличие задачи у провайдера подтверждается только выбранным экспортом.")
    }
}
