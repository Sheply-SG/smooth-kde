// SPDX-License-Identifier: GPL-3.0-only
// Dedicated non-UI task model; no task names, identifiers, captions, icons,
// commands, activation, geometry of windows themselves, or user content.
import QtQuick
import org.kde.taskmanager as Tasks
import "NotificationBannerFullscreenLogic.js" as Evidence
Item {
    id:probe;width:0;height:0
    property rect ownScreen:Qt.rect(0,0,0,0)
    property string stateValue:"unknown"
    property var installedFilter:null
    property bool completed:false
    // KDE 6.4 TasksModel creates a TaskGroupingProxyModel over its OWN
    // TaskFilterProxyModel(q), whose filterSkipTaskbar property is writable.
    // The source chain is an internal API. Verify exact shape, never walk
    // arbitrary QObject hierarchies or touch the dock/shared UI model.
    function filter(){
        try{
            const f=nativeTasks.sourceModel?.sourceModel
            return Evidence.expectedFilter(f)?f:null
        }catch(e){return null}
    }
    function configure(){
        stateValue="unknown";installedFilter=null
        const f=filter()
        if(!f)return
        try{
            f.filterSkipTaskbar=false
            f.filterSkipPager=false
            if(Evidence.unfiltered(f))installedFilter=f
        }catch(e){}
        sample()
    }
    Tasks.TasksModel{
        id:nativeTasks
        groupMode:Tasks.TasksModel.GroupDisabled;launcherList:[]
        filterByScreen:false;filterByVirtualDesktop:false;filterByActivity:false
        filterMinimized:false;filterNotMinimized:false;filterNotMaximized:false;filterHidden:false
    }
    Loader{id:desktopMode;active:true;source:"NotificationDesktopMode.qml";onLoaded:probe.refresh()}
    Connections{target:desktopMode.item;ignoreUnknownSignals:true;function onStateValueChanged(){probe.refresh()}}
    function sample(){
        if(!completed)return
        try{
            const f=filter()
            if(!f||f!==installedFilter||!Evidence.unfiltered(f)||!Number.isInteger(nativeTasks.count)||nativeTasks.count<0||nativeTasks.count>256){stateValue="unknown";return}
            const activeRow=nativeTasks.activeTask
            const activeIndex=activeRow?.valid===true?activeRow.row:-1
            if(!activeRow||typeof activeRow.valid!=="boolean"){stateValue="unknown";return}
            let rows=[]
            for(let i=0;i<nativeTasks.count;i++){
                const row=nativeTasks.index(i,0)
                if(!row||row.valid!==true){stateValue="unknown";return}
                const role=k=>nativeTasks.data(row,k)
                const window=role(Tasks.AbstractTasksModel.IsWindow)
                const active=role(Tasks.AbstractTasksModel.IsActive)
                if(window!==true){rows.push({isWindow:window,active:active});continue}
                const full=role(Tasks.AbstractTasksModel.IsFullScreen)
                rows.push({isWindow:window,active:active,fullscreen:full,
                    minimized:role(Tasks.AbstractTasksModel.IsMinimized),
                    screen:full===true?role(Tasks.AbstractTasksModel.ScreenGeometry):null})
            }
            if(nativeTasks.count!==rows.length){stateValue="unknown";return}
            stateValue=Evidence.evaluate(true,rows,activeIndex,ownScreen,desktopMode.item?.stateValue??null)
        }catch(e){stateValue="unknown"}
    }
    // Never preserve a stale clear state on a new unknown/fullscreen sample.
    // Re-sample after synchronous proxy/model transactions settle; zero-delay
    // follow-up improves recovery without allowing a previously unknown state.
    function refresh(){if(completed){sample();Qt.callLater(probe.sample)}}
    Connections{
        target:nativeTasks;ignoreUnknownSignals:true
        function onActiveTaskChanged(){probe.refresh()}
        function onDataChanged(){probe.refresh()}
        function onCountChanged(){probe.refresh()}
        function onModelReset(){probe.refresh()}
        function onSourceModelChanged(){if(probe.completed)probe.configure()}
    }
    Connections{
        target:probe.installedFilter;ignoreUnknownSignals:true
        function onFilterSkipTaskbarChanged(){probe.refresh()}
        function onFilterSkipPagerChanged(){probe.refresh()}
    }
    onOwnScreenChanged:refresh()
    Component.onCompleted:{completed=true;configure()}
    Timer{interval:750;repeat:true;running:probe.visible;triggeredOnStart:true;onTriggered:probe.sample()}
}
