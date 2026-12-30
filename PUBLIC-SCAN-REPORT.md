# Public source review — 0.32.3

Independent public edition derived from frozen 0.32.2 source and final native-preview/cursor correction. No private binary, log, raw configuration, user content or upstream source archive is included. Source manifest PUBLIC-MANIFEST.sha256 includes every source/document/media file except itself. The manifest is verified before packaging.

Translation source policy: 40 original GPL dictionaries byte-identical and hash-verified; removed all uncertain imported KDE mapping/excerpt data; replaced 1,970 values independently from original RU/EN keys, with explicit identity reviews. Generated public immutable domain smooth_kde_ui_v0_32_3. Exact whole catalog and switcher verification: 42,040 app values and 240 switcher values, 40 languages, no missing fallback or imported KDE values. This does not certify translation quality across all native speakers.

Source checks: exact public Rust 1.85.1 test run 282 passed; public version 0.32.3 release build succeeded. Python synthetic tests 39 passed; QML syntax for all 106 application files passed. Five native helper/plugin binaries built from the corresponding public source with Qt 6.8.2, KF6 6.13.0 and isolated import/behavior verification; these binaries are not included in the repository. Core-only source install/reinstall/uninstall/40 immutable catalogs and switcher local installation tested in disposable XDG directories. Public native Viewer with a synthetic backend confirmed settings, update section and Home.

Privacy review: allowlisted source and document paths only, no symlinks, executable machine code, generated .mo/.qm catalogs, logs, build caches or downloaded archives in the repository. Binary source assets are original verified Inter and Noto fonts with OFL notices, one attributed Smooth icon and four explicitly reviewed native synthetic screenshots from the 0.32.2 development UI. Screenshot PNGs contain only IHDR/IDAT/IEND chunks. Standard desktop theme icons shown in screenshots are not separately distributed.

Static scan: actual personal home paths, private host/domain indicators, internal artifact IDs, credential-shaped strings checked. /home/example and /home/test are synthetic fixture paths; a PRIVATE KEY delimiter is part of an original secret-detection test, not a key. Private-range IP examples are original search test fixtures. Optional example configurations are disabled; the usage example contains only synthetic data. Static scanning is not proof of absence of all private content.

Upstream attribution and complete included license notices: THIRD-PARTY-NOTICES.md, upstream/NOTICE.md, LICENSE, LICENSES/, app-local font notices. Public provider marks use neutral initials rather than copied contours.

No system-wide settings or global fonts were changed during public candidate QA. No live user window, clipboard, account or private data was read or captured.
