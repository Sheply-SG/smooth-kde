// SPDX-License-Identifier: GPL-3.0-only
// An action is never broken into words/letters. If the entire available width
// is smaller than the natural button, elide instead and expose its full tooltip.
GlassButton {
    compactLabel:true
    width:Math.min(implicitWidth,parent?Math.max(0,parent.width):implicitWidth)
    height:implicitHeight
}
