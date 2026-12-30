// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import "secretclipboard" as Native
Item {
    width:0;height:0
    readonly property bool available:backend.available
    function copyCode(code){return backend.copyCode(code)}
    Native.SecretClipboard {id:backend}
}
