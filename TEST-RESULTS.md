# Historical development test summary

Historical results refer to the private development build; raw QA logs, archives and host paths are not distributed. Public candidate tests are listed separately in PUBLIC-SCAN-REPORT.md.

# 0.9.0 — проверки 30.12.2026
* Rust 1.85.1: 146/146 unit tests, включая портированные search, calc, motion, QR, secrets, LRC, локальные квоты, JSON, metrics controls, civil dates, 40 locale catalogs and natural-language quickadd. Linux x86_64 optimized stripped ELF.
* Smoke PASS: реальные metrics, synthetic MPRIS, safe action allowlist, отключённые внешние источники, калькулятор, desktop inventory, motion, QR.
* Qt 6.8.2: qmlformat всех QML shell и switcher PASS.
* Plasma 6.3.4 Viewer в изолированном Xvfb/D-Bus: нативная TasksModel с четырьмя строками, открылись все пять страниц; metrics, media, controls, отключённые weather/github/quotas, QR и синтетическая загрузка. Нет ошибок создания QML-компонентов/ReferenceError/TypeError.
* TaskDock отдельно проверен с двумя тестовыми launcher-строками и диалогом превью; реальный Wayland PipeWire недоступен в изолированном SDK, проверка отложена.
* Скриншот test-viewer.png — отдельная тестовая сессия; не рабочий стол пользователя.
* KWin switcher: синтаксис, metadata и установка отдельного пакета. Реальное переключение окон/миниатюры требуют живого KWin/Wayland.
* Реальное управление устройствами, запуск приложений, AI API, содержимое личного буфера, реальные окна не проверялись. Kali test workstation офлайн. isolated test host не перенастраивался.
* Полный паритет не заявляется. См. PARITY.md.

* KPackage tool: isolated user-local install shell and switcher — PASS. Старые панели и kwinrc не менялись.
* Plasmoid integrity and binary permissions — PASS.

* 0.4 integration PASS: actual KDE NotificationManager Settings in isolated XDG config; start/stop DND returned true/true and no live user settings touched; pager component loaded (0 desktops in Xvfb without KWin). Native badges/progress adapters load with test launchers; real app data needs live KDE.
* Original quickadd «Стоматолог завтра в 15:30» parsed to 2026-12-31 15:30 and was saved to test calendar; timer «90 сек» gave 89 seconds remaining; date calculator «сегодня + 2» returned 2027-01-01. Verified backend and actual QML.

* 0.5: 146/146 тестов, включая оригинальный iCalendar parser (recurrence, exception, leap date, DST, Unicode BOM, bounds, meeting link), original download tests и Linux adapters. Smoke: synthetic .ics 3 recurring events; 2 в текущем месяце отображены в реальном QML, одно для выбранного дня, без ошибок.
* Опциональная капсула: синтетические метаданные старого/нового файла, подтверждение второй стабильной выборкой, отключение очищает состояние. Личных файлов пользователя не читали.

* 0.6: 146/146 тестов включая оригинальные альтернативные календари и локальный Steam adapter. Smoke: Vietnam lunar 17.02.2026 = 1/1; ICU Gregorian/Persian при доступности; GitHub shortcut no network; synthetic manifest appid123, запрет запуска неизвестного appid.
* Plasma Viewer PASS: dark/light переключились, 42 дня альтернативного календаря, web-результат, 40 приложений, 1 pinned, 1 recent, 1 Steam synthetic; без ошибок QML. Скрин test-viewer.png — светлая сетка, не реальный рабочий стол.

* 0.7: полный Rust suite 146/146, новое: синтетический 440 Hz сигнал, проверка выбора только default sink.monitor, запрет fallback на микрофон. Реальный звук не считывался; живой PipeWire нужен для интеграции.
* Plasma Viewer native notification model открывается/закрывается, Codes.js: 10/10 синтетических примеров (multi-language, mixed code, order vs code, phone rejection), никакой реальный OTP/clipboard не читали и не копировали. Все страницы открылись без диагностических QML ошибок.

