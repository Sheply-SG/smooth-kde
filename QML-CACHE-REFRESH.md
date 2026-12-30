# Smooth Shell upgrades and Qt's disk cache

The deterministic plasmoid archive intentionally uses fixed ZIP entry timestamps. Some package extraction paths preserve them. Replacing QML/JS at an unchanged installed path with the same timestamp may allow Qt to reuse stale compiled code even after restarting Plasma.

For **0.32.7 or a newer release carrying this helper**, after successfully upgrading with kpackagetool6 and before restarting plasmashell:
```sh
python3 "${XDG_DATA_HOME:-$HOME/.local/share}/plasma/plasmoids/online.zombold.smoothshell/contents/tools/refresh-qml-timestamps.py"
```

Source installs through scripts/install-user.sh refresh the private staged package before replacement. The managed/local update writer creates fresh files with new timestamps and does not restore archive timestamps; its deterministic release format remains unchanged.

The helper validates the Smooth Shell package ID, owner and ordinary source files and changes only the modification timestamp of its own contents/ui/*.qml and *.js (recursive), preserving access timestamps and file content. It does not remove any cache, modify other applets, settings, KWin, native modules or restart the session. Save panel settings and restart only plasmashell as usual. Package backup remains the normal rollback path.

The previously published 0.32.6 release remains unchanged.
