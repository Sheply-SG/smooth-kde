#!/bin/sh
# Explicit rollback of a single prior package version; does not restore/replace the desktop.
set -eu
test "$#" -eq 1 || { echo "Укажи путь резервной копии из smooth-plasma-backups." >&2; exit 1; }
data="${XDG_DATA_HOME:-$HOME/.local/share}"
src="$(realpath -e "$1")"
root="$(realpath -e "$data/smooth-plasma-backups")"
case "$src" in "$root"/shell-*) id=online.zombold.smoothshell;dest="$data/plasma/plasmoids/$id";; "$root"/switcher-*) id=online.zombold.smoothswitcher;dest="$data/kwin/tabbox/$id";; *) echo "Неизвестный резерв." >&2; exit 1;; esac
test -d "$src" && test ! -L "$src" && grep -F "$id" "$src/metadata.json" >/dev/null
mkdir -p "$(dirname "$dest")"
if test -e "$dest"; then
  test -d "$dest" && test ! -L "$dest" || exit 1
  mv "$dest" "$root/rolled-back-$(date +%Y%m%d-%H%M%S)-$$"
fi
cp -a "$src" "$dest"
echo "Восстановлен только пакет $id. Текущие панели и kwinrc не менялись."