* 0.8: 146/146 базовых и 2/2 новых unit tests prefs, smoke PASS. QML synthetic desktop entry закреплён и добавлен в папку (1 приложение), JSON экспортирован, импортирован, явное применение вернуло light и 1 папку. Native install в изоляции.

* Live KDE 6.7.4 / Qt 6.11.2 (test workstation) compatibility hotfix: VirtualDesktopInfo plus KWin D-Bus avoids missing private Pager plugin; music card intrinsic height on 115%; original bottom panel untouched. Source synchronized byte-for-byte.

* 0.9: 153/153 baseline suite and 2/2 newly added category parser tests; synthetic XDG nested/exclude, preferences and habits, disk stats excluding partitions. Smoke PASS.
* Plasma Viewer on scale 1.15: music card fits (104px, content implicit 55), native KDE category model not populated in stripped test runtime, fallback read 41 apps grouped into 9 categories, first category 3 entries, back works, system tiles open without QML errors. Live Kali native tree/fallback requires next verification.

### 0.9.2 UI checkpoint — 30 December
- Kali Plasma 6.7.4: installed isolated preview092 on lower test panel. Original panel moved to top and set to autohide; its ten applets preserved. User confirmed categories and indicated the white popup frame had disappeared.
- Start has persistent list/tile display modes. The panel uses a custom no-background dialog rather than the standard applet expansion; the generic applet tooltip is suppressed.
- Independent Plasma 6.3 virtual-display smoke test: QML parser passed all edited UI files; opening Start, list mode, and panel anchor returned true. No main.qml errors were reported. The Rust backend remains 0.9.0; this is a UI-only checkpoint.

### 0.10.0 — verified checkpoint, 30 December
- 162 Rust unit tests passed (including audio/device/wallpaper adapters); per-app audio actions use validated IDs, actual audio settings unchanged.
- Plasma viewer real XTest drag: AI moved after CPU; persistent order verified. Hidden/visible and non-removable launcher tested; 15 configurable islands.
- Wallpaper palette on generated blue swatch returned exactly #1478f0, no source image uploaded; audio pane loaded with no errors after replacing unavailable QQC2.Separator.
- Per-window controls/Alt+Tab additions passed agent isolated mock KWin tests. Actual Wayland video stream not yet verified.
- BT and removable device availability honest; no connected hardware to test on isolated test host.

### 0.11.0 — verified checkpoint, 30 December
- 178 Rust tests passed; read-only status sources and explicit mutations tested on synthetic fixtures.
- Integrated Plasma Viewer: volume event 40% after 20%, alternate Hebrew calendar 42 real dates and next month, clipboard/markup loaded, temporary clipboard state cleared on closing.
- Tray isolated private DBus fixture: list, pinned/hidden preference changes, DBusMenu and explicit click events; no watcher registration. Native Kali Wayland placement still requires live observation.
- Audio: fallback official user-local pactl path for systems without /usr/bin/pactl. No real volume change by testing.
- Desktop screenshot annotation saves new SVG copy only; drag-out Wayland not yet exercised.

### 0.12.0 — verified checkpoint, 30 December
- 194 Rust tests passed. Native network profile/radio/layout actions validated against mock data only; no real toggling performed by tests.
- Integrated virtual Plasma: tile movement returned expected order; quota ring and waiting count from fixture; pinned and search panes loaded; screenshot detector accepted only new stable fixture; no recurring QML errors.
- Vertical viewer: 48×630, 9 islands, vertical mode true. Real multi-monitor/vertical desktop setup not changed.
- Start pin drag/confirm/reorder verified independently with XTest; QML layout compatible. Real Wayland drag-out remains pending.
- AI account/status metadata adapters require explicitly configured export; no automatic transcript collection or network calls.

