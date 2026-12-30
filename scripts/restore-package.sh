#!/bin/sh
# Explicit rollback of a single prior package version; does not restore/replace the desktop.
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
test "$#" -eq 1 || { smooth_say "Specify a backup path from smooth-plasma-backups." "Укажите путь резервной копии из smooth-plasma-backups." >&2; exit 1; }
data="${XDG_DATA_HOME:-$HOME/.local/share}"
src="$(realpath -e "$1")"
root="$(realpath -e "$data/smooth-plasma-backups")"
case "$src" in "$root"/shell-*) id=online.zombold.smoothshell;dest="$data/plasma/plasmoids/$id";; "$root"/switcher-*) id=online.zombold.smoothswitcher;dest="$data/kwin/tabbox/$id";; *) smooth_say "Unknown backup." "Неизвестный резерв." >&2; exit 1;; esac
test -d "$src" && test ! -L "$src" && grep -F "$id" "$src/metadata.json" >/dev/null
mkdir -p "$(dirname "$dest")"
if test -e "$dest"; then
  test -d "$dest" && test ! -L "$dest" || exit 1
  mv "$dest" "$root/rolled-back-$(date +%Y%m%d-%H%M%S)-$$"
fi
cp -a "$src" "$dest"
smooth_say "Restored only package $id. Existing panels and kwinrc are unchanged." "Восстановлен только пакет $id. Текущие панели и kwinrc не менялись."
