#!/bin/sh
# Native user-local KPackage layout also works on KDE installations without kpackagetool6.
# No sudo, no network, no modification of existing panels, kwinrc or applet configs.
set -eu
cd "$(dirname "$0")/.."
test -x dist/smooth-kde-core || { echo "Выполните scripts/build.sh." >&2; exit 1; }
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
sh scripts/install_smooth_i18n.sh "$stage/i18n"
if test -e "$dest" || test -L "$dest"; then
    test -d "$dest" && test ! -L "$dest" && grep -Eq '"Id"[[:space:]]*:[[:space:]]*"online.zombold.smoothshell"' "$dest/metadata.json" || { echo "Путь занят другим пакетом. Отмена." >&2; exit 1; }
    backup="$data/smooth-plasma-backups/shell-$(date +%Y%m%d-%H%M%S)-$$"
    mv "$dest" "$backup"
fi
if ! mv "$stage/shell" "$dest"; then
    test -z "$backup" || mv "$backup" "$dest"
    exit 1
fi
cleanup
stage=""
test -z "$backup" || echo "Предыдущая версия сохранена: $backup"
mkdir -p "$data/plasma/layout-templates"
target="$data/plasma/layout-templates/online.zombold.smoothshell.panel"
if test -e "$target"; then
    echo "Шаблон уже существует; оставлен без изменений: $target"
else
    cp -a shell-layout "$target"
fi
if command -v kbuildsycoca6 >/dev/null; then kbuildsycoca6 --noincremental >/dev/null 2>&1 || true; fi
echo "Готово: режим редактирования → Добавить панель → Smooth Shell — единая панель."
echo "Alt+Tab отдельно: ./switcher/install-local.sh, затем выбрать Smooth Glass в настройках KWin."
echo "Предыдущие панели и переключатель окон не заменялись. При обновлении пакета с native QML-модулями сохраните настройки панели и штатно перезапустите только plasmashell (не весь ПК)."