### 0.13.0 — verified checkpoint, 30 December
- 194 Rust tests passed, plus 8 Python local-update/atomic rollback synthetic tests.
- 40 translation catalogs; EN/RU 381/381 static UI labels, 60 equivalent labels from original dictionaries for remaining languages and explicit English fallback; native EN/RU/DE/AR checks.
- Integrated localized Plasma Viewer: title «Добрый день» and date locale ru_RU; high contrast and energy saver true -> animation false; web URL construction only, local unconfigured update unavailable; Hebrew calendar real 42 cells.
- New optional notification capsule only counts KDE unread notifications, never reads the body; screenshot watcher only selected folder metadata. No actual network, capture, audio, keyboard or device mutations during these tests.

## 0.14.0 verification — 2026-12-30
- Full Rust test binary: 215 passed; 0 failed. Python local update: 8 passed.
- Isolated KDE/Qt6.8 QML: source and localized package syntax checked; runtime tests: V14_PALETTE #9e121016, springBezier 48; V14_WALLPAPER true preview 210 bytes, Inter Variable; page 2 and page 5 opened, popup retreat true/false then closed false; corrected localized placeholder warnings and reran. No native real-user actions.
- Task hop/badge fixture 22 assertions; native Plasma viewer fixture two synthetic KDE TasksModel entries. Real KWin 6.7.4 and PipeWire synthetic window ready, node/serial; nested KWin two virtual outputs x=0→800 confirmed. No host configuration changes. Native blur region geometry passed isolated test; compositor visual blur not confirmed yet.
- AI adapters, microphone, removable-device, task manager unit fixtures validated. Actual device controls, real user app title counts, actual file drop onto app, and actual monitor geometry installation pending. Kali offline. isolated test host holds source and build only.

## 0.15.0 typography
Source QML-only patch SHA256 ee8afbe09bd30a1fc298c76df83cc8d53acad0e5ebbb48eee08faf993fa8b039, 33 QML files verified against original manifest. Rust code unchanged from 0.14 (215/215); built version 0.15.0. All staged QML parsed. 8 native Viewer component fixture runs 4 Qt scales × two widths (390/741 logical px): narrow 7→1 intentional dynamic tooltip; wide 1→0; vertical and horizontal clipping zero. Independent 13pt at 1.25 scale verifies logical font growth without double DPI. Six full isolated Plasma popup pages: native settings 100% and 150% 109 visible text 0 clipping; Start 115% 8 text 0; Home 125% 107 text with 1 dynamic title ellipsis only; Clipboard 150% 24 text 0; AI 115%14 text 0; TaskManager 150%21 text 0. Long dynamic bar music/artist/network strings have full tooltips. Test evidence and fixture in native/verification/typography. Actual Wayland device visual validation pending. No global setting changes. No real app, mic, tray or network actions were used in these fixtures.

## 0.16.0 dock
Patch SHA 4f9b7d68b2bd7d429ac3a3f9157ec8cfd1e07e29e5f3d24674c4811f2bf4b321. Native Viewer 11/11 including actual KDE launcher add/re-group persistence, local/remote invalid drop and lock guards, exact/ambiguous stream PID guard and bounded volume. Full integrated Rust 216/216; localized 100% setting panel 111 text, zero clipping. Optional KDE volume module unavailable on isolated host, physical stream mutation and external drag gesture not verified; native fail-closed. No global setting changes. See native/verification/dock-next.

## 0.17.0 system parity
220/220 Rust tests integrated; source component evidence 13 tests, isolated Viewer Bluetooth auto2→manual1→offline0→reconnect1 with zero battery preserved; explicitly applied exactly one mocked external brightness change. Integrated localized full Viewer at 100% and 150% reports V17_BT_COUNT2 with 0% and 78% fixture devices, 129 settings text elements 0 truncated/vertical/horizontal, long dynamic bar values intentionally elide. Real monitor/BlueZ and KWin Night Light not mutated or verified. Native Night Light fallback remains. Evidence in native/verification/system-parity.

## 0.18.0 signed remote update
Patch SHA 3edfba5b92736697949a07ad8e9aef99e84824cd157a96e86600d7c950265614. Integrated 20/20 Python (12 new +8 local apply/rollback), no live network calls. Isolated Viewer synthetic candidate and prepare signals, exact version+SHA, default-disabled timer. Full localized settings UI (including prepared update pane) 133 visible text items, 0 horizontal/vertical clipping at 100/150%, synthetic values only. Rust unchanged (220 tests from 0.17) version 0.18 compiled. No real update applied. Source documentation REMOTE-UPDATE.md.

