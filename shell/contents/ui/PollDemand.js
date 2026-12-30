// SPDX-License-Identifier: GPL-3.0-only
.pragma library

// Visible meter demand only; the settings pane always gets the full legacy schema.
function metrics(islands,visible,settingsOpen,clockBattery,calendarOpen) {
    if(settingsOpen)return "--metrics"
    if(!visible)return clockBattery&&calendarOpen?"--metrics-panel 16":""
    let mask=0
    if(islands.includes("cpu"))mask|=1
    if(islands.includes("ram"))mask|=2
    if(islands.includes("network"))mask|=4
    if(islands.includes("diskio"))mask|=8
    if(islands.includes("battery")||(clockBattery&&(islands.includes("clock")||calendarOpen)))mask|=16
    if(islands.includes("gpu"))mask|=32
    return mask?"--metrics-panel "+mask:""
}
function controls(islands,visible,settingsOpen,clockSound,respectPowerSaver,wheel) {
    if(settingsOpen)return "--controls"
    if(!visible)return ""
    let mask=0
    if(islands.includes("pill")||(islands.includes("clock")&&clockSound)||wheel==="volume")mask|=1
    if(respectPowerSaver)mask|=2
    if(islands.includes("disk"))mask|=4
    return mask?"--controls-panel "+mask:""
}
function media(islands,visible,homeOpen,autoLyrics) {
    // The capsule must detect a new song even when it currently displays something else.
    return homeOpen||(visible&&(islands.includes("pill")||autoLyrics))
}
function current(command,requestedEpoch,demand,currentEpoch){
    return command===demand&&requestedEpoch===currentEpoch
}
