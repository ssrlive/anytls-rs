#!/bin/sh
set -eu

if [ "$(uname)" != "Darwin" ]; then
    echo "This script is for macOS only."
    exit 1
fi

root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$root"
export CARGO_TARGET_DIR="$root/target"

echo "Setting up the Rust environment..."
rustup target add \
    aarch64-apple-darwin \
    x86_64-apple-darwin \
    aarch64-apple-ios \
    aarch64-apple-ios-sim \
    x86_64-apple-ios

if ! command -v cbindgen >/dev/null 2>&1; then
    cargo install cbindgen
fi

echo "Building Apple static libraries..."

echo "Building target aarch64-apple-darwin"
cargo rustc --release --target aarch64-apple-darwin --lib -- --crate-type staticlib
test -s "$CARGO_TARGET_DIR/aarch64-apple-darwin/release/libanytls.a"

echo "Building target x86_64-apple-darwin"
cargo rustc --release --target x86_64-apple-darwin --lib -- --crate-type staticlib
test -s "$CARGO_TARGET_DIR/x86_64-apple-darwin/release/libanytls.a"

export RUSTFLAGS="${RUSTFLAGS:-} -C link-arg=-Wl,-undefined,dynamic_lookup"

echo "Building target aarch64-apple-ios"
cargo rustc --release --target aarch64-apple-ios --lib -- --crate-type staticlib
test -s "$CARGO_TARGET_DIR/aarch64-apple-ios/release/libanytls.a"

echo "Building target aarch64-apple-ios-sim"
cargo rustc --release --target aarch64-apple-ios-sim --lib -- --crate-type staticlib
test -s "$CARGO_TARGET_DIR/aarch64-apple-ios-sim/release/libanytls.a"

echo "Building target x86_64-apple-ios"
cargo rustc --release --target x86_64-apple-ios --lib -- --crate-type staticlib
test -s "$CARGO_TARGET_DIR/x86_64-apple-ios/release/libanytls.a"


echo "Generating the C header..."
mkdir -p target/include
rm -rf target/include/*
cbindgen --quiet --config "$root/cbindgen.toml" --crate anytls --output "$root/target/include/anytls.h" "$root"
cat > "$root/target/include/module.modulemap" <<'EOF'
framework module anytls {
    umbrella header "anytls.h"
    export *
    module * { export * }
}
EOF

echo "Creating universal libraries..."
lipo -create \
    target/aarch64-apple-ios-sim/release/libanytls.a \
    target/x86_64-apple-ios/release/libanytls.a \
    -output target/libanytls-ios-sim.a

lipo -create \
    target/aarch64-apple-darwin/release/libanytls.a \
    target/x86_64-apple-darwin/release/libanytls.a \
    -output target/libanytls-macos.a

echo "Creating XCFramework..."
rm -rf "$root/anytls.xcframework"
xcodebuild -create-xcframework \
    -library target/aarch64-apple-ios/release/libanytls.a \
    -headers target/include \
    -library target/libanytls-ios-sim.a \
    -headers target/include \
    -library target/libanytls-macos.a \
    -headers target/include \
    -output "$root/anytls.xcframework"

echo "Created $root/anytls.xcframework"
