# Smooth KDE 0.32.3

Public source release following 0.29.1, with fixes from the independently tested 0.32.2 development line. This public version uses its own immutable translation domain, independently authored translation replacements and neutral AI-provider initials. It is not byte-identical with 0.32.2.

## Highlights
- Corrected the Wayland preview lifecycle: the compositor stream starts before its first frame, and the fallback icon remains until a genuine frame is available. Minimized windows can be previewed without restoring them when KWin supplies a frame. Unavailable or capture-protected windows retain a fallback, and closing the preview releases the stream.
- Standard arrow cursor over the panel; dedicated grab cursor remains for actual dragging and edit mode. Removed the extra native popup frame and repeated title for a single-window preview; grouped windows retain their individual captions.
- Responsive Home controls, centered media icons and clearer lyrics layout. Enhanced dock/window interactions, native monitor movement, fractional output geometry, keyboard navigation and touch interactions.
- 40 fully populated app-interface catalogs and six localized switcher strings. Bengali and Korean fonts are included locally in both standalone packages without changing system fonts.
- Additional native desktop and clipboard integrations, explicit protected notification code copying, and improved preferences portability. Optional features depend on local native support.
- Performance work reduces unnecessary polling and avoids synchronous work on panel opening.

## Installation
Download the source archive, verify SHA256SUMS, and build using the source instructions in INSTALL.md. If using the optional prebuilt core-only Linux x86-64 bundle, check the stated glibc requirement and then run the same user-local installer; optional native modules are built against your own Qt/KF6 versions. Keep the existing panel until the new one is tested. Smooth does not automatically change system-wide fonts, themes or KWin settings.

## Verification
- 282 Rust unit tests, 39 synthetic Python tests, 106 application QML files parsed.
- 42,040 app translation values and 240 switcher entries exactly verified, 40 languages, no English fallback for missing labels and no frozen KDE catalog excerpts.
- Five freshly built native modules/helper verified with Qt 6.8.2/KF6 6.13.0 and isolated smoke tests. Native build is optional; ABI support varies with distribution.
- Public source isolated installer, reinstallation backup, uninstall and switcher installation tested. Native Plasma Viewer opened settings, update section and Home with a fully synthetic backend.
- Under exact native private development fixtures, a pre-minimized synthetic painted window produced a real preview frame without restoring the window; closing released capture. Cursor/frame corrections tested on seven synthetic island hits and both themes, with duplicate single title removed. The public release contains these verified source corrections; physical user monitors and every compositor/application combination are not certified.

## License and credits
GPL-3.0-only with original Smooth/KDE provenance and OFL font notices. Source archive contains corresponding source. Optional integrations remain user-controlled; never distribute private screenshots, account data or historical clipboard data.

----

# Smooth KDE 0.32.3

Публичный релиз после 0.29.1 с исправлениями ветки разработки 0.32.2. У публичной версии отдельный неизменяемый каталог переводов, проверенные исходники, самостоятельно подготовленные переводы и нейтральные инициалы AI-сервисов.

- Исправлен предпросмотр Wayland: поток запускается до первого кадра. Свёрнутые окна показываются без восстановления, если KWin отдаёт кадр; при недоступности остаётся заглушка. После закрытия превью поток отключается.
- Обычный курсор-стрелка над панелью. Специальный курсор остаётся при перетаскивании и редактировании. Убраны лишняя рамка и повтор заголовка одиночного окна; у группы названия окон сохраняются.
- Улучшения адаптивной домашней панели, управления музыкой, окнами, мониторами и Alt+Tab.
- 40 полностью заполненных языковых каталогов интерфейса и шесть локализованных строк переключателя. Локальные шрифты бенгальского и корейского не меняют системные шрифты.
- Дополнительные нативные инструменты, защищённое копирование по явному действию, переносимость настроек и оптимизация фонового опроса.

Установка: скачать архив, проверить SHA256SUMS, собрать по инструкции INSTALL.md. Дополнительный готовый Rust-бэкенд для Linux x86-64 требует указанной версии glibc; нативные Qt/KF6-модули собираются локально. Сохраните прежнюю панель до проверки новой.

Проверены 282 Rust-теста, 39 синтетических Python-тестов, 106 QML-файлов, 42 040 значений интерфейса и 240 строк переключателя, установка/переустановка/удаление в изолированных каталогах и нативный Viewer с синтетическими данными. Физические мониторы, все дистрибутивы и все приложения не сертифицированы. GPLv3 с сохранением авторства и лицензий OFL.
