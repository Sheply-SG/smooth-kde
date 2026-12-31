# Smooth KDE 0.32.10 — Plasma preview compatibility hotfix

- Fixed applet startup on Plasma builds that do not export the legacy X11 `PlasmaCore.WindowThumbnail` type. The optional X11 component now loads only when requested. Its absence cannot prevent the task dock or panel from compiling; the card retains its existing icon, title and actions.
- Retained legacy X11 thumbnails when supported, unchanged Wayland PipeWire preview logic and capture policy, and the previous 0.32.9 notification, battery and KWin behavior. No unrelated feature changes.
- Exact tests: reproduced the old compile failure when the native type was absent, verified the new fallback and supported binding path under Qt6.8.2/Plasma6.3 SDK, 78 Qt tests in isolated synthetic fixtures, 41 Python tests, 115 QML files parsed, all 42,600 app and 240 switcher catalog values unchanged. The portable prebuilt package uses the same prior generic Qt6.8/KF6.13 native module binaries. This is not a guarantee of other missing required Plasma modules or of all distributions.
- For direct KPackage upgrade, use the scoped QML timestamp refresh helper described in INSTALL.md before restarting only plasmashell. No shared cache deletion.

---

# Smooth KDE 0.32.9

Public source release combining the independently tested grouped preview correction and optional notification banners with the earlier feature set. This public version uses its own immutable translation domain, independently authored translation replacements and neutral AI-provider initials. It is not byte-identical with 0.32.2.

## Highlights
- Smooth notification countdown follows the wall-clock deadline continuously when motion is enabled, with exact reset on new banner and no lingering strip on close. Reduced-motion mode retains sampled updates.
- Optional separate standard KWin script and matching native receiver for fullscreen evidence. Both default disabled; explicit manual install and user activation only. Native fullscreen, lock/DND, app permission and native notification restrictions remain mandatory. Unknown/stale signal suppresses; only aggregate state and ephemeral nonce are exchanged, never window content or identity. Tested in isolated native Wayland and confirmed by the user on their private setup.
- Maintenance fix for deterministic package timestamps: source installer refreshes only staged Smooth QML/JS mtimes. Direct KPackage upgrades can run the included scoped refresh helper before restarting plasmashell. Native isolated regression reproduced stale OLD→OLD and verified refreshed NEW. No shared cache deletion; 0.32.6 release is unchanged.
- Battery icon and percentage appear in clock/calendar only when supported battery telemetry exists. Respects percentage display preferences and available panel space; device without battery gets no empty indicator.
- Stricter native fullscreen proof for optional notification banners. Unknown/untracked focus and possible fullscreen conflicts suppress instead of guessing; native history is retained.
- Fixed native Wayland banner focus: the optional notification popup no longer takes focus and trips its own fullscreen safeguard. Isolated synthetic Wayland tests of the preceding focus correction confirmed three banners, default action, independent dismissal and native-permission revocation. The stricter guard adds positive evidence requirements.
- Fixed grouped Dolphin window previews: both native streams can load independently, including a minimized child; closing the group releases capture.
- Optional independent notification banners, off by default. Per-app explicit consent; text hidden unless specifically allowed, fail closed for unknown lock/fullscreen state. Whole-card default action or history and separate dismiss. See NOTIFICATION-BANNERS.md.
- Corrected the Wayland preview lifecycle: the compositor stream starts before its first frame, and the fallback icon remains until a genuine frame is available. Minimized windows can be previewed without restoring them when KWin supplies a frame. Unavailable or capture-protected windows retain a fallback, and closing the preview releases the stream.
- Standard arrow cursor over the panel; dedicated grab cursor remains for actual dragging and edit mode. Removed the extra native popup frame and repeated title for a single-window preview; grouped windows retain their individual captions.
- Responsive Home controls, centered media icons and clearer lyrics layout. Enhanced dock/window interactions, native monitor movement, fractional output geometry, keyboard navigation and touch interactions.
- 40 fully populated app-interface catalogs and six localized switcher strings. Bengali and Korean fonts are included locally in both standalone packages without changing system fonts.
- Additional native desktop and clipboard integrations, explicit protected notification code copying, and improved preferences portability. Optional features depend on local native support.
- Performance work reduces unnecessary polling and avoids synchronous work on panel opening.

## Installation
Download the source archive, verify SHA256SUMS, and build using the source instructions in INSTALL.md. The full prebuilt Linux x86-64 bundle requires glibc ≥2.39 and the matching Qt 6.8/KF6 6.13 ABI. A core-only archive or local build is available for other supported ABI combinations. Keep the existing panel until the new one is tested. Smooth does not automatically change system-wide fonts, themes or KWin settings.

