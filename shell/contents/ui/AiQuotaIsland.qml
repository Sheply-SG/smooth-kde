// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Layouts
import "AiQuotaLogic.js" as Quota
Item{
    id:island
    property var rows:[]
    property string detailMode:"current"
    property string countMode:"left"
    property int accountCount:0
    property color accent:"#a88bff"
    ThemePalette{id:colors}
    readonly property int cap:detailMode==="current"?4:6
    function slot(p){
        if(detailMode==="current")return p.selected.length?26:82
        if(detailMode==="rings"||detailMode==="apart")return p.selected.length?30:82
        return (detailMode==="names"?115:detailMode==="marks"?72:55)+(p.selected.length>1?24:0)
    }
    readonly property bool prefix:detailMode==="current"||!rows.length
    readonly property real naturalWidth:rows.length?Math.min(colors.unit(320),(prefix?24:12)+rows.slice(0,cap).reduce((n,p)=>n+colors.unit(slot(p))+4,0)):92
    readonly property int visibleCount:{
        let room=Math.max(0,width-(prefix?24:12)+.5),n=0
        for(const row of rows.slice(0,cap)){const need=colors.unit(slot(row))+4;if(need>room)break;room-=need;n++}
        // Compact ring-only mode still fits one ring without the text prefix.
        if(!n&&rows.length&&rows[0].selected.length&&width>=Math.max(32,colors.unit(28))&&["rings","apart"].includes(detailMode))return 1
        return n
    }
    function display(p){
        if(p.selected.length)return p.selected.map(w=>Number.isFinite(w.value)?Math.round(w.value)+"%":"—").join(" / ")
        return Quota.balanceText(p.balance,Qt.locale())||"—"
    }
    readonly property string fullSummary:rows.slice(0,16).map(p=>p.selected.length?(p.label?p.label+" · ":"")+p.selected.map(w=>(w.label?w.label+" ":"")+(Number.isFinite(w.value)?Math.round(w.value)+"%":"—")).join(" / "):(p.label+" · "+i18n("Баланс по экспорту: %1",display(p)))).join("\n")
    RowLayout{
        anchors.fill:parent;anchors.leftMargin:6;anchors.rightMargin:6;spacing:4
        Text{visible:island.prefix||island.visibleCount===0;font.family:colors.fontFamily;text:"{}";color:island.accent;font.bold:true;font.pixelSize:colors.px(13)}
        AdaptiveText{visible:island.visibleCount===0&&island.width>=75;Layout.fillWidth:true;Layout.minimumWidth:0;font.family:colors.fontFamily;text:island.rows.length?island.display(island.rows[0]):i18n("ИИ · %1",island.accountCount);color:colors.fg;elide:Text.ElideRight;font.pixelSize:colors.px(11)}
        Repeater{model:island.rows.slice(0,island.visibleCount);RowLayout{
            required property var modelData
            Layout.minimumWidth:0;Layout.preferredWidth:colors.unit(island.slot(modelData));spacing:3
            AiQuotaDisplayRing{visible:modelData.selected.length>0;amounts:modelData.selected;provider:modelData.provider;label:modelData.label;showMark:["apart","marks"].includes(island.detailMode);showNumber:island.detailMode==="current"&&modelData.selected.length===1;accent:island.accent;Layout.preferredWidth:Math.min(colors.unit(island.detailMode==="current"?25:28),Math.max(18,island.height-8));Layout.preferredHeight:Layout.preferredWidth}
            AiQuotaMark{visible:!modelData.selected.length&&["apart","marks","names"].includes(island.detailMode);provider:modelData.provider;label:modelData.label;ink:colors.fg;Layout.preferredWidth:15;Layout.preferredHeight:15}
            AdaptiveText{visible:island.detailMode==="names"||(!modelData.selected.length)||["numbers","marks"].includes(island.detailMode);Layout.fillWidth:true;Layout.minimumWidth:0;text:(island.detailMode==="names"?modelData.label+" ":"")+island.display(modelData);textFormat:Text.PlainText;font.family:colors.fontFamily;color:colors.fg;font.pixelSize:colors.px(10);elide:Text.ElideRight}
        }}
        Item{Layout.fillWidth:true;Layout.minimumWidth:0}
    }
}
