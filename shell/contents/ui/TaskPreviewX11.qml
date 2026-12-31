// SPDX-License-Identifier: GPL-3.0-only
// Optional legacy X11 thumbnail. Keep the platform type outside TaskPreviewCard
// so missing KDE exports cannot turn a preview feature into an applet load error.
import org.kde.plasma.core as PlasmaCore

PlasmaCore.WindowThumbnail {}
