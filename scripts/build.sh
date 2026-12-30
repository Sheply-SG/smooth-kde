#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
cargo test --locked --offline
cargo build --release --locked --offline
mkdir -p dist
install -m 755 target/release/smooth-kde-core dist/smooth-kde-core
