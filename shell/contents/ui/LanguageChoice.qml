// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import "SmoothLanguage.js" as SmoothLanguage
SmoothComboBox {
    id:choice
    property string selectedKey:"auto"
    signal chosen(string value)
    property var choices:SmoothLanguage.options(i18n("Как в системе"))
    readonly property int desiredIndex:Math.max(0,choices.findIndex(x=>x.key===SmoothLanguage.mode(selectedKey)))
    model:choices
    textRole:"label"
    valueRole:"key"
    currentIndex:desiredIndex
    function reconcile(){if(count>0&&desiredIndex<count&&currentIndex!==desiredIndex)currentIndex=desiredIndex}
    function queue(){if(reconcileTimer)reconcileTimer.restart()}
    Timer{id:reconcileTimer;interval:0;repeat:false;onTriggered:choice.reconcile()}
    Component.onCompleted:queue()
    onDesiredIndexChanged:queue()
    onModelChanged:queue()
    onCountChanged:queue()
    onActivated:index=>{const row=choices[index];if(row&&valueAt(index)===row.key)chosen(row.key);queue()}
}
