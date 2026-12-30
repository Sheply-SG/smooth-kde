# smooth-kde

**Smooth Shell for KDE Plasma 6 · 0.29.1**

A user-local KDE/Wayland adaptation of [Smooth 0.7.1](https://github.com/fursonek/smooth/releases/tag/v0.7.1): translucent islands, a compact application dock and integrated desktop tools. Built with Qt/QML, native KDE APIs and a small dependency-free Rust backend. It is an independent GPLv3 project, not an official KDE or Smooth release.

[Русская версия](README.ru.md) · [Installation](INSTALL.md) · [Build from source](BUILD-SOURCE.md) · [License and credits](THIRD-PARTY-NOTICES.md)

## Screenshots

Screenshots show isolated demonstrations with synthetic content, not a user's desktop or clipboard. The panel and Start views below are from the preceding 0.28 visual QA; the clipboard and settings views are from 0.29.

| Dark panel (0.28) | Light panel (0.28) |
| --- | --- |
| ![Dark panel with grouped islands](docs/screenshots/dark-bar.png) | ![Light panel with grouped islands](docs/screenshots/light-bar.png) |

| Start menu (0.28) | Image clipboard preview (0.29) |
| --- | --- |
| ![Start menu](docs/screenshots/dark-start-button.png) | ![Synthetic image preview](docs/screenshots/image-dark.png) |

| File clipboard preview (0.29) | Panel wheel settings (0.29) |
| --- | --- |
| ![Synthetic file list](docs/screenshots/files-light.png) | ![Optional wheel actions](docs/screenshots/settings-dark.png) |

## What it does

- Configurable glass-style islands, themes, accents, animated dock, application search, folders, window grouping, native thumbnails and virtual desktop controls.
- Start, Home, System, AI and Clipboard flyouts: calendar, reminders, timer, media controls, CPU/RAM/GPU/network/disk/battery readings and local utilities.
- Optional native KDE notifications and a separate KWin Alt+Tab theme; existing panels and shortcuts remain under KDE's control.
- Optional weather, public GitHub activity, local AI quota summaries and calendar subscriptions; disabled by default.
- In 0.29: typed image/file clipboard previews via supported Klipper APIs, optional wheel actions over empty panel space, and configurable placement and hover selection for the KWin switcher. Native support varies by KDE version.

No Windows binary, Wine or replacement window manager is involved. Optional integrations fail safely when their native KDE modules are unavailable; support for every hardware feature or exact Windows behavior is not claimed.

## Install from source

Requirements: KDE Plasma 6, Qt 6, Rust/Cargo and Python 3.11+. Optional native modules require matching Qt/KF6 development libraries and CMake.

```sh
./scripts/build.sh
./scripts/build-native.sh    # optional
./scripts/install-user.sh
./switcher/install-local.sh # optional
```

Open Plasma desktop edit mode and add the Smooth Shell panel or widget. **Keep the existing panel until you have tested the new one.** Select Smooth Glass manually in System Settings if you installed the optional switcher. Detailed prerequisites, limitations, upgrade and rollback instructions: [INSTALL.md](INSTALL.md), [BUILD-SOURCE.md](BUILD-SOURCE.md).

## Privacy and optional features

The core uses local system APIs. Optional external sources require explicit settings; no API token is required by default. Clipboard previews and file/image actions operate on user-selected content and use native availability checks. The installer does not change global fonts, themes, KWin settings, existing panels or firewall settings. The native KDE notification applet may be added separately to provide notification banners.

## Source release

This source-only 0.29.1 edition derives from the 0.29.0 development build. It deliberately omits third-party logo contours and frozen imported KDE translation excerpts. Neutral provider initials and verified original Smooth dictionaries retain functionality; RU/EN are complete, other languages have explicit English fallback. The distinct immutable translation domain `smooth_kde_ui_v0_29_1` avoids replacing an existing catalog. No compiled native libraries, executable release binaries or personal data are included.

See [PUBLIC-SCAN-REPORT.md](PUBLIC-SCAN-REPORT.md) for this candidate's verification, [PARITY.md](PARITY.md) for development history and [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md) for licensing and upstream credit.
