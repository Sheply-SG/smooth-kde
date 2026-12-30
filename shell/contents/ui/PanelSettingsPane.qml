// SPDX-License-Identifier: GPL-3.0-only
// Existing native Smooth-only containments, explicitly loaded by the operator.
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasma5support as Plasma5Support

ColumnLayout {
    id:pane
    Layout.fillWidth:true
    Layout.minimumWidth:0
    spacing:6
    ThemePalette{id:colors}
    signal currentHideModeConfirmed(string mode)
    property var catalog:[]
    property int currentPanelId:-1
    property int currentWidgetId:-1
    property bool open:false
    property var rows:[]
    property int selected:-1
    property var draftLayout:[]
    property string draftEdge:""
    property string draftHide:""
    property string draftLength:""
    property string status:""
    property bool busy:false
    property string command:""
    property var lastRequest:null
    readonly property var row:selected>=0&&selected<rows.length?rows[selected]:null
    readonly property bool editable:!!row&&row.editable===true&&!busy
    readonly property var edges:[{key:"bottom",label:i18n("Снизу")},{key:"top",label:i18n("Сверху")},{key:"left",label:i18n("Слева")},{key:"right",label:i18n("Справа")}]
    readonly property var hides:[{key:"none",label:i18n("Всегда видна")},{key:"autohide",label:i18n("Автоскрытие")},{key:"dodgewindows",label:i18n("Скрывать при касании окна")},{key:"windowsgobelow",label:i18n("Окна под панелью")}]
    readonly property var lengths:[{key:"fill",label:i18n("Вся сторона экрана")},{key:"fit",label:i18n("По островкам")},{key:"custom",label:i18n("Ручной размер")}]
    readonly property string program:{
        const path=decodeURIComponent(Qt.resolvedUrl("../tools/panel-settings.py").toString().replace(/^file:\/\//,""))
        return "/usr/bin/python3 '"+path.replace(/'/g,"'\\''")+"' "
    }
    function hex(s){return encodeURIComponent(s).replace(/%([0-9A-Fa-f]{2})|./g,(m,h)=>h?h.toLowerCase():("0"+m.charCodeAt(0).toString(16)).slice(-2))}
    function outputs(){
        // Native connector names and logical geometry are independently checked in Plasma API.
        // Never treat the index of Qt.application.screens as the Plasma ID.
        const out=[]
        for(const s of (Qt.application.screens||[])){
            const name=String(s?.name??"")
            const g={name:name,x:Number(s?.virtualX),y:Number(s?.virtualY),w:Number(s?.width),h:Number(s?.height)}
            if(/^[A-Za-z0-9_.-]{1,64}$/.test(name)&&[g.x,g.y,g.w,g.h].every(Number.isInteger)&&g.w>0&&g.h>0)out.push(g)
        }
        return out.slice(0,32)
    }
    function send(req){
        if(busy)return
        req.outputs=outputs()
        const h=hex(JSON.stringify(req))
        if(!h||h.length>32768)return
        busy=true;status="";lastRequest=req;command=program+h
        backend.connectSource(command)
    }
    function scan(){send({op:"scan"})}
    function select(index){
        selected=index
        draftLayout=Array.isArray(row?.layout)?row.layout.slice():[]
        draftEdge=row?.edge||"";draftHide=row?.hide||"";draftLength=row?.length||""
    }
    function rowLabel(r){
        const name=r.connector|| (r.screen<0?i18n("Отключённый экран"):i18n("Экран Plasma %1",r.screen))
        const size=r.geometry?" · "+r.geometry.w+"×"+r.geometry.h:""
        const here=r.panel===currentPanelId&&r.widget===currentWidgetId?" · "+i18n("эта панель"):""
        return name+size+" · #"+r.panel+here
    }
    function apply(field,value){
        if(!editable||!(field in row)||JSON.stringify(value)===JSON.stringify(row[field]))return
        send({op:"apply",panel:row.panel,widget:row.widget,plugin:row.plugin,screen:row.screen,field:field,value:value,previous:row[field]})
    }
    function toggleIsland(key,show){
        if(!editable||key==="dock")return
        const a=draftLayout.filter(k=>k!==key);if(show)a.push(key)
        draftLayout=a
    }
    function moveIsland(index,delta){
        if(!editable||index+delta<0||index+delta>=draftLayout.length)return
        const a=draftLayout.slice();const x=a.splice(index,1)[0];a.splice(index+delta,0,x);draftLayout=a
    }
    function safeRow(r){
        return r&&Number.isInteger(r.panel)&&Number.isInteger(r.widget)&&Number.isInteger(r.screen)&&typeof r.plugin==="string"&&/^online\.zombold\.smoothshell(?:\.preview[0-9]{1,6})?$/.test(r.plugin)
    }
    Plasma5Support.DataSource {
        id:backend;engine:"executable";connectedSources:[]
        onNewData:function(source,data){
            backend.disconnectSource(source);if(source!==pane.command)return
            pane.command="";pane.busy=false
            try {
                const v=JSON.parse(data.stdout)
                if(v.ok&&pane.lastRequest.op==="scan"){
                    if(!Array.isArray(v.rows))throw Error("rows")
                    const a=v.rows.filter(pane.safeRow)
                    a.sort((x,y)=>x.screen-y.screen||x.panel-y.panel)
                    const before=pane.row?.panel
                    pane.rows=a
                    const prev=a.findIndex(x=>x.panel===before)
                    const here=a.findIndex(x=>x.panel===pane.currentPanelId&&x.widget===pane.currentWidgetId)
                    pane.select(prev>=0?prev:here>=0?here:a.length?0:-1)
                    if(here>=0&&typeof a[here].hide==="string")pane.currentHideModeConfirmed(a[here].hide)
                    pane.status=a.length?i18n("Найдены панели Smooth: %1",a.length):i18n("Отдельные панели Smooth не найдены")
                }else if(pane.lastRequest.op==="apply"&&pane.safeRow(v.row)){
                    const a=pane.rows.slice(),i=a.findIndex(x=>x.panel===v.row.panel&&x.widget===v.row.widget)
                    if(i>=0){a[i]=v.row;pane.rows=a;pane.select(i)}
                    if(v.row.panel===pane.currentPanelId&&v.row.widget===pane.currentWidgetId&&typeof v.row.hide==="string")pane.currentHideModeConfirmed(v.row.hide)
                    pane.status=v.ok?i18n("Настройки выбранной панели применены"):i18n("Изменение не подтверждено; проверьте настройки KDE")
                }else pane.status=v.status==="stale"||v.status==="panel_changed"?i18n("Панель изменилась. Обновите список."):i18n("Управление панелями недоступно; используйте редактор KDE")
            }catch(e){pane.status=i18n("Управление панелями недоступно; используйте редактор KDE")}
            pane.lastRequest=null
        }
    }
    RowLayout{
        Layout.minimumWidth:0;Layout.fillWidth:true
        Text{Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WordWrap;font.family:colors.fontFamily;color:colors.fg;font.bold:true;text:i18n("Панели по мониторам")}
        GlassButton{text:pane.open?i18n("Свернуть"):i18n("Настроить");checkable:true;checked:pane.open;onClicked:pane.open=!pane.open}
    }
    ColumnLayout{
        visible:pane.open;Layout.fillWidth:true;Layout.minimumWidth:0
        Text{Layout.fillWidth:true;Layout.minimumWidth:0;font.family:colors.fontFamily;wrapMode:Text.WordWrap;color:colors.muted;text:i18n("Меняются только уже существующие отдельные панели Smooth. Добавление и перенос панели на другой монитор выполняются в редакторе KDE.")}
        GlassButton{Layout.fillWidth:true;text:i18n("Найти панели Smooth");enabled:!pane.busy;onClicked:pane.scan()}
        Text{Layout.fillWidth:true;Layout.minimumWidth:0;visible:!!pane.status;wrapMode:Text.WordWrap;color:colors.muted;text:pane.status}
        SmoothComboBox{Layout.fillWidth:true;visible:pane.rows.length>0;enabled:!pane.busy;model:pane.rows.map(pane.rowLabel);syncIndex:pane.selected;onActivated:pane.select(currentIndex)}
        Text{Layout.fillWidth:true;Layout.minimumWidth:0;visible:!!pane.row&&!pane.row.editable;wrapMode:Text.WordWrap;color:colors.muted;text:i18n("Эта панель заблокирована или экран недоступен. Изменения отключены.")}
        ColumnLayout{
            visible:!!pane.row&&pane.row.editable;Layout.fillWidth:true;Layout.minimumWidth:0
            RowLayout{Layout.minimumWidth:0;Layout.fillWidth:true
                Text{Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WordWrap;color:colors.fg;text:i18n("Сторона экрана")}
                SmoothComboBox{id:edge;model:pane.edges;textRole:"label";valueRole:"key";syncIndex:model.findIndex(x=>x.key===pane.draftEdge);enabled:pane.editable;onActivated:pane.draftEdge=currentValue}
                GlassButton{text:i18n("Применить");enabled:pane.editable&&edge.currentValue!==pane.row?.edge&&edge.currentIndex>=0;onClicked:pane.apply("edge",edge.currentValue)}
            }
            RowLayout{Layout.minimumWidth:0;Layout.fillWidth:true
                Text{Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WordWrap;color:colors.fg;text:i18n("Скрытие")}
                SmoothComboBox{id:hide;model:pane.hides;textRole:"label";valueRole:"key";syncIndex:model.findIndex(x=>x.key===pane.draftHide);enabled:pane.editable;onActivated:pane.draftHide=currentValue}
                GlassButton{text:i18n("Применить");enabled:pane.editable&&hide.currentValue!==pane.row?.hide&&hide.currentIndex>=0;onClicked:pane.apply("hide",hide.currentValue)}
            }
            RowLayout{Layout.minimumWidth:0;Layout.fillWidth:true
                Text{Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WordWrap;color:colors.fg;text:i18n("Длина панели")}
                SmoothComboBox{id:length;model:pane.lengths;textRole:"label";valueRole:"key";syncIndex:model.findIndex(x=>x.key===pane.draftLength);enabled:pane.editable;onActivated:pane.draftLength=currentValue}
                GlassButton{text:i18n("Применить");enabled:pane.editable&&length.currentValue!=="custom"&&length.currentValue!==pane.row?.length&&length.currentIndex>=0;onClicked:pane.apply("length",length.currentValue)}
            }
            Text{Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WordWrap;color:colors.muted;text:i18n("Ручной размер меняется в редакторе панели KDE.")}
            Text{Layout.fillWidth:true;Layout.minimumWidth:0;font.bold:true;color:colors.fg;text:i18n("Островки выбранной панели")}
            GridLayout{Layout.fillWidth:true;Layout.minimumWidth:0;columns:2
                Repeater{model:pane.catalog
                    SmoothCheckBox{required property var modelData;text:modelData.label;checked:pane.draftLayout.includes(modelData.key);enabled:pane.editable&&modelData.key!=="dock";Layout.fillWidth:true;onToggled:pane.toggleIsland(modelData.key,checked)}
                }
            }
            Repeater{model:pane.draftLayout
                RowLayout{required property string modelData;required property int index;Layout.fillWidth:true;Layout.minimumWidth:0
                    Text{Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WordWrap;color:colors.fg;text:pane.catalog.find(x=>x.key===modelData)?.label??modelData}
                    GlassButton{text:"↑";enabled:pane.editable&&index>0;onClicked:pane.moveIsland(index,-1)}
                    GlassButton{text:"↓";enabled:pane.editable&&index+1<pane.draftLayout.length;onClicked:pane.moveIsland(index,1)}
                }
            }
            GlassButton{Layout.fillWidth:true;text:i18n("Сохранить островки выбранной панели");enabled:pane.editable&&JSON.stringify(pane.draftLayout)!==JSON.stringify(pane.row?.layout);onClicked:pane.apply("layout",pane.draftLayout)}
        }
    }
}
