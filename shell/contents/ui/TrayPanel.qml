// SPDX-License-Identifier: GPL-3.0-only
// Existing StatusNotifierWatcher client. No watcher registration, no application
// activation or menu events except after an explicit button/keyboard action.
import QtQuick
import QtQuick.Window
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as Plasma5Support
import org.kde.plasma.plasmoid

Item {
    id: tray
    property color accent: "#a88bff"
    property string preferences: "{}"
    property int maxIcons: 5
    property bool compact: true
    property bool pollingEnabled:true
    signal preferencesEdited(string value)
    property bool available: false
    property bool partial: false
    property var entries: []
    property var inflight: ({})
    property string resultMessage: ""
    property bool managing: false
    property bool menuMode: false
    property var activeItem: null
    property var menuItems: []
    property var menuParents: [0]
    property var clickPos: Qt.point(0,0)
    property int menuGeneration: 0

    ThemePalette { id: colors }
    readonly property string binary: {
      const path=decodeURIComponent(Qt.resolvedUrl("../bin/smooth-kde-core").toString().replace(/^file:\/\//,""))
      return "'"+path.replace(/'/g,"'\\''")+"'"
    }
    readonly property var prefs: clean(preferences)
    readonly property var ordered: orderEntries(entries,prefs)
    readonly property var eligible:ordered.filter(e=>!prefs.hidden.includes(e.key)&&(prefs.pinned.includes(e.key)||e.status!=="passive")).slice(0,Math.max(1,Math.min(10,maxIcons)))
    readonly property int preferredArrow:Math.max(24,Math.min(30,Math.round(height*.52)))
    readonly property int preferredIconCell:Math.max(26,Math.min(34,Math.round(height*.65)))
    readonly property int arrowWidth:Math.max(0,Math.min(Math.floor(width),preferredArrow))
    readonly property int compactGap:2
    readonly property int visibleSlots:compact?Math.max(0,Math.floor((Math.floor(width)-arrowWidth)/(preferredIconCell+compactGap))):eligible.length
    readonly property var shown:eligible.slice(0,visibleSlots)
    readonly property int minimumCompactWidth:preferredArrow
    readonly property var compactGeometry:({w:width,h:height,arrowX:arrow.x,arrowW:arrow.width,shown:shown.length,cell:preferredIconCell,gap:compactGap})
    implicitWidth: compact ? preferredArrow+eligible.length*(preferredIconCell+compactGap) : 320
    implicitHeight: compact ? 38 : 280

    function plainHint(s) { return String(s).replace(/[<>&]/g,c=>({"<":"＜",">":"＞","&":"＆"})[c]).slice(0,150) }
    function keys(v) {
        if(!Array.isArray(v))return []
        let a=[]
        for(const k of v)if(typeof k==="string"&&/^[a-f0-9-]{2,2000}$/.test(k)&&!a.includes(k)&&a.length<128)a.push(k)
        return a
    }
    function clean(s) {
        let v
        try {v=JSON.parse(String(s))} catch(e){v={}}
        if(!v||typeof v!=="object")v={}
        const pinned=keys(v.pinned),hidden=keys(v.hidden).filter(k=>!pinned.includes(k))
        return {order:keys(v.order),pinned:pinned,hidden:hidden}
    }
    function orderEntries(source,p) {
        const index=k=>{const i=p.order.indexOf(k);return i<0?999:i}
        return source.slice().sort((a,b)=>{
            const pin=Number(p.pinned.includes(b.key))-Number(p.pinned.includes(a.key))
            return pin||index(a.key)-index(b.key)
        })
    }
    function save(v) {preferencesEdited(JSON.stringify(clean(JSON.stringify(v))))}
    function changePin(k) {
        const p=clean(preferences)
        if(p.pinned.includes(k))p.pinned=p.pinned.filter(x=>x!==k)
        else {p.pinned.push(k);p.hidden=p.hidden.filter(x=>x!==k)}
        save(p)
    }
    function changeHidden(k) {
        const p=clean(preferences)
        if(p.hidden.includes(k))p.hidden=p.hidden.filter(x=>x!==k)
        else {p.hidden.push(k);p.pinned=p.pinned.filter(x=>x!==k)}
        save(p)
    }
    function moveKey(k,delta) {
        const current=ordered.map(x=>x.key), i=current.indexOf(k), j=i+delta
        if(i<0||j<0||j>=current.length)return
        // Disconnected applications retain their saved preference; pin groups
        // remain independently ordered rather than forcing status changes.
        const p=clean(preferences)
        if(p.pinned.includes(k)!==p.pinned.includes(current[j]))return
        const t=current[j];current[j]=current[i];current[i]=t
        p.order=current.concat(p.order.filter(x=>!current.includes(x)))
        save(p)
    }
    function goodToken(t){return typeof t==="string"&&/^[0-9a-f]{2,1600}$/.test(t)&&t.length%2===0}
    function dispatch(args,kind,gen) {
        const cmd=binary+" "+args
        if(inflight[cmd]!==undefined)return
        let n=Object.assign({},inflight);n[cmd]={kind:kind,generation:gen};inflight=n
        io.connectSource(cmd)
    }
    function refresh(){dispatch("--tray","list",0)}
    function onResult(cmd,data) {
        const req=inflight[cmd]
        if(!req)return
        let n=Object.assign({},inflight);delete n[cmd];inflight=n
        io.disconnectSource(cmd)
        let v
        try {v=JSON.parse(String(data.stdout||""))} catch(e){v=null}
        if(req.kind==="list"){
            available=!!v?.available;partial=!!v?.partial
            entries=available&&Array.isArray(v.items)?v.items.filter(e=>e&&goodToken(e.token)&&/^[a-f0-9-]{2,2000}$/.test(String(e.key))).slice(0,32):[]
            if(activeItem&&!entries.some(e=>e.token===activeItem.token)&&menuMode){
                menuMode=false;activeItem=null;menuItems=[];menuGeneration++
            }
        } else if(req.kind==="menu"&&req.generation===menuGeneration&&menuMode&&activeItem) {
            if(v?.available) {menuItems=Array.isArray(v.items)?v.items:[];resultMessage=menuItems.length?"":qsTr("Меню пусто")}
            else if(menuParents.length===1) {
                // App supplies its own menu (e.g. legacy SNI). Native context
                // call occurs only as a direct consequence of this click.
                const t=activeItem.token,x=Math.round(clickPos.x),y=Math.round(clickPos.y)
                closePanel()
                dispatch("--tray-action "+t+" context "+x+" "+y,"action",0)
            } else {resultMessage=qsTr("Подменю недоступно");menuItems=[]}
        } else if(req.kind==="action") {
            resultMessage=v?.ok?"":qsTr("Действие недоступно")
            refresh()
        }
    }
    Plasma5Support.DataSource {
        id: io
        engine: "executable"
        connectedSources: []
        onNewData: (source,data)=>tray.onResult(source,data)
    }
    Timer { interval:6000;repeat:true;running:tray.visible&&tray.pollingEnabled;triggeredOnStart:true;onTriggered:tray.refresh() }
    function closePanel(){
        menuGeneration++;menuMode=false;managing=false;activeItem=null;menuItems=[];resultMessage=""
        if(compact)pop.visible=false
    }
    function openPanel(){
        menuGeneration++;menuMode=false;managing=false;activeItem=null;menuItems=[];resultMessage=""
        if(compact)pop.visible=true
        refresh()
    }
    function togglePanel(){
        if(compact&&pop.visible)closePanel();else openPanel()
    }
    function wheelEntry(entry,event){
        if(!entry||!goodToken(entry.token))return
        const send=(n,axis)=>{n=Math.max(-1200,Math.min(1200,Math.round(n)));if(n)dispatch("--tray-action "+entry.token+" scroll "+n+" "+axis,"action",0)}
        send(event.angleDelta.y,"vertical");send(event.angleDelta.x,"horizontal")
    }
    function clickEntry(entry,button,position){
        if(!entry||!goodToken(entry.token))return
        const x=Math.max(-100000,Math.min(100000,Math.round(position.x)))
        const y=Math.max(-100000,Math.min(100000,Math.round(position.y)))
        if(button===Qt.RightButton||(button===Qt.LeftButton&&entry.is_menu)){
            menuGeneration++;activeItem=entry;clickPos=Qt.point(x,y);menuMode=true;managing=false;menuParents=[0];menuItems=[];resultMessage=qsTr("Загрузка…")
            if(compact)pop.visible=true
            dispatch("--tray-menu "+entry.token+" 0","menu",menuGeneration)
        }else if(button===Qt.LeftButton||button===Qt.MiddleButton){
            const method=button===Qt.MiddleButton?"secondary":"activate"
            closePanel();dispatch("--tray-action "+entry.token+" "+method+" "+x+" "+y,"action",0)
        }
    }
    function submenu(entry){
        if(!activeItem||!entry.enabled||!entry.submenu||!Number.isInteger(entry.id)||entry.id<1)return
        menuGeneration++;menuParents=menuParents.concat([entry.id]);menuItems=[];resultMessage=qsTr("Загрузка…")
        dispatch("--tray-menu "+activeItem.token+" "+entry.id,"menu",menuGeneration)
    }
    function menuBack(){
        if(!menuMode||!activeItem)return
        if(menuParents.length<=1){openPanel();return}
        menuGeneration++;menuParents=menuParents.slice(0,-1);menuItems=[];resultMessage=qsTr("Загрузка…")
        dispatch("--tray-menu "+activeItem.token+" "+menuParents[menuParents.length-1],"menu",menuGeneration)
    }
    function choose(entry){
        if(!activeItem||!entry.enabled||entry.separator||!Number.isInteger(entry.id)||entry.id<1)return
        if(entry.submenu){submenu(entry);return}
        const t=activeItem.token,id=entry.id
        closePanel();dispatch("--tray-event "+t+" "+id,"action",0)
    }
    // Only named symbolic/status icons receive the Smooth theme foreground.
    // Unknown app icons, colored brand icons, and supplied pixmaps stay intact.
    function statusGlyph(name) {
        if(typeof name!=="string")return false
        if(/-symbolic(?:-rtl)?$/.test(name))return true
        return /^(?:audio-(?:volume|input-microphone)-(?:high|medium|low|muted|off|overamplified)|network-(?:wireless|wired|mobile|vpn|bluetooth)(?:-(?:connected|disconnected|activated|inactive|acquiring|disabled|hardware-disabled|encrypted|hotspot|no-route|offline|available|signal-(?:excellent|good|ok|weak|none)|[0-9]{1,3}))?|nm-signal-(?:00|25|50|75|100)(?:-secure)?|bluetooth-(?:active|disabled|connected|disconnected))$/.test(name)
    }
    component TrayGlyph: Item {
        required property var entry
        SystemGlyph {
            anchors.centerIn:parent;width:Math.max(0,Math.min(26,Math.floor(Math.min(parent.width,parent.height)*.68)));height:width
            source:entry.icon||"application-x-executable";useVector:tray.statusGlyph(String(entry.icon||""));fallbackMask:useVector;ink:colors.fg;visible:!(entry.pixmap||"").startsWith("data:image/png;base64,")
        }
        Image {
            anchors.centerIn:parent;width:Math.max(0,Math.min(26,Math.floor(Math.min(parent.width,parent.height)*.68)));height:width
            source:(entry.pixmap||"").startsWith("data:image/png;base64,")?entry.pixmap:""
            visible:status===Image.Ready;fillMode:Image.PreserveAspectFit;asynchronous:true
        }
        Rectangle {visible:entry.status==="attention";width:6;height:6;radius:3;color:"#ffab54";anchors.right:parent.right;anchors.top:parent.top;anchors.margins:2}
    }
    component TrayIcon: Item {
        required property var entry
        implicitWidth:28;implicitHeight:30
        Accessible.role:Accessible.Button;Accessible.name:entry.title
        activeFocusOnTab:true
        Rectangle {anchors.fill:parent;radius:8;color:hit.containsMouse?"#20808080":"transparent"}
        TrayGlyph { anchors.fill:parent;entry:parent.entry }
        MouseArea {
            id:hit;anchors.fill:parent;hoverEnabled:true;acceptedButtons:Qt.LeftButton|Qt.RightButton|Qt.MiddleButton
            cursorShape:Qt.PointingHandCursor
            onClicked:(event)=>tray.clickEntry(parent.entry,event.button,parent.mapToGlobal(event.x,event.y))
            onWheel:(event)=>tray.wheelEntry(parent.entry,event)
        }
        Keys.onReturnPressed:tray.clickEntry(entry,Qt.LeftButton,mapToGlobal(width/2,height/2))
        Keys.onSpacePressed:tray.clickEntry(entry,Qt.LeftButton,mapToGlobal(width/2,height/2))
        Keys.onMenuPressed:tray.clickEntry(entry,Qt.RightButton,mapToGlobal(width/2,height/2))
        QQC2.ToolTip.visible:hit.containsMouse;QQC2.ToolTip.delay:550;QQC2.ToolTip.text:tray.plainHint(entry.title)
    }
    // Explicit non-overlapping geometry. Reserve the disclosure arrow before
    // counting visible icons; excess remains available in the existing popup.
    Item{
        anchors.fill:parent;visible:tray.compact;clip:true
        Repeater{
            model:tray.shown
            TrayIcon{required property var modelData;required property int index;entry:modelData
                x:index*(tray.preferredIconCell+tray.compactGap);y:0;width:tray.preferredIconCell;height:tray.height}
        }
        Item{
            id:arrow
            x:Math.max(0,Math.floor(tray.width)-width)
            y:0;width:tray.arrowWidth;height:tray.height
            Accessible.role:Accessible.Button
            Accessible.name:i18n("Системный трей: %1 значков",tray.ordered.length)
            activeFocusOnTab:true
            Keys.onReturnPressed:tray.togglePanel()
            Keys.onSpacePressed:tray.togglePanel()
            Rectangle{anchors.fill:parent;anchors.margins:Math.min(2,Math.min(parent.width,parent.height)/5);radius:Math.min(10,width/2,height/2);color:arrowHit.containsMouse?colors.hover:colors.tile;border.width:arrow.activeFocus?1:0;border.color:tray.accent}
            Canvas {
                id:disclosure;objectName:"trayDisclosureGlyph"
                anchors.centerIn:parent
                width:Math.max(0,Math.min(colors.unit(14),arrow.width-6,arrow.height-8))
                height:Math.max(0,Math.min(colors.unit(10),arrow.height-8))
                visible:width>=6&&height>=5;antialiasing:true
                property color stroke:colors.fg
                property bool open:pop.visible
                onStrokeChanged:requestPaint()
                onOpenChanged:requestPaint()
                onWidthChanged:requestPaint()
                onHeightChanged:requestPaint()
                onPaint:{
                    const c=getContext("2d");c.reset();c.strokeStyle=stroke
                    c.lineWidth=Math.max(1.6,Math.min(2.2,height*.21));c.lineCap="round";c.lineJoin="round"
                    const inset=c.lineWidth/2+0.5
                    c.beginPath();c.moveTo(inset,open?inset:height-inset)
                    c.lineTo(width/2,open?height-inset:inset)
                    c.lineTo(width-inset,open?inset:height-inset);c.stroke()
                }
            }
            MouseArea{id:arrowHit;anchors.fill:parent;hoverEnabled:true;cursorShape:Qt.PointingHandCursor;onClicked:tray.togglePanel()}
            QQC2.ToolTip.visible:arrowHit.containsMouse;QQC2.ToolTip.delay:550;QQC2.ToolTip.text:tray.available?qsTr("Системный трей"):qsTr("Трей KDE недоступен")
        }
    }
    // A native Plasma dialog, not the widget's global popup, so the existing tray
    // remains intact. Full mode renders the same content inline.
    PlasmaCore.Dialog {
        id:pop
        visible:false;visualParent:tray;location:Plasmoid.location
        type:PlasmaCore.Dialog.AppletPopup;backgroundHints:PlasmaCore.Dialog.NoBackground
        hideOnWindowDeactivate:true
        onVisibleChanged:if(!visible){tray.menuMode=false;tray.menuGeneration++;tray.managing=false;tray.activeItem=null;tray.menuItems=[]}
        mainItem:Item {
            width:Math.min(330,Math.max(1,Screen.width>16?Screen.width-16:330));height:Math.min(400,Screen.height>16?Screen.height-16:400,Math.max(150,115+(tray.menuMode?tray.menuItems.length:tray.ordered.length)*43))
            Loader{anchors.fill:parent;active:tray.compact;sourceComponent:panelContent}
        }
    }
    Loader {anchors.fill:parent;active:!tray.compact;sourceComponent:panelContent}
    Component {
        id:panelContent
        Rectangle {
            radius:20;color:colors.surface;border.width:1;border.color:colors.light?"#50ffffff":"#405d759b"
            ColumnLayout {
                anchors.fill:parent;anchors.margins:14;spacing:6
                ColumnLayout {
                    id:trayHeader
                    Layout.minimumWidth:0;Layout.fillWidth:true;spacing:4
                    readonly property bool stackTitle:!tray.menuMode&&width<headerMetrics.advanceWidth+configureButton.implicitWidth+(closeButton.visible?closeButton.implicitWidth+4:0)+10
                    TextMetrics{id:headerMetrics;font:trayTitle.font;text:trayTitle.text}
                    RowLayout {
                        Layout.minimumWidth:0;Layout.fillWidth:true;spacing:4
                        GlassButton {visible:tray.menuMode;text:"‹";onClicked:tray.menuBack();accent:tray.accent;compactLabel:true}
                        AdaptiveText {
                            id:trayTitle;objectName:"trayHeaderTitle";Layout.minimumWidth:0;font.family:colors.fontFamily
                            Layout.fillWidth:true;wrapMode:Text.WordWrap;elide:tray.menuMode?Text.ElideRight:Text.ElideNone;textFormat:Text.PlainText
                            maximumLineCount:tray.menuMode?2:4;font.bold:true;font.pixelSize:colors.px(15);color:colors.fg
                            text:tray.menuMode?(tray.activeItem?.title||qsTr("Меню")):qsTr("Системный трей")
                        }
                        GlassButton {id:configureButton;visible:!tray.menuMode&&!trayHeader.stackTitle;text:tray.managing?qsTr("Готово"):qsTr("Настроить");checkable:true;checked:tray.managing;accent:tray.accent;compactLabel:true;onClicked:tray.managing=!tray.managing}
                        GlassButton {id:closeButton;visible:tray.compact;text:"×";compactLabel:true;onClicked:tray.closePanel();accent:tray.accent}
                    }
                    GlassButton {
                        visible:!tray.menuMode&&trayHeader.stackTitle
                        Layout.alignment:Qt.AlignRight;Layout.maximumWidth:trayHeader.width
                        text:configureButton.text;checkable:true;checked:tray.managing;accent:tray.accent;compactLabel:true
                        onClicked:tray.managing=!tray.managing
                    }
                }
                Text {Layout.minimumWidth:0;font.family:colors.fontFamily;
                    Layout.fillWidth:true;visible:!tray.available||tray.partial||!!tray.resultMessage
                    color:colors.muted;wrapMode:Text.WordWrap;font.pixelSize:colors.px(11);textFormat:Text.PlainText
                    text:tray.resultMessage||(!tray.available?qsTr("Существующий StatusNotifierWatcher недоступен. Штатный трей не изменён."):tray.partial?qsTr("Некоторые значки временно недоступны"):"")
                }
                Text {
                    Layout.fillWidth:true;visible:tray.managing&&!tray.menuMode
                    text:i18n("Встроенные виджеты Plasma настраиваются отдельно через параметры штатного системного трея.")
                    color:colors.muted;wrapMode:Text.WordWrap;font.pixelSize:colors.px(10)
                }
                GlassButton {
                    Layout.fillWidth:true;visible:tray.managing&&!tray.menuMode
                    text:i18n("Настройки уведомлений KDE")
                    onClicked:tray.dispatch("--quick-native notifications","action",0)
                }
                QQC2.ScrollView {
                    Layout.fillWidth:true;Layout.fillHeight:true;clip:true;contentWidth:availableWidth
                    ColumnLayout {
                        width:parent?.width||290; spacing:4
                        Repeater {
                            model:tray.menuMode?tray.menuItems:tray.managing?tray.ordered:tray.ordered.filter(e=>(!tray.compact||!tray.shown.some(s=>s.key===e.key))&&!tray.prefs.hidden.includes(e.key))
                            Loader {Layout.minimumWidth:0;
                                required property var modelData
                                Layout.fillWidth:true
                                property var entry:modelData
                                sourceComponent:tray.menuMode?menuRow:appRow
                            }
                        }
                        Text {Layout.minimumWidth:0;font.family:colors.fontFamily;
                            Layout.fillWidth:true;visible:!tray.menuMode&&!tray.managing&&!tray.ordered.some(e=>(!tray.compact||!tray.shown.some(s=>s.key===e.key))&&!tray.prefs.hidden.includes(e.key))
                            color:colors.muted;font.pixelSize:colors.px(12);wrapMode:Text.WordWrap
                            text:qsTr("Нет дополнительных значков. Нажмите «Настроить», чтобы выбрать их состав.")
                        }
                    }
                }
            }
        }
    }
    Component {
        id:appRow
        Item {
            id:r;implicitHeight:36;implicitWidth:280
            readonly property var e:parent.entry
            RowLayout {
                anchors.fill:parent;spacing:4
                TrayIcon {entry:r.e;Layout.preferredWidth:28;Layout.fillHeight:true}
                AdaptiveText {Layout.minimumWidth:0;font.family:colors.fontFamily;
                    Layout.fillWidth:true;elide:Text.ElideRight;textFormat:Text.PlainText;font.pixelSize:colors.px(12);color:colors.fg;text:r.e.title
                }
                GlassButton {
                    visible:tray.managing;Layout.preferredWidth:35;text:tray.prefs.pinned.includes(r.e.key)?"●":"○";accent:tray.accent
                    Accessible.name:i18n("Закрепить %1",r.e.title);onClicked:tray.changePin(r.e.key)
                }
                GlassButton {
                    visible:tray.managing;Layout.preferredWidth:35;text:tray.prefs.hidden.includes(r.e.key)?"⊘":"◎";accent:tray.accent
                    Accessible.name:i18n("Скрыть %1",r.e.title);onClicked:tray.changeHidden(r.e.key)
                }
                GlassButton {visible:tray.managing;Layout.preferredWidth:28;text:"↑";accent:tray.accent;onClicked:tray.moveKey(r.e.key,-1)}
                GlassButton {visible:tray.managing;Layout.preferredWidth:28;text:"↓";accent:tray.accent;onClicked:tray.moveKey(r.e.key,1)}
            }
        }
    }
    Component {
        id:menuRow
        Item {
            id:mr;implicitHeight:e.separator?9:35;implicitWidth:280;readonly property var e:parent.entry
            Rectangle {visible:e.separator;anchors.verticalCenter:parent.verticalCenter;width:parent.width;height:1;color:colors.muted;opacity:.5}
            GlassButton {
                anchors.fill:parent;visible:!mr.e.separator;enabled:mr.e.enabled===true;accent:tray.accent
                // Labels are formatted as plain strings, not Qt rich text.
                text:(mr.e.checked===true?"✓ ":mr.e.checked===false?"□ ":"")+tray.plainHint(mr.e.label)+(mr.e.submenu?" ›":"")
                icon.name:mr.e.icon||"";onClicked:tray.choose(mr.e)
            }
        }
    }
}
