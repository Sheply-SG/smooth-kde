#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-only
set -eu
cd "$(dirname "$0")/.."
jobs="${JOBS:-2}"
case "$jobs" in ''|*[!0-9]*) echo "JOBS must be an integer" >&2;exit 1;;esac
mkdir -p build dist
cmake -S native/blur -B build/native-blur -DCMAKE_BUILD_TYPE=Release -DBUILD_HOTKEYS=ON
cmake --build build/native-blur --parallel "$jobs"
ctest --test-dir build/native-blur --output-on-failure
cmake -S native/presence -B build/native-presence -DCMAKE_BUILD_TYPE=Release
cmake --build build/native-presence --parallel "$jobs"
cmake -S native/secretclipboard -B build/native-secretclipboard -DCMAKE_BUILD_TYPE=Release
cmake --build build/native-secretclipboard --parallel "$jobs"
cmake -S native/kwallet-helper -B build/native-kwallet -DCMAKE_BUILD_TYPE=Release
cmake --build build/native-kwallet --parallel "$jobs"
install -m 755 build/native-blur/blur/libsmoothblurplugin.so shell/contents/ui/blur/
install -m 755 build/native-blur/hotkeys/libsmoothhotkeyplugin.so shell/contents/ui/hotkeys/
install -m 755 build/native-presence/presence/libsmoothpresenceplugin.so shell/contents/ui/presence/
install -m 755 build/native-secretclipboard/secretclipboard/libsmoothsecretclipboardplugin.so shell/contents/ui/secretclipboard/
install -m 755 build/native-kwallet/smooth-kwallet-helper dist/smooth-kwallet-helper
echo 'Optional native modules built locally. No desktop settings changed.'
