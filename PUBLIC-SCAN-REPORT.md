# Public source candidate review (0.29.1)

Allowlisted 324 source/document/data files (5232190 bytes), before this manifest and report. Every listed file is SHA256-pinned in PUBLIC-MANIFEST.sha256. No symlinks, executable binaries, compiled objects, logs, build caches or packaged release artifacts included. Binary data consists only of Inter under OFL, the original attributed 64px Smooth icon and six reviewed synthetic UI screenshots (three 0.28, three 0.29); PNG chunks contain no text or EXIF.

Source delta against final 0.29.0: public patch version and immutable catalog name, previously reviewed generator change removing frozen KDE translations, neutral provider marks instead of optional vendor contours, source-only documentation and retained license notices. All new 0.29 code, including switcher placement/preferences JavaScript, is retained. The stable integration tree was not modified.

Checks: exact staged Rust source compiled with isolated Rust 1.85.1; 277/277 tests passed. 40 GNU MO catalogs generated in an external temporary directory; 1005/1005 native RU and EN labels, 6/6 switcher labels in both languages, explicit English fallback for unmatched other-language labels. Shell installer scripts passed syntax checks. No independent native C++ build or live desktop install was performed for this source candidate; native C++ code is unchanged from the verified integration tree.

Static scan: zero personal host/domain mentions, private actual home paths, internal artifact IDs; token-like strings confined to upstream secret-detection unit test fixtures, private-range addresses confined to original search examples/tests. All optional example configurations remain disabled. This scan is not a proof of absence of all private content.

The complete original upstream archive is not bundled. All 40 original GPL dictionaries are hash-verified; upstream sources and full license/credit references appear in upstream/NOTICE.md and THIRD-PARTY-NOTICES.md. No personal desktop screenshots or user data are included.

The 0.29.1 source edition was published after its original review. This installer-locale follow-up adds English fallback and Russian message-locale prompts to three shell scripts; no other runtime behavior, native integration or UI changed. Synthetic tests exercise 13 locale combinations, actual restore/uninstall in separate temporary XDG data, cancel and failure paths, and shell syntax; all 3 regression tests passed.
