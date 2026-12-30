// SPDX-License-Identifier: GPL-3.0-only
// KDE's private native HistoryModel is present in Plasma 6.3 and 6.7.4.
// Never instantiate this component automatically or outside a user-opened UI.
import QtQuick
import org.kde.plasma.private.clipboard 0.1 as Klipper
import org.kde.kitemmodels 1.0 as KItemModels

TypedClipboardPane{
    id:nativePane
    historyModel: filtered
    nativeMove: uuid=>history.moveToTop(uuid)
    // Plasma 6.7 introduces writable starred role and starredOnly.
    nativeStars: typeof history.starredOnly==="boolean"&&Number.isInteger(history.starredCount)
    nativeStarCount: nativeStars?history.starredCount:-1
    onStarredOnlyChanged: if(nativeStars)history.starredOnly=starredOnly
    // Proxy reads only the native type role, never display/text/decoration.
    Klipper.HistoryModel{id:history}
    KItemModels.KSortFilterProxyModel {
        id:filtered;sourceModel:history
        filterRoleName:"type"
        filterRegularExpression:RegExp(nativePane.kindFilter==="image"?"^4$":nativePane.kindFilter==="files"?"^8$":"^(4|8)$")
    }
}