## 0.19.0 GitHub / clipboard
228/228 Rust full suite, Github component 7/7 plus actual synthetic CLI and native Viewer. Clipboard isolated 6 Rust and 3 QtTest keyboard/filter/mocks; native Viewer ready, typed-five assertion. Integrated localized home at 125%, 113 visible labels 0 horizontal/vertical clip, long music title intentionally elided; clipboard at 150%, 26 labels 0 clipping, synthetic exact GitHub total7 available. No real clipboard, tokens or network accessed. Full evidence in native/verification/github-calendar and clipboard-parity.

## 0.20.0 integrated
231/231 Rust. Isolated native panel scripts 15/15, wave fixture, native Viewer panel settings with mock IDs. Night/notification 17/17 and mocked exact native action/metadata behavior; no real actions. Clipboard pin tests 8/8 Rust,3/3 QML, Viewer explicit proposal; no real clipboard or pin writes. Integrated localized Viewer at 115% settings 139 visible labels zero horizontal/vertical clip, at 150% clipboard 27 labels zero clip. Full QML syntax check, 547 RU/EN labels 40 catalogs. Hardware/native UI still requires actual Kali verification.

## 0.21.0 build checkpoint
- All integrated Rust tests: 238/238 passed; backend version 0.21.0.
- All 62 staged QML files qmlformat syntax check passed; localized full Plasma Viewer at 115% and 150% rendered settings, home and AI pages with zero vertical/horizontal clipping; long dynamic labels may be elided.
- Isolated proofs: dock and tray sizing (0/1/5/12/20 tasks, 100/115/150%, vertical), compact action geometry 20/20, CPU/RAM 60/60, exact target move 13/13, calendar nonce/cancellation, AI target end-to-end mock and real synthetic export. No user windows, private files, services or accounts used. See verification/0.21.
- Localization: 593/593 RU/EN, 40 catalogs, 142–169 verified original/KDE matches per remaining language; explicit English fallbacks. Native Wayland smoke to follow on Kali.

## 0.22.0 build checkpoint
- 240/240 Rust tests; backend version 0.22.0; 64 QML format checks. Native helper built with KF6.13/Qt6.8 and protocol tested without wallet. Presence Qt6.8 module compiled, mock own-panel event tests passed. Actual physical dedicated wallet not queried.
- Immutable catalog generator: 40 .mo identical to equivalent non-versioned generator, only QML domain changed; two domains same process, SHA validation, idempotent no-overwrite and conflict rejection. Live 0.21 old domain corruption repaired by Plasma-only restart, verified actual labels.
- Visual tests: 0.21 actual Kali nested Wayland light/dark contact sheets, fixes tested isolated at 115%: readable muted/warning/error contrast, tray glyph geometry, no icon overlap, exact alignment of CPU/RAM headings and data, light/dark ComboBox popup. Final same-version localized integrated viewer and start/AI/clipboard/task screens. User desktop/private content not captured for testing.

## 0.23.0 build checkpoint
- 250/250 integrated Rust tests, 71 localized QML format checks, immutable new domain with 687 RU/EN labels and 40 MO files. Current profile remains unchanged until installation.
- Independent synthetic native tests: weather 26/26, media 4/4 plus scoped mock D-Bus actions and actual Viewer priority checks, calendar 8 markers with 3 exact mock alerts/zero duplicates, AI completion 12 Rust+4 Qt, KRunner one explicit synthetic Run, metrics 14/14 and selected per-device Viewer, symbolic contrast and group-name layout. No real user media/calendar/clipboard/index/network accessed in these tests.
- Integrated Viewer with synthetic full weather and media data: Home 213 labels, System 151 labels, zero horizontal/vertical clip, long dynamic title intentional ellipsis. Start/AI additional repeat proof in QA logs. Real hardware and actual external account interoperability remain separate.

