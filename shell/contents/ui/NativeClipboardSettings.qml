// SPDX-License-Identifier: GPL-3.0-only
// KDE Plasma 6.3 native KlipperInterface API. Loaded solely on explicit button press.
import QtQuick
import org.kde.plasma.private.clipboard 0.1 as Klipper
Item {
    function openSettings(){ klipperInterface.configure() }
    Klipper.KlipperInterface { id:klipperInterface }
}
