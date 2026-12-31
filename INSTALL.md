# Installing Smooth Shell 0.32.10

This repository is source-only. Use KDE Plasma 6 (not Plasma 5). Build locally for your architecture and current Qt/KF6 ABI. Tested development builds used Plasma 6.3.4 / Qt 6.8 and Plasma 6.7.4 Wayland; the source-only candidate has not been installed on a new user's desktop.

## 1. Build

Install the development tools provided by your distribution: Rust/Cargo, Python 3.11+, and standard build tools. For optional native blur/hotkeys/presence/secretclipboard/KWallet modules install matching Qt6 and KF6 development libraries and CMake. See [BUILD-SOURCE.md](BUILD-SOURCE.md).

```sh
./scripts/build.sh
./scripts/build-native.sh # optional
./scripts/install-user.sh
```

The installer stages the package and 40 versioned localization catalogs in your XDG data directory, retaining a backup of any previous package. It does not activate the widget, alter existing panels or install system packages. No sudo is needed.

## 2. Add the widget

Enter desktop edit mode in Plasma. Choose Add Panel → Smooth Shell, or add the Smooth Shell widget manually to a panel. Adjust height, placement and autohide through the standard KDE panel settings. Keep your existing panel until the new one works.

For native KDE notification banners, keep KDE's standard notification applet (`org.kde.plasma.notifications`) active. One such companion can share the Smooth panel without forcing its opaque full-width background. Adding a bell is optional, not part of the installer.

## 3. Optional switcher

```sh
./switcher/install-local.sh
# or choose an explicit placement
./switcher/install-local.sh --placement bottom --gap 76 --selection hover
```

Select Smooth Glass in System Settings → Window Management → Task Switcher. Native filtering, shortcuts and window activation are handled by KWin. See [switcher/README.md](switcher/README.md).

## 4. Runtime and optional sources

Plasma TasksModel, Plasma5Support and standard KDE components provide native integration. Additional utilities, when installed, include busctl, wpctl, brightnessctl, nmcli, bluetoothctl, powerprofilesctl, notify-send, KRunner, Spectacle, KOrganizer, Klipper, kcmshell6, curl and tesseract. Missing utilities or optional private KDE APIs disable the corresponding action; the package does not download anything.

Weather, calendar subscriptions, AI quota summaries and public GitHub activity are optional and require explicit configuration (see examples/). Native image/file clipboard preview requires KDE's compatible Klipper module; otherwise open the native clipboard manager. Wheel actions are disabled by default.

## 5. Upgrade, rollback and uninstall

Back up existing panel settings and the previous package before upgrading. The source installer keeps a prior package under XDG_DATA_HOME/smooth-plasma-backups. Do not load multiple versions of native protected QML modules into the same plasmashell process; after saving settings, a controlled Plasma shell restart may be necessary when upgrading native plugins. The KWin theme is selected manually in native System Settings; KWin may refresh its own switcher cache on selection or a subsequent normal session. Smooth does not change global KWin settings or automatically restart the session.

Use the documented local restore helper after reviewing its usage (`scripts/restore-package.sh`); the uninstall helper removes only the explicitly installed Smooth packages, not unrelated settings. Remove the applet from the panel first. To remove the optional switcher, select the previous theme in KWin Settings and remove its user-local package.

Settings export/import includes appearance and selected panel preferences only, not private files, clipboard history, accounts, credentials or hardware identifiers.

Optional independent Smooth notification banners are disabled by default; see [the notification guide](NOTIFICATION-BANNERS.md) for per-app permissions, native history and limitations.

The full prebuilt source-inclusive release bundle is labelled Linux x86-64, glibc ≥2.39, Qt 6.8/KF6 6.13 ABI. It includes the native modules; no compiler is needed for that matching ABI. Otherwise use the core-only bundle where glibc is compatible or build locally. Verify SHA256SUMS before extracting. Checksums are not signatures.

### Upgrade through KPackage
After successfully upgrading a 0.32.9 or later plasmoid with kpackagetool6, before normally restarting plasmashell, run:

    python3 "${XDG_DATA_HOME:-$HOME/.local/share}/plasma/plasmoids/online.zombold.smoothshell/contents/tools/refresh-qml-timestamps.py"

The user-local source installer refreshes its staged package automatically. See [QML-CACHE-REFRESH.md](QML-CACHE-REFRESH.md). Do not delete the global Qt cache.

### Optional KWin fullscreen evidence
See [kwin-focus/README.md](kwin-focus/README.md) for the separate opt-in standard KWin script, native receiver ABI and manual installation/activation. Both are disabled by default; Smooth never enables the script or changes the global native notification settings. Standard KDE notifications remain recommended unless the optional configuration has been tested.
