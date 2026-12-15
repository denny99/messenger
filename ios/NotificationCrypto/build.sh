#!/bin/sh
# Baut libnotification_crypto.a für iPhone und Simulator nach lib/<PLATFORM_NAME>/.
# Die Extension linkt sie über OTHER_LDFLAGS (Runner.xcodeproj). Nach Änderungen
# an src/lib.rs neu bauen und lib/ mit einchecken.
set -e
cd "$(dirname "$0")"
export PATH="/opt/homebrew/opt/rustup/bin:$HOME/.cargo/bin:$PATH"
export IPHONEOS_DEPLOYMENT_TARGET=15.0
cargo build --release --target aarch64-apple-ios
cargo build --release --target aarch64-apple-ios-sim
mkdir -p lib/iphoneos lib/iphonesimulator
cp target/aarch64-apple-ios/release/libnotification_crypto.a lib/iphoneos/
cp target/aarch64-apple-ios-sim/release/libnotification_crypto.a lib/iphonesimulator/
