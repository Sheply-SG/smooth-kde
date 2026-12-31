# Smooth KDE
**A native glass-style panel and dock for KDE Plasma 6.**

Smooth KDE brings configurable islands, an animated application dock, an integrated Start menu, and practical desktop tools into one optional Plasma panel. Built with Qt/QML, native KDE APIs, and a lightweight Rust backend. No replacement window manager, Wine, or Windows binaries.

[Download the latest release](https://github.com/Sheply-SG/smooth-kde/releases/latest) · [Русская версия](README.ru.md) · [Installation](INSTALL.md) · [Build from source](BUILD-SOURCE.md) · [Credits and licenses](THIRD-PARTY-NOTICES.md)



[Release notes and verification](RELEASE-NOTES.md)

## Interface

The screenshots were captured in an isolated native Plasma Viewer running development build 0.32.2 with synthetic app names, metrics and media. They demonstrate the UI retained by this public release, not a user's desktop or captures of 0.32.10.

![Dark panel with synthetic apps and system metrics](docs/screenshots/panel-dark.png)
![Light panel](docs/screenshots/panel-light.png)

| Start menu | Home tools |
|---|---|
| ![Dark Start menu](docs/screenshots/start-dark.png) | ![Light Home controls](docs/screenshots/home-light.png) |

## Highlights

- Glass-style panel islands, adaptive themes, dock and Start menu with app search, folders, and recent items.
- Native Wayland window previews, including minimized windows when KWin supplies a frame; keyboard and touch interactions, workspace switching, optional Alt+Tab theme.
- System meters, media controls, clock/calendar, focus timers, notifications, and clipboard utilities with native KDE integrations. The clock/calendar battery indicator respects local battery telemetry and display preferences. Optional independent notification banners are opt-in per app; see [the notification guide](NOTIFICATION-BANNERS.md).
- 40 app-interface languages and localized switcher strings. English and Russian are fully supported; additional translations have been checked for key/parameter coverage but are open to community language review. Bengali/Korean fallback fonts are bundled only for the application.
- Optional local AI task and quota display, encrypted clipboard pins via a dedicated KWallet, and user-chosen calendar or other external sources. No account or API token required to use the core panel.

Native features depend on the Plasma/KWin, Qt/KF6 and hardware capabilities. Tested environment and known limits: see release notes. Smooth KDE is an independent GPLv3 project inspired by Smooth by fursonek and contributors; not an official KDE or Smooth product.

## Quick install from source

Requirements: KDE Plasma 6 / Qt 6, compatible Rust/Cargo, Python 3.11+. Optional native modules need matching Qt/KF6 C++ development libraries.

    ./scripts/build.sh
    ./scripts/install-user.sh

Open Plasma desktop edit mode → Add Panel → Smooth Shell. Keep your existing panel until the new one is tested. For optional local native modules, build them with ./scripts/build-native.sh before installation. For optional Alt+Tab, run ./switcher/install-local.sh and select Smooth Glass manually. Detailed prerequisites, upgrade, backup and rollback: [INSTALL.md](INSTALL.md), [BUILD-SOURCE.md](BUILD-SOURCE.md).

## Privacy
The panel uses local native APIs. Optional data sources require explicit settings. Preview streams are requested only for the selected window and released when the preview closes. Clipboard history remains in KDE Klipper; pins and private data require explicit user actions. No global theme, font, KWin or existing panel setting is changed automatically by the installer.

## License
GPL-3.0-only; original GPL, MIT/Apache component and KDE attribution plus OFL font notices are preserved in [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md). Contributions, reproducible bugs and translation corrections are welcome.

### Upgrade safeguard
Version 0.32.9 refreshes only Smooth QML/JS source timestamps to prevent stale Qt compiled code on upgrade. Direct KPackage upgrades require the scoped helper in [QML-CACHE-REFRESH.md](QML-CACHE-REFRESH.md); no shared cache deletion.

### Optional KWin integration
The optional standard compositor-evidence script and matching ABI-specific receiver are disabled by default. It shares only an aggregate fullscreen/desktop enum through local D-Bus. See [manual setup](kwin-focus/README.md), with native KDE popups as fallback.

0.32.10 isolates the optional legacy X11 thumbnail type so missing native support cannot prevent the panel from loading; icon/title fallback remains available. See [THUMBNAIL-COMPAT-03210.md](THUMBNAIL-COMPAT-03210.md).
