#!/bin/sh
# Native user-local KPackage layout also works on KDE installations without kpackagetool6.
# No sudo, no network, no modification of existing panels, kwinrc or applet configs.
set -eu
# Localized installer text before KDE catalogs exist. English is the fallback.
# LC_ALL > LC_MESSAGES > LANG; GNU LANGUAGE preferences apply outside C/POSIX.
smooth_locale=${LC_ALL:-${LC_MESSAGES:-${LANG:-C}}}
smooth_ru=false
case "$smooth_locale" in
    C|C.*|POSIX) ;;
    *)
        smooth_languages=${LANGUAGE:-$smooth_locale}
        while test -n "$smooth_languages"; do
            smooth_language=${smooth_languages%%:*}
            case "$smooth_language" in
                ru|ru_*|ru-*|ru.*|ru@*) smooth_ru=true; break;;
                en|en_*|en-*|en.*|en@*|C|C.*|POSIX) break;;
            esac
            case "$smooth_languages" in
                *:*) smooth_languages=${smooth_languages#*:};;
                *) break;;
            esac
        done;;
esac
smooth_message() {
    if "$smooth_ru"; then printf '%s' "$2"; else printf '%s' "$1"; fi
}
smooth_say() { smooth_message "$1" "$2"; printf '\n'; }
cd "$(dirname "$0")/.."
test -x dist/smooth-kde-core || { smooth_say "Run scripts/build.sh first." "Выполните scripts/build.sh." >&2; exit 1; }
dist/smooth-kde-core --version
data="${XDG_DATA_HOME:-$HOME/.local/share}"
id=online.zombold.smoothshell
root="$data/plasma/plasmoids"
dest="$root/$id"
mkdir -p "$root" "$data/smooth-plasma-backups"
stage="$(mktemp -d "$root/.smooth-stage.XXXXXX")"
backup=""
cleanup(){ test -z "$stage" || rm -rf -- "$stage"; }
trap cleanup EXIT HUP INT TERM
# Stage translated sources and validate catalog payload before replacing a live package.
cp -a shell plasmoid "$stage/"
python3 scripts/generate_smooth_i18n.py --project "$PWD" --output "$stage/i18n" >/dev/null
python3 scripts/merge_smooth_i18n.py --generated "$stage/i18n" --package-stage "$stage"
mkdir -p "$stage/shell/contents/bin"
install -m 755 dist/smooth-kde-core "$stage/shell/contents/bin/smooth-kde-core"
if test -x dist/smooth-kwallet-helper; then install -m 755 dist/smooth-kwallet-helper "$stage/shell/contents/bin/smooth-kwallet-helper"; fi
test -f "$stage/shell/metadata.json"
# Source archives may preserve old mtimes. Invalidate only staged Smooth QML/JS.
python3 scripts/refresh-qml-timestamps.py --staged-package "$stage/shell"
sh scripts/install_smooth_i18n.sh "$stage/i18n"
if test -e "$dest" || test -L "$dest"; then
    test -d "$dest" && test ! -L "$dest" && grep -Eq '"Id"[[:space:]]*:[[:space:]]*"online.zombold.smoothshell"' "$dest/metadata.json" || { smooth_say "The path belongs to another package. Aborting." "Путь занят другим пакетом. Отмена." >&2; exit 1; }
    backup="$data/smooth-plasma-backups/shell-$(date +%Y%m%d-%H%M%S)-$$"
    mv "$dest" "$backup"
fi
if ! mv "$stage/shell" "$dest"; then
    test -z "$backup" || mv "$backup" "$dest"
    exit 1
fi
cleanup
stage=""
test -z "$backup" || smooth_say "Previous version saved: $backup" "Предыдущая версия сохранена: $backup"
mkdir -p "$data/plasma/layout-templates"
target="$data/plasma/layout-templates/online.zombold.smoothshell.panel"
if test -e "$target"; then
    smooth_say "The layout template already exists and was left unchanged: $target" "Шаблон уже существует; оставлен без изменений: $target"
else
    cp -a shell-layout "$target"
fi
if command -v kbuildsycoca6 >/dev/null; then kbuildsycoca6 --noincremental >/dev/null 2>&1 || true; fi
smooth_say "Done: edit mode → Add Panel → Smooth Shell." "Готово: режим редактирования → Добавить панель → Smooth Shell — единая панель."
smooth_say "Optional Alt+Tab: run ./switcher/install-local.sh, then select Smooth Glass in KWin settings." "Alt+Tab отдельно: ./switcher/install-local.sh, затем выбрать Smooth Glass в настройках KWin."
smooth_say "Existing panels and task switcher were not replaced. When upgrading native QML modules, save panel settings and restart only plasmashell normally (not the whole computer)." "Предыдущие панели и переключатель окон не заменялись. При обновлении пакета с native QML-модулями сохраните настройки панели и штатно перезапустите только plasmashell (не весь ПК)."
