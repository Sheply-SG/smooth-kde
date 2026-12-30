# Third-party notices and public release review

## Project and upstream
The combined Smooth KDE application is GPL-3.0-only (LICENSE). It is an independent KDE/Wayland port of [Smooth v0.7.1](https://github.com/fursonek/smooth/releases/tag/v0.7.1) by fursonek and the Smooth contributors, not an official Smooth or KDE product. Upstream attribution, copied algorithms, modifications and exact provenance are documented in upstream/NOTICE.md; the original upstream is linked and 40 byte-identical GPL dictionaries are retained with a SHA256 manifest; the complete original archive is no longer bundled. Original component dual-license terms are preserved in LICENSES/Smooth-{motion,compose,shapes}-{MIT,APACHE}.txt. Original copyright and SPDX notices remain in copied files. See also the original upstream archive's LICENSE.

The KDE PipeWire thumbnail QML adaptation retains original Aleix Pol Gonzalez copyright and GPL-3.0-only notice; the KWin Thumbnail Grid switcher adaptation retains Chris Holland/Nate Graham copyright and GPL-3.0-or-later notice, with source adaptation from a GPL-2.0-or-later component. The combined distribution uses GPLv3; GPL-2.0 text is included for provenance. The native Qt/KF6 modules link to system libraries, which are not bundled in the source tree.

## Artwork and fonts
- shell/contents/ui/start-assets/smooth.png is the original 64×64 PNG member, copied byte-for-byte from Smooth 0.7.1 crates/shell/res/smooth.ico. Copyright and license provenance follow the upstream archive; do not use the symbol to imply endorsement.
- shell/contents/fonts/InterVariable.ttf: Inter Project Authors; font copyright and OFL-1.1 terms are in shell/contents/fonts/Inter-LICENSE.txt and LICENSES/Inter-notice-and-OFL-1.1.txt. Full Apache-2.0 terms are included as LICENSES/Apache-2.0.txt.
- The upstream Smooth provider mark implementation attributes Simple Icons CC0-1.0, but individual trademark/asset terms vary. The public source candidate deliberately omits all nine copied third-party contour SVGs and uses neutral provider initials via AiQuotaMark.qml. This preserves functionality without distributing those optional marks. The upstream history remains attributed in upstream/NOTICE.md. See the [Simple Icons disclaimer](https://github.com/simple-icons/simple-icons/blob/develop/DISCLAIMER.md).

## Additional fonts
Noto Sans Bengali variable TTF is the original unmodified font from the Noto Project Authors. Noto Sans KR Regular and Bold static OTF 2.004 are original unmodified Noto CJK Korean faces, with the Adobe and Noto notices retained. Fonts and matching OFL-1.1 copyright texts are beside each font in both shell and switcher packages; they are registered only in the application process, not installed into system font directories. No fonts are downloaded during normal operation.


- Noto Sans Bengali variable TTF: https://raw.githubusercontent.com/google/fonts/main/ofl/notosansbengali/NotoSansBengali%5Bwdth,wght%5D.ttf
- OFL: https://raw.githubusercontent.com/google/fonts/main/ofl/notosansbengali/OFL.txt
- Noto Sans KR static Regular/Bold OTF 2.004: https://raw.githubusercontent.com/notofonts/noto-cjk/main/Sans/SubsetOTF/KR/NotoSansKR-Regular.otf and https://raw.githubusercontent.com/notofonts/noto-cjk/main/Sans/SubsetOTF/KR/NotoSansKR-Bold.otf
- OFL: https://raw.githubusercontent.com/notofonts/noto-cjk/main/Sans/LICENSE ; matching Adobe copyright notice from https://raw.githubusercontent.com/google/fonts/main/ofl/notosanskr/OFL.txt

The accompanying exact OFL 1.1 copyright texts are included alongside each font in both standalone packages. No local subsetting or font modification was made. The official Korean language-specific subset covers all verified UI Hangul and arbitrary Hangul beyond the UI; other CJK script coverage depends on the system. The first Korean variable font tested had default weight 100 and was too thin in Qt. Shipping original static regular/bold faces instead restores normal hierarchy. Source SHA256:
NotoSansBengali.ttf dcd42978094e584a849c84a51450eeac40c8826057d566ea6d4b9627a403a05a
NotoSansBengali-OFL.txt 754f0e221aa7d5a915489f3bf1f20fe53ddc35ab2834a4d91656d78f9622de70
NotoSansKR-Regular.otf 69975a0ac8472717870aefeab0a4d52739308d90856b9955313b2ad5e0148d68
NotoSansKR-Bold.otf 5a6ceb287ed2fc6cfc6213144ebea68cbd94b20fc9eb873d8486493bf02d9bda
NotoSansKR-Static-OFL.txt 6a73f9541c2de74158c0e7cf6b0a58ef774f5a780bf191f2d7ec9cc53efe2bf2
NotoSansKR-OFL.txt 1c05c68c34f9708415aada51f17e1b0092d2cea709bf4a94cd38114f9e73d7d9

## Translation provenance
The public source release removes 71 imported KDE mapping keys and all 1,970 translated values lacking complete source-domain attribution. The original 40 Smooth v0.7.1 dictionaries remain byte-identical and are SHA256-verified. Independently authored direct replacements are provided for all 1,970 previously missing values, alongside the prior direct supplements. The public domain smooth_kde_ui_v0_32_6 is distinct from the private 0.32.2 test build. Catalog completeness is not certification of native-speaker review.

## Public identity
The existing plugin IDs include the original developer pseudonym. They are public-facing identifiers, not credentials. The candidate intentionally preserves them to avoid breaking applet settings, config and shortcuts. The project owner must choose the public repository name and attribution identity; do not imply KDE or upstream endorsement.

This is an independent project. The upstream and KDE developers are credited for their original work; they do not sponsor or endorse this release.
