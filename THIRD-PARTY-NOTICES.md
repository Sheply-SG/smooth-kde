# Third-party notices and public release review

## Project and upstream
The combined Smooth KDE application is GPL-3.0-only (LICENSE). It is an independent KDE/Wayland port of [Smooth v0.7.1](https://github.com/fursonek/smooth/releases/tag/v0.7.1) by fursonek and the Smooth contributors, not an official Smooth or KDE product. Upstream attribution, copied algorithms, modifications and exact provenance are documented in upstream/NOTICE.md; the original upstream is linked and 40 byte-identical GPL dictionaries are retained with a SHA256 manifest; the complete original archive is no longer bundled. Original component dual-license terms are preserved in LICENSES/Smooth-{motion,compose,shapes}-{MIT,APACHE}.txt. Original copyright and SPDX notices remain in copied files. See also the original upstream archive's LICENSE.

The KDE PipeWire thumbnail QML adaptation retains original Aleix Pol Gonzalez copyright and GPL-3.0-only notice; the KWin Thumbnail Grid switcher adaptation retains Chris Holland/Nate Graham copyright and GPL-3.0-or-later notice, with source adaptation from a GPL-2.0-or-later component. The combined distribution uses GPLv3; GPL-2.0 text is included for provenance. The native Qt/KF6 modules link to system libraries, which are not bundled in the source tree.

## Artwork and fonts
- shell/contents/ui/start-assets/smooth.png is the original 64×64 PNG member, copied byte-for-byte from Smooth 0.7.1 crates/shell/res/smooth.ico. Copyright and license provenance follow the upstream archive; do not use the symbol to imply endorsement.
- shell/contents/fonts/InterVariable.ttf: Inter Project Authors; font copyright and OFL-1.1 terms are in shell/contents/fonts/Inter-LICENSE.txt and LICENSES/Inter-notice-and-OFL-1.1.txt. Full Apache-2.0 terms are included as LICENSES/Apache-2.0.txt.
- The upstream Smooth provider mark implementation attributes Simple Icons CC0-1.0, but individual trademark/asset terms vary. The public source candidate deliberately omits all nine copied third-party contour SVGs and uses neutral provider initials via AiQuotaMark.qml. This preserves functionality without distributing those optional marks. The upstream history remains attributed in upstream/NOTICE.md. See the [Simple Icons disclaimer](https://github.com/simple-icons/simple-icons/blob/develop/DISCLAIMER.md).

## Translation provenance
The public source candidate intentionally removes the 28 imported KDE translation label mappings and frozen 846 translated values, because precise translator/copyright notices were not retained for every source domain. The generator instead uses verified original Smooth dictionaries and independently reviewed existing EN/RU overrides; untranslated labels use an explicit English fallback. This public change prevents republishing uncertain third-party excerpts and creates immutable domain smooth_kde_ui_v0_29_1 rather than reusing 0.29.0.

## Public identity
The existing plugin IDs include the original developer pseudonym. They are public-facing identifiers, not credentials. The candidate intentionally preserves them to avoid breaking applet settings, config and shortcuts. The project owner must choose the public repository name and attribution identity; do not imply KDE or upstream endorsement.

This is a local staging candidate only. No repository has been created or published, and no third-party service has been contacted for release.
