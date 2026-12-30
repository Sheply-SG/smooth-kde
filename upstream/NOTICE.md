Smooth v0.7.1 by fursonek and Smooth contributors.
Upstream: https://github.com/fursonek/smooth/releases/tag/v0.7.1
Original complete upstream source archive is available at the URL above (GPL-3.0-only, with motion/shapes dual licenses as marked upstream). Archive SHA256 89aac5ec7767b743315957737eee30f102ce8bbfac90acae9f410b6668c585e7; this public candidate retains 40 byte-identical source dictionaries and their manifest, not the archive.
src/search.rs is copied unchanged from crates/core/src/search.rs (GPL-3.0-only); used for search matching, accent folding, wrong-layout correction. The original locale API is used with uncompressed locale files.
src/motion.rs is copied unchanged from crates/motion/src/lib.rs (MIT OR Apache-2.0); used to derive a UI motion profile. Rust binary GPL-3.0-only as a combined work. See upstream archive for original license and attribution.
Windows platform and compositor crates are not built or run on Linux.
src/calc.rs — исходный модуль Smooth v0.7.1 crates/core/src/calc.rs, GPL-3.0-only, оригинальные Date::parse и quickadd::narrow.
src/secrets.rs and src/qr.rs: Smooth portable secret detection and QR encoder (GPL-3.0-only), reused for explicitly requested local clipboard preview and QR display.
src/lyric_lines.rs reuses the timestamp and LRC parser from Smooth crates/core/src/lyrics.rs (GPL-3.0-only). No external lyrics lookup; only explicitly selected local LRC file.
QR compatibility adaptations: replace Rust 1.90 slice split_off, is_multiple_of, and as_chunks with equivalent Rust 1.85 split_at, modulo and chunks_exact; retain original QR round-trip tests.

0.4: original crates/core/src/date.rs, quickadd.rs, i18n.rs and all 40 lang/*.txt (GPL-3.0-only). Date removes only serde serialization dependency. i18n reads embedded uncompressed source instead of miniz_oxide-packed output; omitted one test assertion for unrelated alt calendar module not yet ported. All retained tests pass.

0.5: original crates/core/src/ics.rs and downloads.rs. UTF-16 chunk syntax adapted to Rust 1.85; download executable list extended for Linux. Local calendar adapter uses Linux localtime_r, explicit bounded input, no remote sync.

0.6: original crates/core/src/calendars.rs with config Calendar adapter; Linux ICU dynamically loaded with matching C ABI, original Vietnamese lunar math. Original search.rs shortcuts reused; local Steam catalog independent KDE adapter. Restored prior i18n test for calendar assertion.

0.7: Codes.js QML in-process adaptation of original crates/core/src/codes.rs including HINTS/PLAIN/NAMES/YOURS, ranking and phone/year exclusions. Native notification model; no sensitive text passed to processes. Output spectrum independent Linux adapter, opt-in.

0.9: original habits.rs search learning with local opt-in JSON adapter; XDG menu category adapter and native Kicker, Linux disk I/O.

0.26: AI monochrome provider marks transformed from the bundled Smooth 0.7.1
crates/shell/src/views/marks.rs coordinate contours into SVGs. Original
outlines are Simple Icons (https://simpleicons.org/, CC0 1.0); names and logos
belong to their respective services. Only bundled source used; no logo requests.

Public candidate 0.29.1 omits provider brand contour SVGs and KDE catalog excerpts; attribution above describes the upstream/private-prototype origin, not distributed logos. Uses neutral initials and explicit EN fallback. Original start-assets/smooth.png is the 64px image from upstream smooth.ico under original license.

Public 0.32.6 retains the original byte-identical dictionaries, and additional directly authored UI translations. No KDE gettext excerpts are redistributed.
