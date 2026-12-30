// SPDX-License-Identifier: GPL-3.0-only
// Local empty-panel wheel only; no global grabs, no wheel handler on descendants.
import QtQuick
import org.kde.taskmanager as Tasks
import org.kde.plasma.plasma5support as Plasma5Support
import "BarWheelLogic.js" as Wheel
MouseArea{
 id:area
 property string mode:"none"
 property bool blocked:true
 property bool vertical:false
 property var rangeProvider:()=>[]
 property string binary:""
 property bool pending:false
 property real remainder:0
 property double lastDispatch:0
 signal volumeChanged(var state)
 readonly property string activeMode:Wheel.mode(mode)
 acceptedButtons:Qt.NoButton
 hoverEnabled:false
 enabled:activeMode!=="none"&&!blocked
 scrollGestureEnabled:true
 onBlockedChanged:remainder=0
 onActiveModeChanged:remainder=0
 Loader{
   id:desktopLoader;active:area.activeMode==="desktops"
   sourceComponent:Item{
     Tasks.VirtualDesktopInfo{id:info}
     readonly property var ids:Array.from(info.desktopIds||[]).map(String)
     readonly property string current:String(info.currentDesktop||"")
     readonly property int count:info.numberOfDesktops
     readonly property bool wrap:info.navigationWrappingAround===1
   }
 }
 Plasma5Support.DataSource{
   id:command;engine:"executable";connectedSources:[]
   onNewData:function(source,data){
      command.disconnectSource(source);area.pending=false
      if(source.includes(" --bar-volume-step ")){
         let result=null;try{result=JSON.parse(String(data.stdout||""))}catch(e){}
         if(data["exit code"]===0&&result?.ok&&result.status==="changed"&&Number.isFinite(result.volume)&&typeof result.muted==="boolean")area.volumeChanged(result)
      }
   }
 }
 function desktopTarget(direction){
    const d=desktopLoader.item
    return d?Wheel.desktopTarget(d.ids,d.current,d.count,d.wrap,direction):null
 }
 function route(event){
   event.accepted=false
   const point=vertical?event.y:event.x,extent=vertical?height:width
   let ranges=[];try{if(typeof rangeProvider==="function")ranges=rangeProvider()}catch(e){}
   if(!enabled||!binary||!Wheel.clearAt(point,extent,ranges)){remainder=0;return}
   const delta=event.angleDelta?.y??0
   const next=Wheel.step(remainder,delta)
   if(!next.valid){remainder=0;return}
   const planned=activeMode==="desktops"?desktopTarget(delta>0?1:-1):null
   if(activeMode==="desktops"&&!planned){remainder=0;return}
   event.accepted=true
   if(pending){remainder=0;return}
   remainder=next.remainder
   if(!next.direction)return
   if(Date.now()-lastDispatch<120){remainder=0;return}
   lastDispatch=Date.now();pending=true
   if(activeMode==="volume")command.connectSource(binary+" --bar-volume-step "+(next.direction>0?"up":"down"))
   else command.connectSource(binary+" --desktop-action switch "+planned.target+" "+planned.current+" "+planned.count)
 }
 onWheel:event=>route(event)
}
