# Optional pinned-key remote release preparation

This adapter is disabled by default. It neither contacts an update service nor installs a package unless the corresponding explicit operation is invoked. No upstream Windows executables: only Smooth KDE's fixed stable applet ID and Linux archive format accepted. Existing local manifest/check/apply/rollback behavior is preserved.

## Explicit configuration
In existing user-local `$XDG_CONFIG_HOME/smooth-plasma/update.json` (default ~/.config):
```json
{
  "remote_enabled": true,
  "remote_manifest_url": "https://updates.example.invalid/stable/release.json",
  "pinned_ed25519_public_key": "<exactly 64 lowercase hex characters, raw 32-byte Ed25519 public key>"
}
```
The user must select and trust the actual host and obtain the public key fingerprint/key independently from the publisher. Example.invalid is illustrative, not a configured service. This does not change local `enabled`/`release_dir` behavior. No public key is obtained from the server, no credential is accepted. URL must be direct HTTPS, ASCII DNS hostname or canonical IPv4, optional numeric port, ordinary path ending in release.json, no query/fragment/userinfo/percent escapes/dot segments. Redirects (including same-origin redirects) are refused. TLS must validate using system CA certificates. No proxy/curlrc/netrc/cookies/credential environment inherited. No internet calls during implementation or tests.

## Signed release format
On the trusted release origin provide exactly these sibling resources:
- release.json (≤64 KiB), exact bytes signed
- release.json.sig (exactly 64 raw detached Ed25519 signature bytes)
- Smooth-Shell-X.Y.Z.plasmoid (declared size ≤64 MiB)

Manifest is the existing local format. It can be generated with the existing `manifest /absolute/release X.Y.Z` command, then signed independently by the publisher. The adapter does not generate, read or store private signing keys.
```json
{"schema":"smooth-kde-release-v1","channel":"stable","id":"online.zombold.smoothshell","version":"1.2.3","package":"Smooth-Shell-1.2.3.plasmoid","size":12345,"sha256":"<64 lowercase hex of archive SHA-256>"}
```
Only these exact fields accepted for a signed manifest. Package URL is derived from validated manifest URL directory + validated fixed basename, never supplied by manifest. The signature authenticates exact manifest bytes against the pinned key, not arbitrary publisher identity or code safety. No signature timestamp or expiry/revocation protocol; old signed releases may be replayed, but download/apply refuses versions not newer than the existing package. Key changes require explicit new trusted config. Do not mix test and stable artifacts.

## Commands
- `python3 scripts/local-update.py check-remote-config`: opt-in, fetches only manifest and detached signature. Signature and manifest verified; reports release and installed versions, release_sha256, package_size, update_available, signature_verified:true, checksum_verified:false, package_downloaded:false, authenticity:"pinned_ed25519_key". No inbox or applet changes. Missing/disabled config gives available:false.
- `python3 scripts/local-update.py prepare-remote-config --confirm-download --expect-version X.Y.Z --expect-sha256 HEX`: explicit package download tied to the exact previously checked candidate version and SHA; if server manifest changed, requires another check. Verifies manifest signature, exact package length and SHA-256, all existing local ZIP traversal/symlink/size/metadata/ELF and ID checks. Only then atomically publishes directory under `$XDG_DATA_HOME/smooth-plasma-release-inbox/release-X.Y.Z-<sha256>` with manifest, signature and package. Linux renameat2(RENAME_NOREPLACE) required; existing entry never overwritten. On repeated call, existing content reverified before reuse. No deployment, no restart, no active panel or applet config changes; response includes inbox_release token, applied:false, shell_restarted:false.
- Optional later manual install: `python3 scripts/local-update.py apply-prepared <inbox_release> --confirm-stable-inactive`. Revalidates detached signature against *current* pinned key and SHA/size/ZIP of prepared bytes at the moment of install; uses original atomic installer/backup and active-panel refusal. No network request. Do NOT substitute plain local apply for this if signed provenance is desired. The stable and test bundle IDs are shared; apply refuses if ID is in current Plasma applet config, even with flag. No automatic apply or restart.
- Existing `rollback shell-local-... --confirm-stable-inactive` unchanged.

## UI integration
Optional button/slow polling: fixed trusted local script path with argument check-remote-config only, and only after explicit user opt-in. Show signed candidate and note that archive not downloaded/checked yet. For prepare, require separate visible manual click/command with --confirm-download; show "verified release ready" and token, not "installed." No auto-apply from QML. Do not trigger until a real host and key have been configured. Keep local-only checker separate. No live URL/key configuration performed here.

## Limits and failure behavior
Curl fixed /usr/bin/curl, enforced HTTPS and status 200, no redirects, 5 s connect, 10 s manifest/signature and 60 s package max transfer; outer /usr/bin/timeout kill-after1s; stream read cap independent of content-length. OpenSSL fixed /usr/bin/openssl, Ed25519 raw key encoded SPKI DER, verification ≤5s. No external commands from manifest or fetched bytes executed. Require regular non-symlink file/dir paths in inbox; no arbitrary destination. Atomic no-replace publish after validating complete bytes; fsync file/dir. Existing local atomic exchange rollback behavior unchanged. Refuse unavailable crypto, filesystem or malformed input; no fallback to unsigned remote download.

## Verification
12 new synthetic tests plus existing 8 local tests, all pass. Ed25519 keys created ephemerally for synthetic manifests only; good/bad signatures, wrong pinned key, size/hash/identity mismatch, manifest URL rejection, no credentials/redirect command construction, HTTP non-200, no auto apply, atomic publish failure, prepared-file tampering, explicit inactive guard and rollback verified in temp directories. Transport mocked; no external HTTPS request or real desktop change. Live real-origin TLS and release publication not verified, by design.

## Standalone QML
Copy `shell/contents/ui/RemoteUpdatePane.qml` and updated script into both normal scripts and packaged `shell/contents/tools/local-update.py` via normal build. Insert `RemoteUpdatePane { Layout.fillWidth:true; autoCheck:Plasmoid.configuration.remoteUpdateAutoCheck }` (new KConfig default false) beside the existing local-update section of the system flyout. Merge the 13 new entries in `en-remote-overrides.tsv` into `scripts/en-overrides.tsv`, preserving existing labels. Existing Russian strings and English overrides use literal i18n calls. The pane defaults autoCheck:false; optional six-hour check only when explicitly bound to a separate enabled KConfig flag, triggeredOnStart:false. No automatic startup request, download or apply. The timer skips busy, confirming or already prepared state so it cannot overwrite an in-progress candidate or prepared token. Backend separately requires remote_enabled:true. It checks signed manifest on explicit check click, then separately confirms package size and version before preparing; no apply action. The verified token is shown only in plain text. No raw URL, raw error, key or signature displayed.
