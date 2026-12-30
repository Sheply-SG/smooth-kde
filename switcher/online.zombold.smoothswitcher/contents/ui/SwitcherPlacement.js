// SPDX-License-Identifier: GPL-3.0-or-later
.pragma library
// KWin supplies screen geometry, not a Plasma containment/panel position.
// A user-selected edge with logical gap is an approximation, never an autodetected bar.
function axis(origin, extent, size, mode, gap) {
    const travel = Math.max(0, extent - size)
    const inset = Math.min(gap, travel / 2)
    return Math.round(origin + (mode === "start" ? inset : mode === "end" ? travel - inset : travel / 2))
}
function position(screen, width, height, placement, gap) {
    const safeGap = Number.isInteger(gap) && gap >= 8 && gap <= 160 ? gap : 76
    const xMode = placement === "left" ? "start" : placement === "right" ? "end" : "center"
    const yMode = placement === "top" ? "start" : placement === "bottom" ? "end" : "center"
    return {x: axis(screen.x, screen.width, width, xMode, safeGap), y: axis(screen.y, screen.height, height, yMode, safeGap)}
}