## Verification
- 282 Rust unit tests, 44 synthetic Python tests, 114 application QML files parsed.
- 42,600 app translation values and 240 switcher entries exactly verified, 40 languages, no English fallback for missing labels and no frozen KDE catalog excerpts.
- Five native modules/helper built from byte-identical public native source verified with Qt 6.8.2/KF6 6.13.0 and isolated smoke tests. Native build is optional; ABI support varies with distribution.
- The preceding public installer, reinstallation backup, uninstall and switcher installation were tested in isolated directories. The new banner logic passed nine Qt tests, with synthetic native default action, independent dismissal and suppression tests on the corresponding development UI.
- Under exact native private development fixtures, a pre-minimized synthetic painted window produced a real preview frame without restoring the window; closing released capture. Cursor/frame corrections tested on seven synthetic island hits and both themes, with duplicate single title removed. The public release contains these verified source corrections; physical user monitors and every compositor/application combination are not certified. On Wayland, non-focusable banners may require native notification history for keyboard access.

## License and credits
GPL-3.0-only with original Smooth/KDE provenance and OFL font notices. Source archive contains corresponding source. Optional integrations remain user-controlled; never distribute private screenshots, account data or historical clipboard data.

----

# Smooth KDE 0.32.9

Публичный релиз с исправленным предпросмотром групп окон и отдельными баннерами. У публичной версии отдельный неизменяемый каталог переводов, проверенные исходники, самостоятельно подготовленные переводы и нейтральные инициалы AI-сервисов.

- Плавная полоса времени уведомления при включённой анимации. При отключённом движении обновляется обычными шагами; новый баннер сбрасывает таймер.
- Дополнительный скрипт KWin обеспечивает надёжный сигнал полноэкранного режима по явному согласию. По умолчанию скрипт и переключатель выключены; при недоступности сигнала остаются обычные уведомления KDE.
- Исправлено обновление: метки времени QML/JS обновляются только внутри Smooth, чтобы Qt не загружал старый код из кэша. Для прямого обновления KPackage предусмотрена команда из QML-CACHE-REFRESH.md.
- Заряд батареи рядом с часами и в календаре появляется только при доступных показаниях, без пустого значка на настольном ПК.
- Отдельные баннеры проверяют в том числе скрытые из панели задачи. Неизвестный статус или возможный полноэкранный конфликт подавляют баннер, история KDE сохраняется.
- Исправлен захват фокуса баннера Wayland: баннер не блокирует сам себя, прежние проверки безопасности сохранены. На нативных синтетических уведомлениях проверены показ, действие, закрытие и отзыв разрешения.
- Исправлен предпросмотр группы окон Dolphin: оба потока работают независимо.
- Дополнительные баннеры уведомлений выключены по умолчанию, разрешаются отдельно для каждого приложения. Текст скрыт до явного разрешения; неизвестные состояния блокировки и полноэкранного режима подавляют баннер.
- Исправлен предпросмотр Wayland: поток запускается до первого кадра. Свёрнутые окна показываются без восстановления, если KWin отдаёт кадр; при недоступности остаётся заглушка. После закрытия превью поток отключается.
- Обычный курсор-стрелка над панелью. Специальный курсор остаётся при перетаскивании и редактировании. Убраны лишняя рамка и повтор заголовка одиночного окна; у группы названия окон сохраняются.
- Улучшения адаптивной домашней панели, управления музыкой, окнами, мониторами и Alt+Tab.
- 40 полностью заполненных языковых каталогов интерфейса и шесть локализованных строк переключателя. Локальные шрифты бенгальского и корейского не меняют системные шрифты.
- Дополнительные нативные инструменты, защищённое копирование по явному действию, переносимость настроек и оптимизация фонового опроса.

Установка: скачать архив, проверить SHA256SUMS, собрать по инструкции INSTALL.md. Дополнительный готовый Rust-бэкенд для Linux x86-64 требует указанной версии glibc; нативные Qt/KF6-модули собираются локально. Сохраните прежнюю панель до проверки новой.

Проверены 282 Rust-теста, 44 синтетических Python-теста, 114 QML-файлов, 42 600 значений интерфейса и 240 строк переключателя, девять Qt-тестов баннеров, нативные тесты на синтетических данных и установка предыдущей версии в изолированных каталогах. Физические мониторы, все дистрибутивы и все приложения не сертифицированы. GPLv3 с сохранением авторства и лицензий OFL.
