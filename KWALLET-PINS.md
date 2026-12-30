# Optional protected clipboard pins — dedicated KDE Wallet
## User setup (manual only)
1. Open **KDE Wallet Manager / Менеджер бумажников KDE** from the application menu. Create a **new, separate** wallet named exactly `SmoothClipboard`. Choose encryption with a non-empty password (or protected GPG wallet); do not use the wallet for passwords, tokens, browser credentials or any other data.
2. Unlock the new wallet yourself in Wallet Manager and keep it open while using the Smooth pin list. Do not select or grant Smooth access to your default wallet. KWallet permissions cover the wallet, not just a folder.
3. In Smooth, open Clipboard → Pinned → KWallet → **Allow access to unlocked SmoothClipboard**, or explicitly confirm Ctrl+P on a permitted text item. If the KDE native ACL prompt appears, verify that it requests access to the dedicated wallet. Cancel any unexpected wallet unlock/creation prompt. No wallet name, password or encryption settings are supplied automatically.
4. If the wallet is locked or the optional helper is unavailable, the list clears and the requested action is refused. Re-open the dedicated wallet manually and click access again. Smooth never falls back to plaintext. Existing old local pins are only available through the explicitly selected legacy local tab; no automatic copy/migration, no new local pin actions.

The helper operates exclusively on the fixed `SmoothClipboard` wallet, fixed `smooth-pins-v1` folder, fixed `pins-v1.json` Stream entry. It does NOT enumerate wallets/folders/entries, choose default/local/network wallet, create/delete/lock a wallet, read a password or interact with a provider. The fixed folder may be created only on an explicit first pin after a known missing state; removing the last pin removes the fixed entry. Encryption at rest and unlock policy are provided by the user's configured KDE Wallet backend; the helper cannot audit password strength or whether a particular backend encrypts at rest. The user must create a protected dedicated wallet; no claim that an empty-password wallet is secure.

## Architecture / safety
- Backend revalidates the current Klipper index and fingerprint after explicit confirmation and applies existing strict text pin policy. A closed helper is checked before requesting a fresh clipboard history. No new history tracking or scanning.
- Rust SecretStore trait implements bounded 20 entries / 64KiB JSON and compare-before-replace protocol. Payload and comparison value travel only via stdin/stdout pipes, never args/environment/logs/config/export. Fixed helper path beside smooth-kde-core; executable must be regular, non-symlink, owner/root, no group/world writable bits, executable. Handshake `--protocol-version` (exact SMOOTH-KWALLET-1) exits before Qt, DBus or KWallet; missing/mismatched ABI/helper fails closed. Native timeout bounded.
- Helper uses KF6 Wallet library API as of 6.13.0. Checks session NameHasOwner for exact org.kde.kwalletd6 (does not autostart wallet service), isEnabled/isOpen for exact named wallet, then asynchronous open only following explicit user action. No automated unlock/password. There is a possible race if user locks wallet after precheck; native KWallet may show ACL/unlock prompt. Cancel unexpected unlocking; helper waits at most 15 sec for walletOpened, checks handle/name/open state, refuses if not open. It doesn't submit credentials. Uses hasFolder/folderDoesNotExist, fixed folder set/create only as needed, hasEntry/keyDoesNotExist, Stream readEntry/writeEntry/removeEntry, sync and readback. No other wallet API.
- Writes serialized by private XDG runtime lock, helper checks byte-exact previous snapshot immediately before update; readback verifies write. CAS isn't guaranteed against manually concurrent external writers between KWallet calls, so use dedicated wallet only. No raw plaintext file is written. Wallet data exists transiently in helper/core memory/pipes; process exits each action. Memory forensics/secure erasure not guaranteed.
- UI shows encrypted preview only after explicit list request and only while visible. A status-only 2s poll while successfully connected checks locked state (no reading/opening); response/failure clears preview and pending proposal, stops polling. In-flight generation rejects results after close/switch. Cache clearing is bounded by poll+helper timeout, not an instantaneous libsignal (short-lived helper has no persistent wallet handle). Closing pane clears immediately. Copy puts selected safe text into clipboard only; manual Ctrl+V.
- Old plaintext pins store unchanged, never accessed by the encrypted backend. UI legacy tab requires explicit load, allows existing copy/delete only; all new Ctrl+P/pin confirmations go to KWallet. No automatic migration or fallback.

## Optional native build and compatibility
Standard source directory to include in release: native/kwallet-helper/{CMakeLists.txt,smooth-kwallet-helper.cpp}.
```sh
cmake -S native/kwallet-helper -B build-kwallet -DCMAKE_BUILD_TYPE=Release
cmake --build build-kwallet
build-kwallet/smooth-kwallet-helper --protocol-version
build-kwallet/smooth-kwallet-helper --selftest-protocol
```
Requires Qt6 Core/Gui/DBus dev, KF6Wallet dev, C++17 and CMake. Package target KF6::Wallet confirmed in Debian's KF6WalletTargets.cmake.
After a compatible target build/validation, package optional executable **beside** smooth-kde-core in applet contents/bin, mode 0755. Do not ship libraries from isolated SDK. If no compatible helper build or runtime (e.g. ELF architecture, KF6/Qt6 soname, glibc too old, daemon not compatible), leave optional binary out; the Rust handshake/status refuses encrypted features, no plaintext fallback. The source remains available for target-native build.

Verified isolated native build from official Debian amd64 packages: KF6Wallet 6.13.0-1, Qt6 6.8.2+dfsg-9+deb13u2 headers, GCC/libstdc++ 14.2.0-19, Linux UAPI 6.12.117-1; actual Qt runtime 6.8.2, KF6 Wallet runtime 6.13.0. ELF64 x86-64, no RPATH/RUNPATH. DT_NEEDED libQt6Core.so.6, libQt6Gui.so.6, libQt6DBus.so.6, libKF6Wallet.so.6, libstdc++.so.6, libgcc_s.so.1, libc.so.6; ldd resolved all using isolated runtime + system base libs. Do not assume compatible target Kali until its own protocol handshake and dependency check. This binary is optional, not distributed/installed.
API source: https://github.com/KDE/kwallet/blob/v6.13.0/src/api/KWallet/kwallet.h . No actual wallet opened or scanned during development.

## Test evidence
- helper-build.log: built native helper; protocol version and synthetic framing self-test PASS. Self-test exits before Qt app, DBus or KWallet.
- helper-dependencies.log: exact packages, ELF architecture, SONAME and resolved links.
- isolated-wallet-test.log: separate empty XDG/HOME/dbus-run-session, --status and --read returned L before any Wallet open, no data files created.
- rust-test.log: 2 new mock SecretStore tests plus 2 previous local-pin and 6 clipboard tests passed. Mock locked/error/changed handling, bounded frame and capacity, no writes without access, duplicate and explicit removal, existing privacy filter.
- qt-test.log: 3 passed, explicit Ctrl+P confirmation signals only encrypted backend, no legacy fallback, status-only polling after explicit access, stops + clears on simulated lock. No real wallet/clipboard/filesystem mutation in tests except synthetic fixture directory.
