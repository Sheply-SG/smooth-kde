// SPDX-License-Identifier: GPL-3.0-only
// Native KDE pager, with scoped opt-in wheel and exact guarded desktop mutations.
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.taskmanager as Tasks
import org.kde.plasma.plasma5support as Plasma5Support
import org.kde.plasma.plasmoid
import "DesktopPagerMath.js" as Pager
RowLayout {
    id:view
    property color accent:"#a88bff"
    property bool compact:false
    property bool wheelSwitch:Plasmoid.configuration.desktopWheelSwitch===true
    property bool clickOverview:Plasmoid.configuration.desktopClickOverview===true
    property int wheelRemainder:0
    property double lastWheel:0
    property var proposal:null
    property bool switchPending:false
    property string resultMessage:""
    readonly property var ids:Array.from(desktops.desktopIds||[]).map(String)
    readonly property int currentRow:Pager.indexOf(ids,desktops.currentDesktop)
    readonly property string currentId:currentRow>=0?ids[currentRow]:""
    readonly property int compactButtonWidth:Math.min(Math.max(1,Math.floor(width)),colors.unit(30))
    readonly property int compactSlots:Math.max(1,Math.min(3,Math.floor((width+3)/(compactButtonWidth+3))))
    readonly property bool canMutate:Pager.uuid(currentId)&&ids.length===desktops.numberOfDesktops&&ids.length>=1&&ids.length<=20
    readonly property string binary:"'"+decodeURIComponent(Qt.resolvedUrl("../bin/smooth-kde-core").toString().replace(/^file:\/\//,"")).replace(/'/g,"'\\''")+"'"
    ThemePalette{id:colors}
    Tasks.VirtualDesktopInfo{id:desktops}
    Plasma5Support.DataSource{
       id:command;engine:"executable";connectedSources:[]
       onNewData:function(source,data){
          command.disconnectSource(source)
          if(source.includes("--desktop-action ")){
             let value=null;try{value=JSON.parse(String(data.stdout||""))}catch(e){}
             if(source.includes("--desktop-action switch ")){
                 view.switchPending=false
                 view.resultMessage=value?.ok?"":qsTr("Изменение рабочего стола не подтверждено. Проверьте текущее состояние.")
             }else view.resultMessage=value?.ok?qsTr("Запрос выполнен"):qsTr("Изменение рабочего стола не подтверждено. Проверьте текущее состояние.")
          }
       }
    }
    function nativeAction(action,id,count){
       if(action==="overview"||action==="manage"){command.connectSource(binary+" --desktop-action "+action);return}
       if(!["add","remove"].includes(action)||!Pager.uuid(id)||!Number.isInteger(count)||count<1||count>20)return
       command.connectSource(binary+" --desktop-action "+action+" "+id+" "+count)
    }
    function change(row,allowOverview){
       if(switchPending||!Number.isInteger(row)||row<0||row>=ids.length||currentRow<0||ids.length!==desktops.numberOfDesktops||ids.length>20)return false
       if(row===currentRow){if(allowOverview&&clickOverview)nativeAction("overview");return false}
       const id=ids[row]
       if(Pager.uuid(id)&&Pager.uuid(currentId)){
           switchPending=true
           command.connectSource(binary+" --desktop-action switch "+id+" "+currentId+" "+ids.length)
       }
       else if(/^\d+$/.test(id)&&/^\d+$/.test(currentId)&&row<20)command.connectSource("qdbus6 org.kde.kglobalaccel /component/kwin org.kde.kglobalaccel.Component.invokeShortcut 'Switch to Desktop "+(row+1)+"'")
       else return false
       return true
    }
    function wheel(event){
       if(!wheelSwitch||currentRow<0||ids.length<2){event.accepted=false;return}
       wheelRemainder+=event.angleDelta.y||event.angleDelta.x
       if(Math.abs(wheelRemainder)>=120){
          const dir=wheelRemainder>0?-1:1;wheelRemainder%=120
          if(Date.now()-lastWheel>120){lastWheel=Date.now();change(Pager.step(currentRow,ids.length,dir,desktops.navigationWrappingAround===1),false)}
       }
       event.accepted=true
    }
    function propose(op){
       if(switchPending||!canMutate||!["add","remove"].includes(op)||op==="remove"&&ids.length<2||op==="add"&&ids.length>=20)return
       proposal={op:op,id:currentId,count:ids.length,name:desktops.desktopNames[currentRow]||String(currentRow+1)}
       confirmation.open()
    }
    function confirmProposal(){
       const q=proposal;proposal=null
       if(!Pager.matches(q,currentId,ids.length)){resultMessage=qsTr("Рабочий стол изменился. Повторите действие.");return}
       nativeAction(q.op,q.id,q.count)
    }
    visible:desktops.numberOfDesktops>0
    WheelHandler{id:wheelHandler;target:null;enabled:view.wheelSwitch;acceptedDevices:PointerDevice.Mouse|PointerDevice.TouchPad;onWheel:event=>view.wheel(event)}
    TapHandler{acceptedButtons:Qt.RightButton;onTapped:menu.popup()}
    Text{Layout.minimumWidth:0;wrapMode:Text.WrapAtWordBoundaryOrAnywhere;font.family:colors.fontFamily;visible:!view.compact;text:qsTr("Рабочие столы");color:colors.fg;font.bold:true;Layout.fillWidth:true}
    Flow{
       Layout.minimumWidth:0;Layout.fillWidth:true;spacing:3
       Repeater{
          model:Pager.rows(view.ids.length,view.currentRow,view.compact,view.compactSlots)
          GlassButton{
             required property int modelData
             width:view.compact?view.compactButtonWidth:implicitWidth
             height:view.compact?Math.min(view.height,implicitHeight):implicitHeight
             leftPadding:view.compact?colors.unit(4):colors.unit(10);rightPadding:leftPadding
             compactLabel:true
             text:String(modelData+1);accent:view.accent;checkable:true;checked:modelData===view.currentRow
             Accessible.name:desktops.desktopNames[modelData]||i18n("Рабочий стол %1",modelData+1)
             onClicked:view.change(modelData,true)
             Keys.onMenuPressed:menu.popup()
          }
       }
    }
    GlassButton{visible:!view.compact;text:"⋯";Accessible.name:qsTr("Действия с рабочими столами");onClicked:menu.popup()}
    QQC2.Menu{
       id:menu
       QQC2.MenuItem{text:qsTr("Обзор");onTriggered:view.nativeAction("overview")}
       QQC2.MenuItem{text:qsTr("Добавить рабочий стол");enabled:view.canMutate&&view.ids.length<20;onTriggered:view.propose("add")}
       QQC2.MenuItem{text:qsTr("Удалить текущий рабочий стол");enabled:view.canMutate&&view.ids.length>1;onTriggered:view.propose("remove")}
       QQC2.MenuItem{text:qsTr("Настройки рабочих столов KDE");onTriggered:view.nativeAction("manage")}
    }
    QQC2.Dialog{
       id:confirmation;modal:true;standardButtons:QQC2.Dialog.Ok|QQC2.Dialog.Cancel
       title:view.proposal?.op==="remove"?qsTr("Удалить рабочий стол?"):qsTr("Добавить рабочий стол?")
       // The message wraps against an explicit width independent of Fusion
       // Dialog's implicit content/header/footer geometry.
       readonly property real dialogWidth:Math.min(360,Math.max(220,view.Window.window?.width||360))
       readonly property real bodyWidth:Math.max(100,dialogWidth-24)
       padding:12
       width:dialogWidth
       contentWidth:bodyWidth
       contentHeight:Math.max(colors.line(12),Math.ceil(bodyText.contentHeight))
       x:Math.max(0,(view.width-dialogWidth)/2)
       contentItem:Item{
           implicitWidth:confirmation.bodyWidth
           implicitHeight:Math.max(colors.line(12),Math.ceil(bodyText.contentHeight))
           Text{
               id:bodyText
               width:confirmation.bodyWidth
               height:Math.ceil(contentHeight)
               text:view.proposal?.op==="remove"?i18n("Рабочий стол «%1» будет удалён. Его окна могут быть перемещены на другие рабочие столы.",view.proposal?.name||""):qsTr("Создать новый рабочий стол в конце списка?")
               textFormat:Text.PlainText;wrapMode:Text.Wrap;color:colors.fg;font.family:colors.fontFamily;font.pixelSize:colors.px(12)
           }
       }
       onAccepted:view.confirmProposal()
       onRejected:view.proposal=null
    }
    QQC2.ToolTip.visible:resultMessage.length>0
    QQC2.ToolTip.text:resultMessage
    Timer{interval:3500;running:resultMessage.length>0;onTriggered:view.resultMessage=""}
}
