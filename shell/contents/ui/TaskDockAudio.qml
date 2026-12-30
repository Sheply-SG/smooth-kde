// SPDX-License-Identifier: GPL-3.0-only
// KDE Plasma's native volume model (same SinkInputModel and Client properties as
// the system Task Manager's PulseAudio.qml). No output-device model or fallback.
import QtQuick
import org.kde.plasma.private.volume
import "DockActions.js" as Actions
Item {
    id: audio
    visible:false
    function adjust(pid,direction){
        const streams=[]
        for(let i=0;i<rows.count;i++)streams.push(rows.objectAt(i))
        const s=Actions.uniqueStream(streams,pid)
        if(!s)return false
        const v=Actions.nextVolume(s.model.Volume,PulseAudio.NormalVolume,direction)
        if(v===null||s.pid!==pid||s.portalAppId||s.virtual)return false
        s.model.Volume=v
        return true
    }
    Instantiator {
        id:rows
        model:SinkInputModel{}
        delegate:QtObject{
            required property var model
            readonly property int pid:Number(model.Client?.properties["application.process.id"]||0)
            readonly property string portalAppId:model.Client?.properties["pipewire.access.portal.app_id"]||""
            readonly property bool virtual:model.VirtualStream!==false
        }
    }
}