## 0.24.0 build checkpoint
- 254/254 integrated Rust tests passed (MPRIS exact-owner actions, clipboard preview, native pager and existing modules); backend `smooth-kde-core 0.24.0`.
- 74 QML syntax checks; 774/774 native RU/EN labels, 40 immutable domain catalogs, 181 verified upstream matches (other languages explicit English fallback). Local source installer verified fresh isolated install and same-version update/backup, old domains not overwritten.
- Exact combined synthetic tests: clock/capsule/calendar priorities, screen time+GitHub (12/12 horizontal and vertical), notifications (86/86 light/dark), MPRIS native mock bus and Viewer, clipboard explicit preview, native Pager (11/11 Viewer+3/3 Rust+5/5 actual mock bus with readback, long confirmation dialog), network island (82/82 100/115/150%). No real user media, clipboard, calendar, desktop mutation or network accessed in these tests.
- Integrated synthetic Viewer caught a Fusion Dialog implicitHeight loop, fixed by explicit independent width and content height, actual long wrapped confirmation verified. Final integrated root visual QA at 115% Home (230 labels) both themes and AI (20 labels) dark, System at 150% (166 labels), all zero horizontal/vertical clip and no QML errors, except intended long dynamic song title ellipsis; dark AI checkbox contrast repaired and verified. Start/Clipboard/Task Manager were also opened in the preceding integrated render. Physical screen and devices are separate checks. No claim of literal 100% Windows parity.

## 0.25.0 build checkpoint
- 263/263 final integrated Rust, 82 QML format checks, 886/886 native RU/EN labels, 40 immutable domain catalogs, 195 verified upstream translation matches. Isolated integrated Home/Start/System at 115% had zero vertical/horizontal clipping or QML diagnostics (long mock app/song titles can elide intentionally).
- Start actual Viewer 115% light/dark, alphabet grouping/jump, hide/restore without changing search/pins, size/clamping, disabled history and opt-in native recent model; Settings combined 14/14 navigation/reset/preservation, actual local typeface; Connectivity 7 native-backend unit + 28 detail UI + 20 combined Viewer checks; no real user data/network actions.
- Trash opt-in native/fake tests, explicit confirmation and no actions during Dock settings reset; Plasma 6.7.4 lacks private QML Trash module, tested open-only fallback uses native trash:/ route, disables empty/drop with explanation. No real file mutation or OS drag claimed.
- Pager private QML module removed for actual Kali Plasma 6.7.4. Tasks.VirtualDesktopInfo + native guarded D-Bus switch, create/remove; 5/5 Rust and 9/9 real mock-bus cases, 14/14 isolated Viewer no missing module warning, real desktops untouched.
- Full-opacity system glyphs independent of installed icon theme for known system chrome symbols. Synthetic light/dark 115% full-opacity proof, 18 glyph samples minimum peak contrast 13.46:1 light / 14.57:1 dark, application logos and notification app icons unchanged. Konsole exact app-specific icon fallback, removed misleading decorative header theme icon. Actual Kali nested/installation verification is separate.

## 0.26.0 build checkpoint
- 265/265 integrated Rust tests, 88 QML syntax checks, 923/923 RU/EN native labels, 40 immutable domain catalogs, 202 verified upstream matches. Optimized backend `smooth-kde-core 0.26.0`.
- Optional grouped placement: 6 isolated native Viewer orientation/scale fixtures, each 200 math cases; max actual geometry error zero. Start/Settings/other controls preserved by strict rebase. AI modes: 21/21 targeted Rust, 7/7 Qt, actual 115% light/dark grouped/native Viewer. No real account data or network queries.
- Appearance: original default six pixel-identical PNG pairs across both themes and three scales; actual native radius-only mask refresh, 11/11 integrated functional markers, no new native binary. Shadow default off. Legacy high-contrast ComboBox binding-loop warnings observed in baseline, not introduced by Glass changes.
- Dock drag-hover fake native task model 20 assertions with verified exact identity; real OS drag and DWM Peek absent, no real file/window changes in tests.
- Actual Kali nested 0.25 baseline and new responsive equivalent: normal Calm cold first visible465ms→454ms, last changed892→594ms; warm200→242ms, settle610→403ms, fast warm183→181ms first and442→292ms settle. Animation now visually runs after first frame; full content gating and turning off blur did not improve initial latency reliably, intentionally not used. Cold native window startup remains a limitation. Final integrated UI regression further verifies open/close/reopen, no private preload.
- Final integrated localized Viewer 115% Home (230 labels), System (200), AI (20): zero horizontal/vertical clip, no QML errors, only intentional long-song ellipsis. User Calm configuration `MOTION_READY true true true 180 105`, `MOTION_CLOSED true true true`, `MOTION_REOPEN true true true true`; click/open, timer cleanup and re-open verified. Native physical session remains separate.

