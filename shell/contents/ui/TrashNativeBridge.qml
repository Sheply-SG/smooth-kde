// SPDX-License-Identifier: GPL-3.0-only
// Same KDE native trash jobs as org.kde.plasma.trash. No DirModel/status probe.
// This component is imported only by an opt-in Loader, not at applet startup.
import QtQuick
import org.kde.plasma.private.trash as TrashPrivate
Item {
    id:backend
    readonly property bool available:typeof TrashPrivate.Trash.emptyTrash==="function"&&typeof TrashPrivate.Trash.trashUrls==="function"&&typeof TrashPrivate.Trash.trashableUrls==="function"
    readonly property bool supportsOperations:available
    function openTrash(){
        if(!available)return false
        // Plasma releases with native openTrash use it; older versions use
        // KDE's canonical trash:/ URL through Qt desktop services.
        if(typeof TrashPrivate.Trash.openTrash==="function"){TrashPrivate.Trash.openTrash();return true}
        return Qt.openUrlExternally("trash:/")
    }
    function emptyTrash(){
        if(!available)return false
        TrashPrivate.Trash.emptyTrash()
        return true
    }
    function trashFiles(urls){
        if(!available||!urls||urls.length<1||urls.length>32)return false
        const valid=TrashPrivate.Trash.trashableUrls(urls)
        // Do not partially move an invalid multi-file drop.
        if(!valid||valid.length!==urls.length)return false
        for(let i=0;i<urls.length;i++)if(String(valid[i])!==String(urls[i]))return false
        TrashPrivate.Trash.trashUrls(valid)
        return true
    }
}
