#!/bin/sh
set -eu
echo "Сначала удалите тестовую панель (или её виджет) в режиме редактирования Plasma; старая панель сохранена."
printf '%s' "Убрать установленную оболочку и шаблон с сохранением резервной копии? [y/N] "
read -r answer
case "$answer" in y|Y|yes) ;; *) exit 0;; esac
data="${XDG_DATA_HOME:-$HOME/.local/share}"
backup="$data/smooth-plasma-backups/uninstall-$(date +%Y%m%d-%H%M%S)-$$"
mkdir -p "$backup"
dest="$data/plasma/plasmoids/online.zombold.smoothshell"
if test -e "$dest"; then
  test -d "$dest" && test ! -L "$dest" && grep -Eq '"Id"[[:space:]]*:[[:space:]]*"online.zombold.smoothshell"' "$dest/metadata.json" || exit 1
  mv "$dest" "$backup/shell"
fi
template="$data/plasma/layout-templates/online.zombold.smoothshell.panel"
if test -d "$template" && test ! -L "$template"; then mv "$template" "$backup/template"; fi
echo "Резерв: $backup"
echo "Если выбран Smooth Glass, верните предыдущий Alt+Tab в системных настройках. Пакет переключателя удаляется отдельно."
