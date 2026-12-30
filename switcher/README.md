# Smooth Glass: optional native KWin task switcher

Plasma 6.6/6.7 native TabBox layout. Real KWin window thumbnails, caption/icon,
keyboard navigation (Alt+Tab remains handled by KWin, arrows/Home/End/Enter),
mouse activation, responsive one-row/grid layout with scrolling for many windows.
The translucent purple panel has rounded cards; actual compositor blur follows
the active Plasma theme/KWin effects and is not forced by this package.

Installation is optional and user-local: run `./install-local.sh`, then select
**Smooth Glass** under System Settings → Window Management → Task Switcher.
No shortcuts or configuration are edited by the installer. To uninstall, choose
your previous switcher in Settings then remove the installed
`~/.local/share/kwin/tabbox/online.zombold.smoothswitcher` directory (or
the equivalent under XDG_DATA_HOME). No root installation.

Native API/host contract referenced from KDE's GPL-2.0-or-later
[Thumbnail Grid (Plasma 6.7)](https://github.com/KDE/kwin/blob/Plasma/6.7/src/tabbox/switchers/thumbnail_grid/contents/ui/main.qml),
copyright Chris Holland (2020) and Nate Graham (2023). The Smooth layout is
independent GPL-3.0-or-later, consistent with the project license.

Live KWin integration requires a Plasma Wayland/X11 session. The isolated SDK
on isolated test host does not contain org.kde.kwin; a QML syntax check is not a live
KWin compositor test.

## Placement and selection (0.29)

By default, the existing centered layout and click-only mouse selection stay unchanged.
Optional explicit install choices (only the Smooth theme package is modified):

```sh
./install-local.sh --placement bottom --gap 76 --selection hover
# or restore existing/default behavior
./install-local.sh --placement middle --gap 76 --selection click
```

`--placement` supports `middle`, `top`, `bottom`, `left`, `right`; `--gap` is
8–160 logical pixels, the user-selected distance from the screen edge. This
approximates “At the bar” when the chosen edge and gap match your panel. It is
not automatic per-monitor panel detection: KWin's `SwitcherItem` provides
screen geometry, not Plasma bar geometry. The gap contracts on very small
screens so the popup remains within the screen whenever its own size fits.
`--selection click` leaves the native current index unaffected by pointer motion;
`hover` selects a real native row on deliberate pointer motion inside a matching
card, but never activates it directly. Alt+Tab remains KWin-controlled; explicit
click activates, middle click closes (same as before). Both modes retain native
keyboard navigation. Ordinary updates preserve previously validated choices.
If KWin caches the installed layout, re-select it from its normal Settings page.

For **Only windows of this screen**, open KDE System Settings → Window
Management → Task Switcher → Filter windows by → Screens → Current screen.
KWin filters its actual list before the theme renders it. No theme-side filtering,
shortcut interception, or `kwinrc` changes are performed; the active-screen rules
(including the user's screen-focus policy) remain native KWin, not necessarily
identical to Windows Smooth's pointer-screen rule. See KWin 6.7
[SwitcherItem](https://github.com/KDE/kwin/blob/Plasma/6.7/src/tabbox/switcheritem.h)
[KCM filter controls](https://github.com/KDE/kwin/blob/Plasma/6.7/src/kcms/tabbox/main.ui), and [TabBox model filtering](https://github.com/KDE/kwin/blob/Plasma/6.7/src/tabbox/tabbox.cpp) (`checkMultiScreen` compares a real window output with the active output).

По умолчанию — центр и выбор только кликом. Для панели снизу выберите `bottom`,
для панели сверху `top`; отступ `--gap` задаётся вручную. `--selection hover` —
выбор движением мыши, `click` — только кликом. Окна текущего монитора выбираются
в системных настройках KDE (Управление окнами → Переключение задач → фильтр
по экрану → Текущий экран). Smooth не изменяет настройки KWin.
