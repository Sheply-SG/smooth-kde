import QtQuick
import QtTest
import org.kde.taskmanager as Tasks
TestCase {
 name:"NativeModelShape"
 Tasks.TasksModel{id:m;groupMode:Tasks.TasksModel.GroupDisabled;launcherList:[];filterByScreen:false;filterByVirtualDesktop:false;filterByActivity:false;filterMinimized:false;filterHidden:false}
 Tasks.TasksModel{id:other;groupMode:Tasks.TasksModel.GroupDisabled;launcherList:[]}
 function test_shape(){
   console.log("QA DIRECT",typeof m.filterSkipTaskbar,typeof m.sourceModel)
   let p=m
   for(let i=0;i<8&&p;i++){
     console.log("QA NODE",i,typeof p.filterSkipTaskbar,p.filterSkipTaskbar,typeof p.sourceModel)
     if(typeof p.filterSkipTaskbar==="boolean"){
       console.log("QA FILTER",p.filterSkipTaskbar,p.filterSkipPager,p.filterByRegion,p.filterByScreen,p.filterByVirtualDesktop,p.filterByActivity,p.filterMinimized,p.filterNotMinimized,p.filterNotMaximized,p.filterHidden)
       p.filterSkipTaskbar=false
       compare(p.filterSkipTaskbar,false);compare(other.sourceModel.sourceModel.filterSkipTaskbar,true);verify(p!==other.sourceModel.sourceModel)
       console.log("QA FILTER_CHANGED",p.filterSkipTaskbar)
       return
     }
     p=p.sourceModel
   }
   console.log("QA FILTER_NOT_EXPOSED")
 }
}
