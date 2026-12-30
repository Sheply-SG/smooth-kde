// SPDX-License-Identifier: GPL-3.0-only
// One private, in-memory SIMPLE FavoritesModel as an exact app resolver.
// No KAStatsFavoritesModel, RootModel, or global RecentUsageModel.
import QtQuick
import org.kde.plasma.private.kicker as Kicker
import "DockJumpLogic.js" as Logic
Item {
    id:recent
    required property string desktopId
    readonly property bool resolved:resolver.count===1&&Logic.bareId(resolver.data(resolver.index(0,0),259))===desktopId
    property var entries:[]
    Kicker.FavoritesModel {
        id:resolver
        maxFavorites:1
        favorites:Logic.bareId(recent.desktopId)?[recent.desktopId]:[]
    }
    // Kicker's documented-in-source role enum: FavoriteIdRole=259,
    // ActionListRole=265. Read action list only after exact identity check.
    function read(){
        entries=[]
        if(!resolved)return false
        entries=Logic.recentActions(resolver.data(resolver.index(0,0),265))
        return true
    }
    function run(index,expected){
        if(!resolved||!Number.isInteger(index)||index<0||index>=entries.length)return false
        const selected=entries[index],arg=Logic.localRecentArg(selected.arg)
        if(!arg||!expected||expected.title!==selected.title||expected.arg[0]!==arg[0]||expected.arg[1]!==arg[1])return false
        const current=Logic.recentActions(resolver.data(resolver.index(0,0),265))
        if(!current.some(x=>x.title===selected.title&&x.arg[0]===arg[0]&&x.arg[1]===arg[1]))return false
        return resolver.trigger(0,"_kicker_recentDocument",arg)===true
    }
}
