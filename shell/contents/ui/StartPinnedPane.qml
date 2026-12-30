// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import "PinLayout.js" as Pins
ColumnLayout {
    id: root
    property var apps: []
    property var pinUrls: []
    property var folders: []
    property bool listMode: false
    property bool animated: true
    property color accent: "#a88bff"
    signal launchRequested(string token)
    signal pinRequested(string desktopId)
    signal folderRequested(string desktopId)
    signal revealRequested(string desktopId)
    signal managerRequested()
    signal orderRequested(var urls)
    signal foldersRequested(var folders,string openedName)
    property string sourceId: ""
    property string targetId: ""
    function cancelProposal() { if (confirm.opened) confirm.reject(); sourceId=""; targetId=""; folderName.text="" }
    function propose(a,b,mode) {
        if (mode==="folder") {
            if (!Pins.ungrouped(pinUrls,folders,a,b)||folders.length>=12)return
            sourceId=a;targetId=b;folderName.text="";confirm.open()
        } else {
            const next=Pins.move(pinUrls,folders,a,b,mode)
            if(next)orderRequested(next)
        }
    }
    QQC2.Dialog {
        id:confirm;title:qsTr("Создать папку закреплений");modal:true
        anchors.centerIn:QQC2.Overlay.overlay
        standardButtons:QQC2.Dialog.Ok|QQC2.Dialog.Cancel
        ColumnLayout {
            Text {Layout.minimumWidth:0; text:qsTr("Оба приложения останутся закреплёнными.");wrapMode:Text.WordWrap; Layout.fillWidth:true }
            GlassField { id:folderName;placeholderText:qsTr("Название папки");Layout.fillWidth:true;maximumLength:40 }
        }
        onOpened:folderName.forceActiveFocus()
        onAccepted:{
            const name=folderName.text.trim()
            const next=Pins.folder(root.pinUrls,root.folders,root.sourceId,root.targetId,name)
            if(next)root.foldersRequested(next,name)
        }
        onRejected:{root.sourceId="";root.targetId="";folderName.text=""}
        onClosed:{root.sourceId="";root.targetId="";folderName.text=""}
    }
    Flow {Layout.minimumWidth:0;
        Layout.fillWidth:true; spacing:4
        Repeater {
            model:root.apps
            AppTile {
                required property var modelData
                app:modelData; pinned:true; pinDragEnabled:true
                canReveal:true;canManagePackages:true
                listMode:root.listMode;listWidth:root.width;animated:root.animated;accent:root.accent
                onLaunch:root.launchRequested(modelData.token)
                onPin:root.pinRequested(modelData.id)
                onFolder:root.folderRequested(modelData.id)
                onReveal:root.revealRequested(modelData.id)
                onPackageManager:root.managerRequested()
                onPinDropped:(source,target,mode)=>root.propose(source,target,mode)
            }
        }
    }
}
