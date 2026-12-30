#!/bin/sh
# User-local package only; preserve existing selected KWin switcher and prior package.
set -eu
id=online.zombold.smoothswitcher
src=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)/$id
data=${XDG_DATA_HOME:-"$HOME/.local/share"}
dst="$data/kwin/tabbox/$id"
# Exact constrained theme-only options. A regular upgrade preserves valid choices.
placement=""; gap=""; selection=""
usage() { printf '%s\n' 'Usage: install-local.sh [--placement middle|top|bottom|left|right] [--gap 8..160] [--selection click|hover]' 'The native KDE Task Switcher controls same-screen filtering.'; }
valid_placement() { case "$1" in middle|top|bottom|left|right) return 0;; *) return 1;; esac; }
valid_selection() { case "$1" in click|hover) return 0;; *) return 1;; esac; }
valid_gap() { case "$1" in ''|*[!0-9]*|0[0-9]*|????*) return 1;; esac; test "$1" -ge 8 && test "$1" -le 160; }
while test "$#" -gt 0; do
    case "$1" in
        --help) usage; exit 0;;
        --placement|--gap|--selection)
            test "$#" -ge 2 || { usage >&2; exit 2; }
            case "$1" in --placement) valid_placement "$2" || { usage >&2; exit 2; }; placement="$2";;
                --gap) valid_gap "$2" || { usage >&2; exit 2; }; gap="$2";;
                --selection) valid_selection "$2" || { usage >&2; exit 2; }; selection="$2";; esac
            shift 2;;
        *) usage >&2; exit 2;;
    esac
done
# Never execute or source previous package content. Read only the three bounded generated literals.
previous="$dst/contents/ui/SwitcherPreferences.js"
if test -d "$dst" && test ! -L "$dst" && test -f "$dst/metadata.json" && test ! -L "$dst/metadata.json" && grep -Eq '"Id"[[:space:]]*:[[:space:]]*"online.zombold.smoothswitcher"' "$dst/metadata.json" && test ! -L "$dst/contents" && test ! -L "$dst/contents/ui" && test -f "$previous" && test ! -L "$previous" && test "$(wc -c < "$previous")" -le 512; then
    old_placement=$(sed -n 's/^var placement = "\([a-z]*\)"$/\1/p' "$previous")
    old_gap=$(sed -n 's/^var gap = \([0-9]*\)$/\1/p' "$previous")
    old_selection=$(sed -n 's/^var selection = "\([a-z]*\)"$/\1/p' "$previous")
    if test -z "$placement" && valid_placement "$old_placement"; then placement="$old_placement"; fi
    if test -z "$gap" && valid_gap "$old_gap"; then gap="$old_gap"; fi
    if test -z "$selection" && valid_selection "$old_selection"; then selection="$old_selection"; fi
fi
placement=${placement:-middle}; gap=${gap:-76}; selection=${selection:-click}
mkdir -p "$(dirname "$dst")" "$data/smooth-plasma-backups"
stage="$(mktemp -d "$(dirname "$dst")/.smooth-switcher.XXXXXX")"
backup=""
trap 'test -z "$stage" || rm -rf -- "$stage"' EXIT HUP INT TERM
cp -a "$src/." "$stage/"
# Full source checkout: construct the immutable switcher locale assets locally.
# A release bundle already includes the generated assets; no system/KWin edits.
if [ ! -f "$stage/contents/ui/SwitcherLanguage.js" ]; then
    project=$(CDPATH= cd -- "$(dirname "$src")/.." && pwd)
    test -f "$project/Cargo.toml" && test -f "$project/scripts/generate_smooth_i18n.py" || { echo "Missing generated switcher translations. Use the complete release bundle or source checkout." >&2; exit 1; }
    temp=$(mktemp -d "$stage/.switcher-i18n.XXXXXX")
    python3 "$project/scripts/generate_smooth_i18n.py" --project "$project" --output "$temp/generated" >/dev/null
    python3 - "$temp/generated" "$stage" <<'PYINNER'
import hashlib,json,pathlib,shutil,sys
g,stage=map(pathlib.Path,sys.argv[1:])
manifest=json.loads((g/"switcher-manifest.json").read_text())
prefix="switcher/online.zombold.smoothswitcher/contents/ui/"
paths={prefix+"main.qml",prefix+"SwitcherLanguage.js"}
assert manifest["format"]==1 and manifest["labels"]==6 and manifest["locales"]==40 and set(manifest["assets"])==paths
assert hashlib.sha256((stage/"contents/ui/main.qml").read_bytes()).hexdigest()==manifest["source_sha256"]
for name in paths:
    p=g/"switcher-source"/name
    assert not p.is_symlink() and hashlib.sha256(p.read_bytes()).hexdigest()==manifest["assets"][name]
for name in paths:shutil.copy2(g/"switcher-source"/name,stage/"contents/ui"/pathlib.Path(name).name)
PYINNER
    rm -rf -- "$temp"
fi
printf '// SPDX-License-Identifier: GPL-3.0-or-later\n.pragma library\nvar placement = "%s"\nvar gap = %s\nvar selection = "%s"\n' "$placement" "$gap" "$selection" > "$stage/contents/ui/SwitcherPreferences.js"
if [ -e "$dst" ] || [ -L "$dst" ]; then
    test -d "$dst" && test ! -L "$dst" && test -f "$dst/metadata.json" && test ! -L "$dst/metadata.json" && grep -Eq '"Id"[[:space:]]*:[[:space:]]*"online.zombold.smoothswitcher"' "$dst/metadata.json" || { echo "Existing path belongs to a different package; abort." >&2; exit 1; }
    backup="$data/smooth-plasma-backups/switcher-$(date +%Y%m%d-%H%M%S)-$$"
    mv "$dst" "$backup"
fi
if ! mv "$stage" "$dst"; then test -z "$backup" || mv "$backup" "$dst"; exit 1; fi
stage=""
test -z "$backup" || printf 'Previous package saved: %s\n' "$backup"
printf 'Installed %s. Select Smooth Glass in System Settings → Window Management → Task Switcher.\n' "$dst"
printf 'Smooth-only layout: %s, gap %s, selection %s. Re-select the layout in native KDE Settings if KWin cached the previous package.\n' "$placement" "$gap" "$selection"
