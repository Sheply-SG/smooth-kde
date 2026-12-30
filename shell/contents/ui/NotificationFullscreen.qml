// SPDX-License-Identifier: GPL-3.0-only
// Only loaded after explicit opt-in; verified KDE taskmanager read-only role enums.
// No title, app name, window ID, geometry of window itself, actions, or KWin script.
import QtQuick
import org.kde.taskmanager as Tasks
import "NotificationDisplay.js" as Display
Item{
    id:probe;width:0;height:0
    property rect ownScreen:Qt.rect(0,0,0,0)
    property string stateValue:"unknown"
    function sample(){
        try{
            const row=nativeTasks.activeTask
            const role=k=>nativeTasks.data(row,k)
            stateValue=Display.fullscreenState(role(Tasks.AbstractTasksModel.IsActive),
                role(Tasks.AbstractTasksModel.IsWindow),role(Tasks.AbstractTasksModel.IsFullScreen),
                role(Tasks.AbstractTasksModel.ScreenGeometry),ownScreen)
        }catch(e){stateValue="unknown"}
    }
    Tasks.TasksModel{id:nativeTasks;groupMode:Tasks.TasksModel.GroupDisabled;launcherList:[];filterByScreen:false}
    Connections{
        target:nativeTasks;ignoreUnknownSignals:true
        function onActiveTaskChanged(){probe.sample()}
        function onDataChanged(){probe.sample()}
        function onCountChanged(){probe.sample()}
    }
    onOwnScreenChanged:sample()
    Timer{interval:750;repeat:true;running:probe.visible;triggeredOnStart:true;onTriggered:probe.sample()}
}
