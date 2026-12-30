# Explicit local stable Smooth update
No network, no automatic package installation, no shell restart, no layout/desktop config writes.
The installer targets only user-local `$XDG_DATA_HOME/plasma/plasmoids/online.zombold.smoothshell` (default ~/.local/share).
The test bundle uses the same ID; this adapter therefore refuses *any* apply/rollback when that ID occurs in the current Plasma applet config, and requires an explicit `--confirm-stable-inactive` operator acknowledgement. It does not attempt to distinguish test and stable panels.
Existing stable package required; no fresh install. Only versions newer than installed package can be applied. Rollback operates only on a generated backup token.

## Build and verification workflow
1. Place an explicitly approved local stable `Smooth-Shell-X.Y.Z.plasmoid` in a dedicated absolute non-symlink release directory. Do not mix with test builds.
2. Generate manifest from the completed stable artifact:
   `python3 scripts/local-update.py manifest /absolute/release X.Y.Z > /absolute/release/release.json`
   Manifest generator writes only stdout. Manifest `schema:smooth-kde-release-v1`, `channel:stable`, `id:online.zombold.smoothshell`, `version`, `package`, `size`, `sha256`.
   SHA-256 confirms package bytes match manifest; it does NOT authenticate publisher or release channel. Both must come from a trusted source you selected. Do not label test artifacts stable.
3. Read-only check:
   `python3 scripts/local-update.py check /absolute/release`
   output `{available,installed_version,release_version,update_available,checksum_verified,authenticity:"not_verified",channel:"stable",installable_now:false,manual_action_required:true}`.
   Absent/invalid files or incompatible environment give available:false + reason, never auto-install.
4. Only when specifically choosing to install an approved update: remove affected applet from active panel, verify the stable installation is not an active test package, exit edit mode and save config. Run explicitly:
   `python3 scripts/local-update.py apply /absolute/release --confirm-stable-inactive`
   Output contains the new version and generated backup token, not personal paths. Atomically exchange stable destination and staging via Linux renameat2(RENAME_EXCHANGE); no unsafe fallback. Old version moves into same-filesystem smooth-plasma-backups. Existing applet config and active shell untouched. No sudo.
5. Rollback under the same explicit inactive condition:
   `python3 scripts/local-update.py rollback shell-local-<timestamp>-<hex> --confirm-stable-inactive`
   Atomic exchange with this backup, preserving currently installed version in the backup slot. No arbitrary path input, no deletion. If backup exchange or filesystem cannot support it, operation refuses.
   If a process crashes in the tiny window after exchange before the backup rename, the previous tree remains in applet-root .smooth-stage-*; do not remove blindly. This is atomic pathname exchange, not a fully durable/power-loss-proof transaction.

## Optional read-only notification
Config file `$XDG_CONFIG_HOME/smooth-plasma/update.json`:
```json
{"enabled":true,"release_dir":"/absolute/local/stable/releases"}
```
QML or backend may call `python3 /trusted/installed/local-update.py check-config` on demand or slow polling, e.g. 10–30 minutes. Use only a fixed trusted script path (include script as a package resource if desired). Missing/disabled config yields unavailable. Display update candidate, installed/release versions, and explicit local-only checksum label; no click-driven auto-apply from QML. Show manual command only after user decides to update. This avoids changing an active test panel. Do not emit repeated notifications after the same candidate was observed.

ZIP validation before any write: fixed manifest and package basename, metadata ID/version/KPackageStructure and required QML/ELF files, regular files/dirs only, no symlinks/FIFOs/absolute/dot/double/backslash paths, duplicate names or file/dir collisions, encrypted or unsupported compression rejected, entry and aggregate size/ratio bounds and CRC. Verified bytes retained in memory then written with controlled modes, never run during validation.
No signature trust claim, archive payload still executable code; only use approved builds. Python 3 and Linux renameat2 required; update refuses unsupported filesystems. Verification/check can run without renameat2.
