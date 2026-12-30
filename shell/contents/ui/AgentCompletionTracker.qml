// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
QtObject {
    id: tracker
    property bool enabled: false
    property var baselines: ({})
    property var seen: ({})
    property real until: 0
    property int done: 0
    property int failed: 0
    function clear() { baselines=({});seen=({});until=0;done=0;failed=0 }
    onEnabledChanged: clear()
    function sample(sources, now) {
        if (!enabled) { clear(); return }
        const next={}, remembered={}
        for (const token in seen) if (now-seen[token]<300000 && now>=seen[token]) remembered[token]=seen[token]
        let d=0,f=0
        if (!Array.isArray(sources)||sources.length>16) { clear(); return }
        const counts={}
        for (const row of sources) if(row&&/^[a-f0-9]{16}$/.test(row.source)) counts[row.source]=(counts[row.source]||0)+1
        for (const row of sources) {
            if (!row||counts[row.source]!==1||!Number.isInteger(row.observed_at)) continue
            const observed=row.observed_at*1000
            if (observed>now||now-observed>120000||!Array.isArray(row.events)||row.events.length>64) continue
            const previous=baselines[row.source]
            if (previous!==undefined&&observed<previous) {next[row.source]=previous;continue}
            next[row.source]=observed
            for (const e of row.events) {
                if (!e||!/^[a-f0-9]{16}$/.test(e.token)||!Number.isInteger(e.at)||!["done","failed"].includes(e.status)) continue
                const at=e.at*1000
                if (at>observed||observed-at>120000||now-at>120000) continue
                const known=remembered[e.token]!==undefined
                remembered[e.token]=now
                // First sample only establishes baseline; never show historical completions.
                if (known||previous===undefined||observed<=previous||at<=previous) continue
                if(e.status==="done")d++;else f++
            }
        }
        baselines=next;seen=remembered
        if(Object.keys(remembered).length>4096){clear();return}
        if(d||f){done=d;failed=f;until=now+15000}
        // No current valid source: don't retain an obsolete visible notice.
        if(!Object.keys(next).length){until=0;done=0;failed=0}
    }
}
