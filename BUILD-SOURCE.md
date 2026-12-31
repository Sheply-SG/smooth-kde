# Build Smooth Shell from source (KDE Plasma 6)

This is a user-local prototype, not an official KDE component or an official Windows Smooth release. Do not remove your existing panel, change global KWin effects, or enable optional access until you have tested the new applet. Installation is reversible. No system package installation, network access, or sudo is performed by these scripts.

## Prerequisites
- GNU/Linux with KDE Plasma 6 / Qt 6. Private development builds were tested on Plasma 6.7.4 Wayland at 115%; see public release verification for testing of the actual public source. Other releases and architectures require local testing.
- Rust toolchain compatible with the sources (Rust 1.85+ is recommended; the project has no third-party Cargo dependencies), Cargo, Python 3.11+ (tomllib), POSIX shell and standard build tools.
- Optional native modules require CMake, C++17, Qt6 ≥6.8 development modules Core, Gui, Qml, Quick, Widgets, DBus; KF6 development packages WindowSystem, GlobalAccel, Wallet ≥6.0. Install matching development packages using your distribution's normal instructions. Native module ABI must match your local Qt/KF6 installation; do not install arbitrary binaries.
- Runtime dependencies and their optional fallback behavior are documented in README.md.

## Build and install
From this source tree:

    ./scripts/build.sh
    ./scripts/build-native.sh    # optional; build and test native modules locally
    ./scripts/install-user.sh   # installs in XDG_DATA_HOME, and generates immutable catalogs
    ./switcher/install-local.sh # optional task switcher, selected manually in KDE

The optional native build places generated libraries into shell/contents/ui/{blur,hotkeys,presence,secretclipboard} and the KWallet helper into dist/. These generated artifacts and build directories are ignored by Git. The install script can use a core-only build; features depending on missing native modules use their documented fallbacks. It does not activate the panel or change existing layout.

Do not install multiple versions with duplicate protected native QML modules in one running plasmashell process. When you choose to upgrade an installed applet containing native modules, save your panel settings and use a controlled Plasma shell restart; no OS or session restart is required.

## Translation catalogs
The 40 dictionaries in src/lang are byte-identical to the original Smooth v0.7.1 source archive (GPL-3.0-only with component exceptions). The generator verifies their SHA256 against upstream/dictionary-manifest.json and requires no archive or network. Original archive SHA256: 89aac5ec7767b743315957737eee30f102ce8bbfac90acae9f410b6668c585e7; upstream release URL is recorded in upstream/NOTICE.md.

The public 0.32.10 catalog is independent of 0.32.2. No extracted KDE translation dataset is bundled. The 40 original dictionaries and directly authored supplements generate all app and switcher labels. The distinct domain is smooth_kde_ui_v0_32_10; previous domains are retained for rollback. scripts/install-user.sh calls the generator and installs the versioned domain. For a build-only translation test:

    python3 scripts/generate_smooth_i18n.py --project "$PWD" --output build/i18n-test
    python3 tests/test_language_catalogs.py build/i18n-test
    python3 tests/test_switcher_catalogs.py build/i18n-test "$PWD"

The output is generated, not committed. See THIRD-PARTY-NOTICES.md for retained source attribution. Catalog completeness is not native-speaker verification.

## Uninstall
See INSTALL.md; remove only the explicitly installed applet and optional switcher. Never delete or overwrite unrelated user configuration.

## Optional KWin fullscreen evidence (0.32.9)
This experimental integration is off by default. Compile the receiver for your own compatible Qt SDK (Core, Qml, DBus, Qt 6.8+):

    cmake -S native/focus -B build/native-focus -DCMAKE_BUILD_TYPE=Release
    cmake --build build/native-focus --parallel 2
    install -m 755 build/native-focus/focus/libsmoothfocusplugin.so shell/contents/ui/focus/
    ./scripts/install-user.sh

This only installs Smooth user-local files, not KWin scripts. The separate standard KWin package may be installed manually from `kwin-focus/package` and enabled by the user in System Settings. See [the optional integration guide](kwin-focus/README.md). Keep ordinary KDE notifications enabled if eligibility is unknown or native evidence is unavailable.
