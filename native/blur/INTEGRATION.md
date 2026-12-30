# Smooth KDE live native background blur

The optional package uses KF6WindowSystem, not screen capture, image overlays, or global compositor changes. It requests a blur behind the current window with a QRegion in logical client pixels — union of individually rounded visible glass islands clipped by parent clipping and window bounds. It will never enable a null region (that has a whole-window meaning). The bridge accepts only the caller's explicit anchor and its descendants in that same window; visibility and hierarchy changes trigger coalesced asynchronous updates (no continuous polling). Active is true only after a region request is sent for a platform that reports BlurBehind support. It is not proof the compositor actually painted the blur.

## Normal build (on a machine with Qt6 and KF6 development packages)
From staging/blur-next:
```sh
cmake -S src -B build -DCMAKE_BUILD_TYPE=Release
cmake --build build --parallel 2
ctest --test-dir build --output-on-failure
# package/BlurBridge.qml and package/blur/qmldir are unchanged; use build/blur/libsmoothblurplugin.so
```

Staging's prebuilt x86_64 .so used GCC 14.2, Qt 6.8.2 and KF6WindowSystem 6.13. It has no bundled Qt/KF6 runtime nor absolute RPATH. ABI compatibility must be verified in the target KDE installation; missing/unsupported library is an ordinary optional-loader failure. No SDK packages were installed system-wide.

## QML integration

Copy only `package/BlurBridge.qml` and `package/blur/{qmldir,libsmoothblurplugin.so}` into the applet's contents/ui. Do not copy test.qml or SDK into the package. Put this in optional Loader (do not import Smooth.Blur at main.qml top level). The anchors must be within the *owned* test panel (never when sharing a containment with other widgets) or the applet's own separate popover:

```qml
Loader {
    id: blurLoader
    active: dedicatedPanel && !highContrast && !powerSaver
    source: "BlurBridge.qml"
    onLoaded: {
        item.blurAnchor = Qt.binding(() => bar)
        item.blurEnabled = Qt.binding(() => dedicatedPanel && !highContrast && !powerSaver)
        item.blurIslands = Qt.binding(() => actualGlassItems)
    }
}
```

actualGlassItems must be a live JS array of actual Glass Rectangle Loader.item references, not delegates without radius. Rebuild on Repeater itemAdded/itemRemoved and Loader itemChanged (or delegate registers/unregisters on Loader readiness). For horizontal islands, use `islandRepeater.itemAt(i).glassItem`; expose readonly property Item glassItem: widget.item in delegate. For vertical islands expose same from a named vertical loader. Panel ownership check must use dedicated sole-widget containment. For popup, pass separate `blurAnchor: flyout` and `blurIslands:[popupGlass]`. Ensure the popup surface isn't opaque (translucent background color). Do not use the plugin if the popup is an in-panel child rather than a separate window. The popup bridge must be active only while visible.

If `Loader.status!==Loader.Ready` or `!item.blurActive` use the project's normal wallpaper-tinted glass/solid/high-contrast fallback. Do not report tint as live blur. No global blur effect should be enabled by the applet. On KWin where blur is disabled, user retains existing settings and fallback.

## Results
Separate Qt 6.8 offscreen runner:
- two rounded islands: 6356 logical pixels, 60 rectangles, corners and middle gap outside region;
- moving first while hiding second: 3656 px/30 rects; hidden and non-descendant foreign items excluded.
- disabled: 0 pixels/0 rects, active false.
- relative directory `import "blur" as NativeBlur` loaded the actual compiled QML plugin.
- offscreen platform reports no blur effect (active false), intentionally. Real compositor visual testing remains separate and must only be on a temporary own window.

## Optional original shortcuts
On a development machine, additionally install KF6GlobalAccel development headers (package libkf6globalaccel-dev). The standard CMake build compiles a separate native QML module. If only blur is needed use `-DBUILD_HOTKEYS=OFF` so the hotkey dependency is not required.

Copy `package/HotkeyBridge.qml` and `package/hotkeys/{qmldir,libsmoothhotkeyplugin.so}` into contents/ui. The loader must be off by default and activated by explicit user setting named (for example) `enableOriginalHotkeys`. Also require a dedicated Smooth panel; don't use in each widget instance or when both preview and stable are active.
```qml
Loader {
    id: hotkeyLoader
    active: dedicatedPanel && Plasmoid.configuration.enableOriginalHotkeys
    source: "HotkeyBridge.qml"
    onLoaded: item.hotkeysEnabled = true
}
Connections {
    target: hotkeyLoader.item
    ignoreUnknownSignals: true
    function onInvoked(action) { root.handleOriginalHotkey(action) }
}
```

The original mappings are:
- Meta+A: quick
- Meta+N: notifications
- Meta+V: clipboard
- Meta+B: tray
- Meta+Ctrl+V: sound
- Meta+X: system
- Meta+1..9: task-1 through task-9 (cycle/activate current ordered dock entry)
- Meta+Shift+1..9: task-new-1 through task-new-9 (new instance of ordered dock entry).

The module does not register Meta itself, Ctrl+Esc or Ctrl+Shift+Esc, does not intercept key input, and leaves global KWin/Plasma assignments alone. Before attempting any registration it checks that the existing KDE shortcut service is running, the dedicated component has no active instance and the key has no exact or multi-chord conflict. It never uses the steal API. KDE's own registration result is checked. The action names all use the isolated custom component and only own QAction registrations are removed. A failure is represented by unavailable/registered status; no auto retry or daemon start.
QA: isolated offscreen DBus with no service: initial disabled 0 registered /24 requested, opt-in 0 registered /24 unavailable, disabled clears status. Real desktop registration is deliberately not tested because the user should retain control of the opt-in setting. Do not claim desktop registration verified.
