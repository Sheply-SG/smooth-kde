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
used for source syntax checking may not contain org.kde.kwin; a QML syntax check is not a live KWin compositor test. Native theme cache refresh depends on KWin selection or a later normal session.

## Положение и выбор / Placement and selection (0.29)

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

## Current application / Окна одного приложения (0.31)

The original Smooth “Alt and the key above Tab” mode has a native KWin
equivalent. In System Settings → Window Management → Task Switcher → Current
Application, configure Forward and Reverse (typically Alt+` and Shift+Alt+`,
depending on layout). This is the compositor's real current-application
switcher, not title matching. The same KDE settings page offers the separate
alternative switcher configuration and screen/desktop/activity filters.
Smooth does not register duplicate global shortcuts or edit KWin settings.
See [official Task Switcher handbook](https://docs.kde.org/stable_kf6/en/kwin/kcontrol/kwintabbox/).

В режиме поиска Home/End выбирают первое/последнее совпадение; Enter, клик и
закрытие доступны только совпавшим окнам. Неподходящие миниатюры остаются
приглушёнными, поскольку модель и отпускание Alt принадлежат KWin. Это не
замена нативной модели отфильтрованным списком.

## Localized switcher (0.32.1)
The release bundle contains the generated static 40-locale switcher dictionary, six exact labels per locale. Unlike the independent Smooth applet language setting, the KWin-hosted switcher follows the native Qt system locale (English fallback for unsupported locales). Source-only installation generates the same dictionary and localized QML in its temporary staging area; no global translator or KWin setting is changed. The 240 values and the exact six call-site replacement are checked against the generated TS files.
Русский: переключатель следует системному языку Qt/KWin; выбор языка апплета Smooth не меняет KWin. Все шесть строк локализованы, а клавиатура, расположение и настройки окон остаются штатными.