## 0.27.0 build checkpoint
- 271/271 integrated Rust tests, 90 QML syntax checks, 943/943 native RU/EN labels, 40 immutable domain catalogs, 203 verified original translation matches.
- Weather142/142 component/full Home actual synthetic tests at 100/115/150 and both themes; Task Manager opt-in resources/sort/filter 9/9 Rust+actual native 115%, bounded metadata scans only on explicit task page use. Native Dock actions 18 assertions, explicit per-app recent mock; actual nonempty history SDK driver absent. Portable prefs7/7 Rust+real synthetic local export/import, no new private fields. Contrast 58→0 binding loops in baseline toggle; selected text 8.429:1, normal pixel identical at all scales.
- Closing: actual Kali nested baseline cold223→335ms, warm107→240, Escape92→225. Direct native hide cold77ms/warm70ms/Escape64ms first=hidden, no lingering rectangle; even 70ms standalone fade left native tail. Final integrated root Calm open/close/reopen markers true, no horizontal/vertical clip or QML error in Home. Native notifications applet standalone tested owner false→true, actual synthetic banner and persistence; QML exact plugin ID guard passes and rejects additional widgets. Physical live user checks and adding bell are distinct; global KWin effects unchanged.

## 0.28.0 build checkpoint
- 275/275 exact integrated Rust tests on SDK rustc1.85.1, 98 QML syntax checks, 994/994 RU/EN native labels, 40 immutable domain catalogs, 212 verified original translation matches.
- Gallery: 57 synthetic checks incl Python validation and actual Viewer both themes; real native apply intentionally not exercised. Meters: five pure Qt + six actual Viewer scale/orientation cases, combined with gallery. Calendar: fifteen targeted Rust, four Qt, Viewer combined 115% with nine shared assertions; RTL and date range. Start native 100/115/150 and115 dark assertions, distinct native anchors, fallback picture. Portable Rust strict old/new and privacy tests, customized picture exported as squares.
- Integrated native raw 115% both themes: 53/53 functional assertions, 18 actual screenshot PNGs, no QML type/reference errors. Localized RU 115% six screens: 254 fully visible Text items, zero hard overflow, three intentional elides. Visual audit caught status dropdown state mismatch; fixed only StatusAppearancePane with native model reconciliation, six actual cases each EN/light and RU/dark, no unintended selection or warnings. 40 catalog bytes unchanged.

## 0.29.0 build checkpoint
- 277/277 integrated Rust tests, 101 QML syntax checks plus switcher QML, 1005/1005 RU/EN native labels, 40 immutable domain catalogs, 213 verified original matches.
- Alt+Tab34/34 actual synthetic native Viewer, wheel6/6 actual Qt input plus desktop3/3 dispatch, both full orientations; audio5/5 strict channel directional validation + existing desktop5/5. No real device changes. Typed clipboard57/57 synthetic tests both themes incl 14 full and 3 missing-module fallback; no native user history read or real clipboard copy.
- Final combined localized 115% native Viewer, both themes, 26/26 assertions and six screenshots reviewed, no hard text clip or QML error. EN runtime confirmed; RU labels fully generated, but this test session used English and did not verify Russian runtime for new clipboard strings.
