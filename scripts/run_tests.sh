#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
BUILD_DIR="$ROOT_DIR/.build/cli"
SDK_PATH="$(xcrun --show-sdk-path)"
mkdir -p "$BUILD_DIR"

echo "Building WaystationAudioCore (Release -O -whole-module-optimization)..."
swiftc -sdk "$SDK_PATH" -target arm64-apple-macosx13.0 \
  -O -whole-module-optimization \
  -emit-module -emit-library \
  -module-name WaystationAudioCore \
  -emit-module-path "$BUILD_DIR/WaystationAudioCore.swiftmodule" \
  -o "$BUILD_DIR/libWaystationAudioCore.dylib" \
  "$ROOT_DIR"/Sources/WaystationAudioCore/**/*.swift

cat << 'EOF' > "$BUILD_DIR/main.swift"
import Foundation

var passed = 0
var failed = 0
for (name, testFn) in WaystationTestSuite.allTests() {
    do {
        try testFn()
        print("PASS: \(name)")
        passed += 1
    } catch {
        print("FAIL: \(name) -> \(error)")
        failed += 1
    }
}
print("\nSummary: \(passed) passed, \(failed) failed")
if failed > 0 { exit(1) }
EOF

echo "Building & running WaystationTests..."
swiftc -sdk "$SDK_PATH" -target arm64-apple-macosx13.0 \
  -I "$BUILD_DIR" -L "$BUILD_DIR" -lWaystationAudioCore \
  -Xlinker -rpath -Xlinker @executable_path \
  "$ROOT_DIR/Tests/WaystationAudioTests/WaystationAudioTests.swift" \
  "$BUILD_DIR/main.swift" \
  -o "$BUILD_DIR/WaystationTests"

"$BUILD_DIR/WaystationTests"
