// SPDX-License-Identifier: GPL-3.0-only
// TaskManager native API contracts: KDE plasma-desktop taskmanager applet,
// current installed Plasma 6 SDK. No process enumeration or private capture.
import QtQuick
import QtQml.Models
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami
import org.kde.taskmanager as Tasks
import "UnreadBadge.js" as Unread
import "DockActions.js" as Actions
import "DockMetrics.js" as Metrics
import "DockJumpLogic.js" as Jump

Item {
    id: dock
    required property var taskModel
    property string typeface: Kirigami.Theme.defaultFont.family
    property real fontScale:1
    property real maxPopupWidth:770
    function u(n){return Math.round(n*Math.max(1,fontScale))}
    function px(n){return Math.max(8,Math.round(n*fontScale))}
    property color accent: "#a88bff"
    property bool animated: true
    property bool calmMotion:false
    property real motionScale:1
    property int hopMs:Math.round(520*motionScale)
    // Existing native counters remain; only the title-derived fallback is opt-in.
    property bool titleUnreadBadges:false
    property int badgeRevision:0
    property int panelLocation: PlasmaCore.Types.BottomEdge
    readonly property var pageMetrics:Metrics.layout(count,vertical?height:width,vertical?width:height)
    readonly property int iconSize:Math.max(1,pageMetrics.cell)
    property int pageStart:0
    readonly property int lastPageStart:Math.max(0,count-pageMetrics.slots)
    readonly property bool hasOverflow:pageMetrics.overflow>0
    readonly property real viewportOffset:vertical?items.contentY:items.contentX
    readonly property rect overflowGeometry:Qt.rect(overflowControl.x,overflowControl.y,overflowControl.width,overflowControl.height)
    function positionPage(){
        pageStart=Math.max(0,Math.min(lastPageStart,pageStart))
        if(pageMetrics.slots>0&&count>0)items.positionViewAtIndex(pageStart,ListView.Beginning)
    }
    function page(direction){
        if(!hasOverflow||pageMetrics.slots<1)return
        const n=Math.max(1,pageMetrics.slots)
        pageStart=direction>0?(pageStart>=lastPageStart?0:Math.min(lastPageStart,pageStart+n)):(pageStart<=0?lastPageStart:Math.max(0,pageStart-n))
        closePreview();Qt.callLater(positionPage)
    }
    function ensureVisible(row){
        if(pageMetrics.slots<1||row<0||row>=count)return
        if(row<pageStart||row>=pageStart+pageMetrics.slots){pageStart=Math.max(0,Math.min(lastPageStart,row));Qt.callLater(positionPage)}
    }
    onPageMetricsChanged:Qt.callLater(positionPage)
    onCountChanged:Qt.callLater(positionPage)
    // Geometry-only inspection is also used by the synthetic UI regression tests.
    function taskGeometry(row){const t=items.itemAtIndex(row);return t?{x:t.x,y:t.y,w:t.width,h:t.height,art:t.artGeometry}:null}

    property bool vertical:false
    // Upstream defaults: middle-click opens a new instance. Wheel cycling
    // is an explicit dock capability; callers can disable it.
    property bool middleClickCloses: false
    property bool wheelCycles: true
    property bool wheelVolume: false
    property bool allowPinDrop: true
    signal launcherDropRequested(var urls)
    Loader{id:audioWheel;active:dock.wheelVolume;source:"TaskDockAudio.qml"}
    function tryLauncherDrop(event){
        if(!dock.allowPinDrop||!event.hasUrls)return false
        const urls=Array.from(event.urls).map(String)
        if(!Actions.launcherDrop(urls))return false
        launcherDropRequested(urls);event.accept(Qt.CopyAction);return true
    }
    function volumeStep(task,direction){
        if(!wheelVolume||!audioWheel.item||!task.isWindow&&!task.isGroup)return false
        const pids=[]
        if(task.isGroup){for(let i=0;i<Number(task.model.ChildCount);i++)pids.push(taskModel.data(modelIndex(task.row,i),Tasks.AbstractTasksModel.AppPid))}
        else pids.push(taskModel.data(modelIndex(task.row),Tasks.AbstractTasksModel.AppPid))
        const pid=Actions.uniquePid(pids)
        return pid>1&&audioWheel.item.adjust(pid,direction)
    }
    property bool mediaUnavailable: false
    property bool groupClickCycles: false
    property int wheelRow: -1
    property int wheelChild: -1
    property double wheelAt: 0
    readonly property int count: items.count
    readonly property bool previewContext:windowList.visible&&windowList.contextMode
    signal launchersUpdated(var urls)
    signal windowMoveRequested(string uuid,int pid,string output)
    signal revealAppRequested(string desktopId)
    readonly property var monitorNames: {
        const names=[]
        for (const screen of (Qt.application.screens || [])) {
            const n=String(screen.name || "")
            if (/^[A-Za-z0-9._-]{1,64}$/.test(n) && !names.includes(n)) names.push(n)
        }
        return names
    }
    function moveWindow(row,child,uuid,pid,output) {
        if (!Number.isInteger(row)||row<0||row>=count||!monitorNames.includes(output)||!windowList.visible||windowList.parentRow!==row||dock.dragChooser) return
        if(!interactiveWindowIndex(row,child,uuid,pid))return
        windowMoveRequested(uuid,pid,output)
        Qt.callLater(()=>dock.closePreview())
    }
    // Native Plasma TasksModel requestMove targets a precise QModelIndex (KDE's
    // own task-manager More > Move action). Do not emulate with input grabs.
    function interactiveWindowIndex(row,child,uuid,pid){
        if(!Number.isInteger(row)||row<0||row>=count||!Number.isInteger(pid)||pid<=0||
           typeof uuid!=="string"||!/^\{?[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\}?$/i.test(uuid)||
           uuid.startsWith("{")!==uuid.endsWith("}"))return null
        if(child!==undefined&&(!Number.isInteger(child)||child<0))return null
        const idx=modelIndex(row,child)
        if(!idx||taskModel.data(idx,Tasks.AbstractTasksModel.IsWindow)!==true||
           taskModel.data(idx,Tasks.AbstractTasksModel.IsMovable)!==true||
           taskModel.data(idx,Tasks.AbstractTasksModel.AppPid)!==pid)return null
        const ids=taskModel.data(idx,Tasks.AbstractTasksModel.WinIdList)
        return ids&&ids.length===1&&String(ids[0])===uuid?idx:null
    }
    function interactiveWindowMove(row,child,uuid,pid){
        if(typeof taskModel.requestMove!=="function"||!interactiveWindowIndex(row,child,uuid,pid))return false
        // Close our flyout before native KWin takes over the move interaction.
        // Recheck identity after closing, so no moved/removed row is reused.
        closePreview()
        const idx=interactiveWindowIndex(row,child,uuid,pid)
        if(!idx)return false
        taskModel.requestMove(idx)
        return true // native request submitted; KWin owns completion/Escape.
    }
    function monitorMenu(opened) {
        windowList.monitorMenuOpen=opened
        if(opened)hideTimer.stop()
        else hideTimer.restart()
    }

    implicitWidth: vertical?52:Math.max(1, count * (Metrics.preferredCell(height) + 1)-1)
    implicitHeight: vertical?Math.max(1,count*(Metrics.preferredCell(width)+1)-1):40

    // Explicit local Qt drag only; never execute desktop files or accept remote paths.
    function dropFiles(row, rawUrls) {
        if(row < 0 || row >= count || !Actions.ordinaryFileDrag(rawUrls)) return false
        const urls = Array.from(rawUrls)
        const idx=modelIndex(row)
        if(idx===null||idx===undefined)return false
        if(typeof taskModel.requestOpenUrls!=="function") return false
        if(!taskModel.data(idx,Tasks.AbstractTasksModel.IsWindow)&&!taskModel.data(idx,Tasks.AbstractTasksModel.IsLauncher)&&!taskModel.data(idx,Tasks.AbstractTasksModel.IsGroupParent))return false
        taskModel.requestOpenUrls(idx,urls)
        return true
    }
    // KDE's native drag raise waits 250 ms, opens a chooser for a group,
    // raises a single window directly. Snapshot exact identities, not titles.
    property var dragTarget:null
    property bool dragChooser:false
    function dragWindowKey(row,child){
        const idx=modelIndex(row,child)
        if(idx===null||idx===undefined||taskModel.data(idx,Tasks.AbstractTasksModel.IsWindow)!==true)return ""
        return Actions.windowKey(taskModel.data(idx,Tasks.AbstractTasksModel.WinIdList),taskModel.data(idx,Tasks.AbstractTasksModel.AppPid))
    }
    function captureDragTarget(row,child){
        if(!Number.isInteger(row)||row<0||row>=count||typeof taskModel.data!=="function")return null
        const base=modelIndex(row)
        const grouped=taskModel.data(base,Tasks.AbstractTasksModel.IsGroupParent)===true
        if(child!==undefined){
            if(!grouped||!Number.isInteger(child)||child<0||child>=Number(taskModel.data(base,Tasks.AbstractTasksModel.ChildCount)))return null
            const key=dragWindowKey(row,child)
            return key?{row:row,child:child,key:key,group:false}:null
        }
        if(grouped){
            const n=Number(taskModel.data(base,Tasks.AbstractTasksModel.ChildCount))
            if(!Number.isInteger(n)||n<1||n>128)return null
            const keys=[]
            for(let i=0;i<n;++i){const k=dragWindowKey(row,i);if(!k||keys.includes(k))return null;keys.push(k)}
            return {row:row,child:undefined,key:keys.join("|"),group:true}
        }
        const key=dragWindowKey(row,undefined)
        return key?{row:row,child:undefined,key:key,group:false}:null
    }
    function sameDragTarget(target){
        if(!target)return false
        const current=captureDragTarget(target.row,target.child)
        return current!==null&&current.key===target.key&&current.group===target.group
    }
    function beginFileHover(row,child,urls){
        if(!Actions.ordinaryFileDrag(urls))return false
        const target=captureDragTarget(row,child)
        if(!target)return false
        // Group child selection is only valid for our own currently open
        // drag chooser (ordinary tooltip previews never start a raise).
        if(child!==undefined&&(!dragChooser||!windowList.visible||windowList.parentRow!==row))return false
        dragTarget=target;hoverTimer.stop();hideTimer.stop();dragRaiseTimer.restart()
        return true
    }
    function endFileHover(row,child){
        if(dragTarget&&dragTarget.row===row&&dragTarget.child===child){dragRaiseTimer.stop();dragTarget=null}
        if(dragChooser)hideTimer.restart()
    }
    function cancelFileHover(){dragRaiseTimer.stop();dragTarget=null}
    function raiseFileTarget(){
        const target=dragTarget;dragTarget=null
        if(!sameDragTarget(target))return false
        if(target.group){
            const item=items.itemAtIndex(target.row)
            if(!item||!item.isGroup)return false
            dock.showPreview(item,false,true)
            return true
        }
        if(target.child!==undefined&&(!dragChooser||!windowList.visible||windowList.parentRow!==target.row))return false
        if(typeof taskModel.requestActivate!=="function")return false
        const idx=modelIndex(target.row,target.child)
        if(!sameDragTarget(target))return false
        // Do not toggle minimize or launch on hover; native requestActivate
        // is the same operation as KDE stock task manager while dragging.
        if(taskModel.data(idx,Tasks.AbstractTasksModel.IsActive)!==true)taskModel.requestActivate(idx)
        closePreview()
        return true
    }
    function dropExactChild(target,urls){
        if(!dragChooser||!windowList.visible||!target||target.child===undefined||
            !Actions.ordinaryFileDrag(urls)||!sameDragTarget(target)||
            typeof taskModel.requestOpenUrls!=="function")return false
        taskModel.requestOpenUrls(modelIndex(target.row,target.child),Array.from(urls))
        closePreview();return true
    }
    Timer{id:dragRaiseTimer;interval:250;repeat:false;onTriggered:dock.raiseFileTarget()}
    function modelIndex(row, child) {
        return child === undefined ? taskModel.makeModelIndex(row) : taskModel.makeModelIndex(row, child)
    }
    function syncPins() {
        taskModel.syncLaunchers()
        Qt.callLater(function() { dock.launchersUpdated(taskModel.launcherList) })
    }
    function moveTask(row, destination) {
        if (row >= 0 && destination >= 0 && destination < count && row !== destination) {
            if (taskModel.move(row, destination)) syncPins()
        }
    }
    function newInstance(row) {
        if (row >= 0 && row < count) {
            ensureVisible(row)
            items.itemAtIndex(row)?.startHop(true)
            taskModel.requestNewInstance(modelIndex(row))
        }
        closePreview()
    }
    function closeTask(row, child) {
        if (row >= 0 && row < count) taskModel.requestClose(modelIndex(row, child))
        closePreview()
    }
    function cycleTask(task, direction) {
        if (!task || !task.isGroup || !task.model.ChildCount) return
        const n = Number(task.model.ChildCount)
        let active = -1
        const now = Date.now()
        if (wheelRow === task.row && now - wheelAt < 600) active = wheelChild
        else {
            for (let i=0; i<n; ++i) {
                if (taskModel.data(modelIndex(task.row, i), Tasks.AbstractTasksModel.IsActive) === true) {
                    active = i; break
                }
            }
        }
        if (wheelRow === task.row && now - wheelAt < 120) return
        const next = active < 0 ? 0 : (active + direction + n) % n
        wheelRow = task.row; wheelChild = next; wheelAt = now
        activate(task.row, next)
    }
    function currentContextId(row){
        if(!Number.isInteger(row)||row<0||row>=count||typeof taskModel.data!=="function")return ""
        const idx=modelIndex(row)
        if(idx===null||idx===undefined)return ""
        if(![Tasks.AbstractTasksModel.IsWindow,Tasks.AbstractTasksModel.IsGroupParent,Tasks.AbstractTasksModel.IsLauncher].some(role=>taskModel.data(idx,role)===true))return ""
        return Jump.desktopId(taskModel.data(idx,Tasks.AbstractTasksModel.LauncherUrlWithoutIcon))
    }
    function contextAppCurrent(){
        return windowList.visible&&windowList.contextMode&&!dragChooser&&!!windowList.contextAppId&&
            currentContextId(windowList.parentRow)===windowList.contextAppId
    }
    function openContextActions(){
        if(!contextAppCurrent())return false
        windowList.actionPaneOpen=true;hideTimer.stop()
        return true
    }
    function closePreview() {
        cancelFileHover()
        hoverTimer.stop()
        hideTimer.stop()
        windowList.visible = false
        windowList.actionPaneOpen=false;windowList.contextAppId=""
        dragChooser=false
        windowList.monitorMenuOpen = false
        windowList.visualParent = null
        windowList.parentRow = -1
    }
    function showPreview(item, context, dragging) {
        if (!item || item.row < 0 || item.row >= count) return
        if (!context && !item.isWindow && !item.isGroup) return
        hideTimer.stop()
        dragChooser=dragging===true
        windowList.visualParent = item
        windowList.parentRow = item.row
        windowList.group = item.isGroup
        windowList.caption = item.title
        windowList.iconSource = item.iconSource
        windowList.minimized = item.minimized
        windowList.activeTask = item.selected
        windowList.windowIds = item.winIds
        windowList.launcher = item.launcherUrl
        windowList.unpinUrl = item.launcherUrlWithoutIcon
        windowList.hasLauncher = item.hasLauncher
        windowList.appPid = item.appPid || 0
        windowList.closeable = item.closeable === true
        windowList.moveable = item.moveable === true
        windowList.captureAllowed = item.captureAllowed !== false
        windowList.isWindow = item.isWindow
        windowList.contextMode = context
        windowList.actionPaneOpen=false
        windowList.contextAppId=context?currentContextId(item.row):""
        windowList.visible = true
    }
    function activate(row, child) {
        if (row < 0 || row >= count) return
        ensureVisible(row)
        const item=items.itemAtIndex(row)
        if(item)item.startHop(item.isLauncher&&!item.isWindow)
        taskModel.requestActivate(modelIndex(row, child))
        closePreview()
    }

    Timer {
        id: hoverTimer
        interval:Math.max(170,Math.round(250*dock.motionScale))
        property Item target
        onTriggered: if (!dock.dragChooser && !dock.dragTarget && target && target.hovered && !target.down) dock.showPreview(target, false)
    }
    Timer {
        id: hideTimer
        interval:Math.max(250,Math.round(330*dock.motionScale))
        onTriggered: {
            if(dock.dragChooser){if(!dock.dragTarget)dock.closePreview();return}
            if (windowList.visible && !windowList.monitorMenuOpen && !previewHover.hovered &&
                    !(windowList.visualParent?.hovered ?? false) && !dock.dragTarget) dock.closePreview()
        }
    }

    Connections {
        target: dock.taskModel
        ignoreUnknownSignals: true
        function onModelReset() { dock.closePreview();if(dock.titleUnreadBadges)dock.badgeRevision++ }
        function onDataChanged(){if(dock.titleUnreadBadges)dock.badgeRevision++}
        function onRowsInserted() { dock.closePreview() }
        function onRowsRemoved() { dock.closePreview() }
        function onRowsMoved() { dock.closePreview() }
        function onLayoutChanged() { dock.closePreview() }
    }

    DropArea {anchors.fill:parent;onDropped:function(event){dock.tryLauncherDrop(event)}}
    ListView {
        id: items
        x:dock.vertical?0:Math.max(0,(dock.width-(dock.pageMetrics.view+dock.pageMetrics.overflow+(dock.hasOverflow?1:0)))/2)
        y:dock.vertical?Math.max(0,(dock.height-(dock.pageMetrics.view+dock.pageMetrics.overflow+(dock.hasOverflow?1:0)))/2):0
        width:dock.vertical?dock.width:dock.pageMetrics.view
        height:dock.vertical?dock.pageMetrics.view:dock.height
        visible:dock.pageMetrics.slots>0
        orientation: dock.vertical?ListView.Vertical:ListView.Horizontal
        spacing: dock.pageMetrics.gap
        clip: true
        interactive:false
        keyNavigationEnabled:false
        model: dock.taskModel
        boundsBehavior: Flickable.StopAtBounds
        delegate: Item {
            id: task
            required property int index
            required property var model
            readonly property int row: index
            readonly property string title: model.display || model.AppName || qsTr("Приложение")
            readonly property var iconSource: model.decoration || "application-x-executable"
            readonly property bool selected: model.IsActive === true
            readonly property bool minimized: model.IsMinimized === true
            readonly property bool isWindow: model.IsWindow === true
            readonly property bool isGroup: model.IsGroupParent === true
            readonly property int appPid: model.AppPid || 0
            readonly property bool closeable: model.IsClosable === true
            readonly property bool moveable: model.IsMovable === true
            readonly property bool captureAllowed: model.IsExcludedFromCapture !== true
            readonly property bool isLauncher: model.IsLauncher === true
            readonly property bool hasLauncher: model.HasLauncher === true || isLauncher
            readonly property var winIds: model.WinIdList || []
            readonly property url launcherUrl: model.LauncherUrl || ""
            readonly property url launcherUrlWithoutIcon: model.LauncherUrlWithoutIcon || launcherUrl
            readonly property bool hovered: hit.containsMouse
            readonly property bool down: hit.pressed
            property var smartLauncher: null
            Component.onCompleted: {
                if (!launcherUrlWithoutIcon || String(launcherUrlWithoutIcon) === "") return
                const c = Qt.createComponent("org.kde.plasma.private.taskmanager", "SmartLauncherItem")
                if (c.status === Component.Ready) {
                    const obj = c.createObject(task)
                    if (obj) {
                        obj.launcherUrl = Qt.binding(() => task.launcherUrlWithoutIcon)
                        task.smartLauncher = obj
                    }
                }
                c.destroy()
            }
            readonly property bool urgent: model.IsDemandingAttention === true || (smartLauncher?.urgent ?? false)
            readonly property int nativeBadge: Unread.nativeCount(smartLauncher?.countVisible??false,smartLauncher?.count??0)
            readonly property int titleBadge: {
                if(!dock.titleUnreadBadges || (smartLauncher?.countVisible??false))return 0
                const app=Unread.kind(model.AppId,launcherUrlWithoutIcon)
                if(!app)return 0
                const revision=dock.badgeRevision
                if(!isGroup)return isWindow?Unread.unread(model.display,app):0
                let max=0
                for(let i=0;i<Math.min(Number(model.ChildCount)||0,200);++i){
                    const idx=dock.modelIndex(row,i)
                    const childApp=Unread.kind(dock.taskModel.data(idx,Tasks.AbstractTasksModel.AppId),dock.taskModel.data(idx,Tasks.AbstractTasksModel.LauncherUrl))
                    if(childApp && childApp!==app)continue
                    const count=Unread.unread(dock.taskModel.data(idx,Qt.DisplayRole),app)
                    max=Math.max(max,count)
                }
                return max // count is app-wide; never sum duplicate window totals
            }
            readonly property int unreadBadge: nativeBadge || titleBadge
            function startHop(launching){if(launching)motionArt.startLaunch();else motionArt.startActivate()}
            property bool didDrag: false
            property real pressX: 0
            property real wheelRemainder: 0
            property real volumeRemainder: 0
            property bool volumeRejected:false
            Timer{id:volumeNotice;interval:1400;onTriggered:task.volumeRejected=false}
            QQC2.ToolTip.visible:task.volumeRejected&&hit.containsMouse
            QQC2.ToolTip.text:qsTr("Громкость приложения недоступна")

            width: dock.vertical?items.width:dock.iconSize
            height: dock.vertical?dock.iconSize:items.height
            Accessible.role: Accessible.Button
            Accessible.name: title + (isGroup ? ", " + model.ChildCount + " окон" : "")
            activeFocusOnTab: true
            onActiveFocusChanged:if(activeFocus)dock.ensureVisible(row)

            function openTask() {
                if (isGroup && dock.groupClickCycles) dock.cycleTask(task,1)
                else if (isGroup) dock.showPreview(task, false)
                else if (selected && !isLauncher && isWindow)
                    dock.taskModel.requestToggleMinimized(dock.modelIndex(row))
                else dock.activate(row)
            }
            Keys.onReturnPressed: function(event) {
                if (event.modifiers & Qt.ShiftModifier) dock.newInstance(row)
                else openTask()
            }
            Keys.onSpacePressed: openTask()
            Keys.onMenuPressed: dock.showPreview(task, true)
            Keys.onPressed: function(event) {
                if ((event.modifiers & Qt.ControlModifier) && (event.modifiers & Qt.ShiftModifier)) {
                    if (event.key === (dock.vertical?Qt.Key_Up:Qt.Key_Left)) dock.moveTask(row, row - 1)
                    else if (event.key === (dock.vertical?Qt.Key_Down:Qt.Key_Right)) dock.moveTask(row, row + 1)
                    else return
                    event.accepted = true
                }
            }

            Rectangle {
                anchors.fill: parent
                anchors.margins: 2
                radius: 12
                color: task.urgent ? "#608b3f44" : hit.containsMouse || task.activeFocus ? "#38ffffff" : "#00ffffff"
                border.width: task.activeFocus ? 1 : 0
                border.color: dock.accent
            }
            readonly property var artGeometry:({size:motionArt.width,bodyW:artBody.width,bodyH:artBody.height,ink:motionArt.inkBounds,marginX:motionArt.marginX,marginY:motionArt.marginY})
            Item{
                id:artBody
                anchors.fill:parent
                anchors.leftMargin:Math.min(2,task.width/6);anchors.rightMargin:anchors.leftMargin
                anchors.topMargin:Math.min(2,task.height/6);anchors.bottomMargin:Math.min(6,task.height/5)
                TaskIconMotion {
                    id:motionArt
                    anchors.centerIn:parent
                    width:Metrics.artwork(parent.width,parent.height);height:width
                    safeAreaWidth:parent.width;safeAreaHeight:parent.height
                    iconSource:task.iconSource;pressed:hit.pressed;hovered:hit.containsMouse
                    animated:dock.animated;calmMotion:dock.calmMotion;motionScale:dock.motionScale;hopMs:dock.hopMs
                    vertical:dock.panelLocation===PlasmaCore.Types.LeftEdge||dock.panelLocation===PlasmaCore.Types.RightEdge
                    inward:dock.panelLocation===PlasmaCore.Types.LeftEdge||dock.panelLocation===PlasmaCore.Types.TopEdge?1:-1
                    windowCount:task.isGroup?Number(task.model.ChildCount)||0:task.isWindow?1:0
                }
            }
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 2
                width: Math.min(Math.max(0,task.width-4), task.selected ? 14 : task.isWindow || task.isGroup ? 5 : 0)
                height: 3
                radius: 1.5
                color: task.selected ? dock.accent : "#9bc5b4df"
            }
            Rectangle {
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.margins: 1
                width:Math.min(Math.max(0,task.width-2),Math.max(15,badgeText.implicitWidth+5))
                height:Math.min(Math.max(0,task.height-2),Math.max(15,badgeText.implicitHeight+2))
                radius:height/2
                visible:task.width>=16&&task.height>=16&&(task.unreadBadge>0||task.isGroup)
                color:task.unreadBadge>0?"#d94355":dock.accent
                Text {
                    id:badgeText
                    anchors.centerIn:parent
                    text:task.unreadBadge>0?Unread.label(task.unreadBadge):String(task.model.ChildCount||0)
                    font.family:dock.typeface
                    font.pixelSize:Math.min(dock.px(9),Math.max(8,Math.floor(task.height*.4)))
                    width:parent.width-2;horizontalAlignment:Text.AlignHCenter;fontSizeMode:Text.HorizontalFit;minimumPixelSize:7;elide:Text.ElideRight
                    font.bold:true
                    color:task.unreadBadge>0?"#ffffff":"#241833"
                }
            }

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: 3
                height: 3
                radius: 1.5
                color: "#40ffffff"
                visible: task.smartLauncher?.progressVisible ?? false
                Rectangle {
                    width: parent.width * Math.min(100, Math.max(0, task.smartLauncher?.progress ?? 0)) / 100
                    height: parent.height
                    radius: parent.radius
                    color: dock.accent
                }
            }

            DropArea {
                id: fileDrop; anchors.fill: parent
                onEntered:event=>{if(event.hasUrls)dock.beginFileHover(task.row,undefined,event.urls)}
                onExited:dock.endFileHover(task.row,undefined)
                onDropped: function(event) {
                    dock.endFileHover(task.row,undefined)
                    if(dock.tryLauncherDrop(event))return
                    if(event.hasUrls && dock.dropFiles(task.row,event.urls))event.accept(Qt.CopyAction)
                }
            }
            // Let touch tap/hold belong to a real touch handler; do not map a
            // swipe or synthesized pointer event to mouse reorder or middle-close.
            TapHandler {
                id:taskTouch
                acceptedDevices:PointerDevice.TouchScreen
                gesturePolicy:TapHandler.DragThreshold
                property bool held:false
                property string pressedToken:""
                function token(){return JSON.stringify([task.row,String(task.model.AppId??""),String(task.launcherUrl),Array.from(task.winIds).map(String),task.appPid])}
                onPressedChanged:if(pressed){held=false;pressedToken=token();hoverTimer.stop()}
                onLongPressed:if(pressedToken===token()){held=true;dock.showPreview(task,true)}
                onTapped:if(!held&&pressedToken===token())task.openTask()
            }
            MouseArea {
                id: hit
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                hoverEnabled: true
                cursorShape: pressed && task.didDrag ? Qt.ClosedHandCursor : Qt.ArrowCursor
                preventStealing: pressed
                onEntered: {
                    hideTimer.stop()
                    hoverTimer.target = task
                    hoverTimer.restart()
                }
                onExited: {
                    hoverTimer.stop()
                    hideTimer.restart()
                }
                onPressed: function(e) {
                    if(e.source!==Qt.MouseEventNotSynthesized){e.accepted=false;return}
                    task.didDrag = false
                    const pt=mapToItem(items.contentItem,e.x,e.y);task.pressX=dock.vertical?pt.y:pt.x
                    hoverTimer.stop()
                }
                onPositionChanged: function(e) {
                    if (pressed && pressedButtons & Qt.LeftButton &&
                            Math.abs((dock.vertical?mapToItem(items.contentItem,e.x,e.y).y:mapToItem(items.contentItem,e.x,e.y).x) - task.pressX) > 14) {
                        task.didDrag = true
                        dock.closePreview()
                    }
                }
                onReleased: function(e) {
                    if (task.didDrag) {
                        const pos = mapToItem(items.contentItem, e.x, e.y)
                        const target=dock.vertical?items.indexAt(Math.max(0,Math.min(items.width-1,pos.x)),pos.y):items.indexAt(pos.x,Math.max(0,Math.min(items.height-1,pos.y)))
                        dock.moveTask(task.row, target)
                    }
                }
                onWheel: function(e) {
                    if (dock.wheelVolume) {
                        task.volumeRemainder+=e.angleDelta.y || e.angleDelta.x
                        if(Math.abs(task.volumeRemainder)>=120){
                            const dir=task.volumeRemainder>0?1:-1
                            task.volumeRemainder%=120
                            task.volumeRejected=!dock.volumeStep(task,dir)
                            if(task.volumeRejected)volumeNotice.restart()
                        }
                        e.accepted=true // explicit volume mode overrides cycling; no global fallback
                        return
                    }
                    if (!dock.wheelCycles || !task.isGroup) { e.accepted = false; return }
                    task.wheelRemainder += e.angleDelta.y || e.angleDelta.x
                    if (Math.abs(task.wheelRemainder) >= 120) {
                        const dir = task.wheelRemainder > 0 ? 1 : -1
                        task.wheelRemainder %= 120
                        dock.cycleTask(task, dir)
                    }
                    e.accepted = true
                }
                onClicked: function(e) {
                    if (task.didDrag) return
                    if (e.button === Qt.RightButton) dock.showPreview(task, true)
                    else if (e.button === Qt.MiddleButton) {
                        if (dock.middleClickCloses && task.closeable && !task.isLauncher) dock.closeTask(task.row)
                        else dock.newInstance(task.row)
                    } else if (e.modifiers & Qt.ShiftModifier) dock.newInstance(task.row)
                    else task.openTask()
                }
            }
        }
    }
    Item{
        id:overflowControl
        visible:dock.hasOverflow
        width:dock.vertical?dock.width:dock.pageMetrics.overflow
        height:dock.vertical?dock.pageMetrics.overflow:dock.height
        x:dock.vertical?0:Math.min(dock.width-width,items.x+items.width+1)
        y:dock.vertical?Math.min(dock.height-height,items.y+items.height+1):0
        Accessible.role:Accessible.Button
        Accessible.name:qsTr("Следующие приложения")
        activeFocusOnTab:visible
        Keys.onReturnPressed:dock.page(1)
        Keys.onSpacePressed:dock.page(1)
        Keys.onLeftPressed:dock.page(-1)
        Keys.onUpPressed:dock.page(-1)
        Rectangle{anchors.fill:parent;anchors.margins:Math.min(2,Math.min(parent.width,parent.height)/5);radius:Math.min(10,width/2,height/2);color:pageHit.containsMouse?"#35ffffff":"#18ffffff";border.width:overflowControl.activeFocus?1:0;border.color:dock.accent}
        Text{anchors.centerIn:parent;visible:parent.width>=8&&parent.height>=8;text:dock.pageStart>=dock.lastPageStart?"↺":dock.vertical?"⌄":"›";color:dock.accent;font.pixelSize:Math.max(7,Math.min(21,Math.floor(Math.min(parent.width,parent.height)*.68)));font.bold:true}
        MouseArea{id:pageHit;anchors.fill:parent;acceptedButtons:Qt.LeftButton|Qt.RightButton;hoverEnabled:true;cursorShape:Qt.ArrowCursor;onClicked:e=>dock.page(e.button===Qt.RightButton?-1:1);onWheel:e=>{dock.page((e.angleDelta.y||e.angleDelta.x)>0?-1:1);e.accepted=true}}
        QQC2.ToolTip.visible:pageHit.containsMouse
        QQC2.ToolTip.text:i18n("Приложения %1–%2 из %3 · ЛКМ вперёд, ПКМ назад",dock.pageStart+1,Math.min(dock.count,dock.pageStart+dock.pageMetrics.slots),dock.count)
    }


    PlasmaCore.Dialog {
        id: windowList
        visible: false
        type: PlasmaCore.Dialog.PopupMenu
        backgroundHints: PlasmaCore.Dialog.NoBackground
        flags: Qt.WindowStaysOnTopHint
        location: dock.panelLocation
        hideOnWindowDeactivate: false
        property int parentRow: -1
        property bool group: false
        property bool contextMode: false
        property string contextAppId:""
        property bool actionPaneOpen:false
        onVisibleChanged:if(!visible){actionPaneOpen=false;contextAppId="";if(dock.dragChooser){dock.dragChooser=false;dock.cancelFileHover()}}
        property string caption: ""
        property var iconSource
        property bool minimized: false
        property bool activeTask: false
        property bool hasLauncher: false
        property int appPid: 0
        property bool closeable: false
        property bool moveable: false
        property bool captureAllowed: true
        property bool monitorMenuOpen: false
        readonly property bool mediaAvailable: mediaLoader.item?.available ?? false
        property bool isWindow: false
        property var windowIds: []
        property url launcher: ""
        property url unpinUrl: ""
        readonly property int windowCount: group ? Math.max(1, childModel.count) : 1
        function normalizedCaption(value){return String(value||"").replace(/\s+/g," ").trim()}
        readonly property bool duplicateSingleTitle: isWindow&&!group&&normalizedCaption(caption)===normalizedCaption(singlePreview.caption)
        readonly property bool reserveHeader: !duplicateSingleTitle||contextMode&&!!contextAppId

        mainItem: FocusScope {
            id: flyout
            width: windowList.actionPaneOpen?Math.min(dock.maxPopupWidth,dock.u(340)):Math.min(dock.maxPopupWidth,dock.u(770),Math.max(dock.u(212),windowList.windowCount*dock.u(190)+dock.u(20)))
            height: windowList.actionPaneOpen?dock.u(360):dock.u(windowList.isWindow || windowList.group ? (windowList.reserveHeader?196:162) : 55) + (windowList.contextMode ? dock.u(42) : 0) + (windowList.mediaAvailable ? dock.u(48) : 0)
            focus: true
            Keys.onEscapePressed: dock.closePreview()

            Rectangle {
                anchors.fill: parent
                radius: 15
                color: "#e51c162c"
                border.color: "#8da88bff"
            }

            HoverHandler {
                id: previewHover
                onHoveredChanged: {
                    if (hovered) hideTimer.stop()
                    else hideTimer.restart()
                }
            }

            AdaptiveText {
                id: title
                visible:!windowList.actionPaneOpen&&!windowList.duplicateSingleTitle
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.margins: 12
                anchors.rightMargin:windowList.contextAppId?dock.u(42):12
                text: windowList.caption
                textFormat: Text.PlainText
                elide: Text.ElideRight
                font.family:dock.typeface
                font.pixelSize:dock.px(14)
                font.weight: Font.DemiBold
                color: "#f3eaff"
            }

            GlassButton{
                anchors.right:parent.right;anchors.rightMargin:5;anchors.top:parent.top;anchors.topMargin:3
                width:dock.u(34);height:dock.u(32);text:"⋯"
                visible:windowList.contextMode&&!!windowList.contextAppId&&!windowList.actionPaneOpen
                Accessible.name:i18n("Действия приложения")
                QQC2.ToolTip.visible:hovered;QQC2.ToolTip.text:i18n("Действия приложения")
                onClicked:dock.openContextActions()
            }
            Loader{
                id:jumpPane;anchors.fill:parent
                active:windowList.visible&&windowList.actionPaneOpen
                sourceComponent:DockJumpPane{
                    desktopId:windowList.contextAppId;caption:windowList.caption
                    isCurrent:()=>dock.contextAppCurrent()
                    onBack:{windowList.actionPaneOpen=false;hideTimer.stop()}
                    onInvoked:dock.closePreview()
                    onNewWindow:if(dock.contextAppCurrent())dock.newInstance(windowList.parentRow)
                    onReveal:if(dock.contextAppCurrent()){dock.revealAppRequested(windowList.contextAppId);dock.closePreview()}
                }
            }

            DelegateModel {
                id: childModel
                model: dock.taskModel
                rootIndex: windowList.group && windowList.parentRow >= 0 ? dock.modelIndex(windowList.parentRow) : undefined
                delegate: TaskPreviewCard {
                    id: childCard
                    required property var model
                    required property int index
                    width:dock.u(188)
                    height:dock.u(141)
                    fontScale:dock.fontScale;typeface:dock.typeface
                    caption: model.display
                    iconSource: model.decoration || windowList.iconSource
                    windowId: model.WinIdList?.[0]
                    minimized: model.IsMinimized === true
                    selected: model.IsActive === true
                    closeable: model.IsClosable === true
                    onCloseRequested: dock.closeTask(windowList.parentRow, index)
                    windowPid: model.AppPid || 0
                    monitorNames: dock.monitorNames
                    allowMonitorMove: windowList.visible&&windowList.contextMode&&model.IsMovable===true
                    allowMonitorDrag:windowList.visible&&!windowList.actionPaneOpen&&!dock.dragChooser&&model.IsMovable===true
                    allowInteractiveMove:windowList.contextMode&&model.IsMovable===true
                    onInteractiveMoveRequested:(uuid,pid)=>dock.interactiveWindowMove(windowList.parentRow,index,uuid,pid)
                    onMoveRequested:(uuid,pid,output)=>dock.moveWindow(windowList.parentRow,index,uuid,pid,output)
                    onMonitorMenuChanged:opened=>dock.monitorMenu(opened)
                    captureEnabled: !windowList.actionPaneOpen && !dock.dragChooser && windowList.visible && windowList.group && model.IsExcludedFromCapture!==true
                        && childCard.x+childCard.width>previewChildren.contentX && childCard.x<previewChildren.contentX+previewChildren.width
                    accent: dock.accent
                    onActivated: dock.activate(windowList.parentRow, index)
                    DropArea{
                        anchors.fill:parent;enabled:dock.dragChooser
                        property var exactTarget:null
                        onEntered:event=>{
                            exactTarget=event.hasUrls&&dock.beginFileHover(windowList.parentRow,childCard.index,event.urls)?dock.dragTarget:null
                        }
                        onExited:{dock.endFileHover(windowList.parentRow,childCard.index);exactTarget=null}
                        onDropped:event=>{
                            const saved=exactTarget;exactTarget=null
                            dock.endFileHover(windowList.parentRow,childCard.index)
                            if(event.hasUrls&&dock.dropExactChild(saved,event.urls))event.accept(Qt.CopyAction)
                            else event.accepted=false
                        }
                    }
                }
            }

            ListView {
                id: previewChildren
                visible: windowList.group&&!windowList.actionPaneOpen
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: title.bottom
                anchors.margins: 8
                height:dock.u(141)
                clip: true
                orientation: ListView.Horizontal
                model: windowList.visible && windowList.group && !windowList.actionPaneOpen ? childModel : null
                boundsBehavior: Flickable.StopAtBounds
                keyNavigationWraps: true
                Keys.onLeftPressed: decrementCurrentIndex()
                Keys.onRightPressed: incrementCurrentIndex()
                Keys.onReturnPressed: if (currentIndex >= 0) dock.activate(windowList.parentRow, currentIndex)
            }

            TaskPreviewCard {
                id:singlePreview
                anchors.top: title.visible?title.bottom:parent.top
                anchors.topMargin: windowList.reserveHeader&&!title.visible?dock.u(42):8
                anchors.horizontalCenter: parent.horizontalCenter
                width:Math.min(dock.u(188),flyout.width-16)
                height:dock.u(141)
                fontScale:dock.fontScale;typeface:dock.typeface
                visible: !windowList.actionPaneOpen && !windowList.group && windowList.isWindow
                caption: windowList.caption
                iconSource: windowList.iconSource
                windowId: windowList.windowIds[0]
                minimized: windowList.minimized
                selected: windowList.activeTask
                closeable: windowList.closeable
                onCloseRequested: dock.closeTask(windowList.parentRow)
                windowPid: windowList.appPid
                monitorNames: dock.monitorNames
                allowMonitorMove: windowList.visible&&windowList.contextMode&&windowList.moveable
                allowMonitorDrag:windowList.visible&&!windowList.actionPaneOpen&&!dock.dragChooser&&windowList.moveable
                allowInteractiveMove:windowList.contextMode&&windowList.moveable
                onInteractiveMoveRequested:(uuid,pid)=>dock.interactiveWindowMove(windowList.parentRow,undefined,uuid,pid)
                onMoveRequested:(uuid,pid,output)=>dock.moveWindow(windowList.parentRow,undefined,uuid,pid,output)
                onMonitorMenuChanged:opened=>dock.monitorMenu(opened)
                captureEnabled: !dock.dragChooser && windowList.visible && visible && windowList.captureAllowed
                accent: dock.accent
                onActivated: dock.activate(windowList.parentRow)
            }

            Loader {
                id: mediaLoader
                active: windowList.visible && !windowList.actionPaneOpen && !dock.dragChooser && !dock.mediaUnavailable
                asynchronous: true
                source: "TaskPreviewMedia.qml"
                onStatusChanged: if (status === Loader.Error) dock.mediaUnavailable = true
                visible: windowList.mediaAvailable
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.bottomMargin:windowList.contextMode?dock.u(52):8
                anchors.leftMargin: 8
                anchors.rightMargin: 8
                height:dock.u(40)
                onLoaded: {
                    item.launcher = Qt.binding(() => windowList.launcher)
                    item.appPid = Qt.binding(() => windowList.appPid)
                    item.typeface=Qt.binding(()=>dock.typeface)
                    item.fontScale=Qt.binding(()=>dock.fontScale)
                }
            }

            RowLayout {
                visible: windowList.contextMode&&!windowList.actionPaneOpen
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.margins: 8
                spacing: 7

                QQC2.Button {
                    Layout.fillWidth:true;Layout.preferredHeight:dock.u(32);font.family:dock.typeface;font.pixelSize:dock.px(12)
                    text: windowList.hasLauncher ? qsTr("Открепить") : qsTr("Закрепить")
                    enabled: String(windowList.launcher).length > 0
                    onClicked: {
                        if (windowList.hasLauncher) dock.taskModel.requestRemoveLauncher(windowList.unpinUrl)
                        else dock.taskModel.requestAddLauncher(windowList.launcher)
                        dock.syncPins()
                        dock.closePreview()
                    }
                }
                QQC2.Button {
                    Layout.fillWidth:true;Layout.preferredHeight:dock.u(32);font.family:dock.typeface;font.pixelSize:dock.px(12)
                    text: qsTr("Открыть")
                    onClicked: dock.activate(windowList.parentRow)
                }
            }
        }
    }
}
