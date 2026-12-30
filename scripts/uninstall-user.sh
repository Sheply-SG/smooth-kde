#!/bin/sh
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
smooth_say "First remove the test panel (or its widget) in Plasma edit mode; the old panel was preserved." "Сначала удалите тестовую панель (или её виджет) в режиме редактирования Plasma; старая панель сохранена."
smooth_message "Remove the installed shell and template, keeping a backup? [y/N] " "Убрать установленную оболочку и шаблон с сохранением резервной копии? [y/N] "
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
smooth_say "Backup: $backup" "Резерв: $backup"
smooth_say "If Smooth Glass is selected, restore your previous Alt+Tab theme in System Settings. The switcher package is removed separately." "Если выбран Smooth Glass, верните предыдущий Alt+Tab в системных настройках. Пакет переключателя удаляется отдельно."
