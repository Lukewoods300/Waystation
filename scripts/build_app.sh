#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
BUILD_DIR="$ROOT_DIR/.build/cli"
APP_BUNDLE="$ROOT_DIR/build/Waystation Audio.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"
ICONSET_DIR="$BUILD_DIR/AppIcon.iconset"
SDK_PATH="$(xcrun --show-sdk-path)"

mkdir -p "$BUILD_DIR" "$MACOS_DIR" "$RESOURCES_DIR" "$ICONSET_DIR"

echo "1. Generating AppIcon.icns..."
swift "$ROOT_DIR/scripts/generate_icon.swift" "$BUILD_DIR/AppIcon_1024.png"
for sz in 16 32 128 256 512; do
  sips -z "$sz" "$sz" "$BUILD_DIR/AppIcon_1024.png" --out "$ICONSET_DIR/icon_${sz}x${sz}.png" >/dev/null
  sz2=$((sz * 2))
  sips -z "$sz2" "$sz2" "$BUILD_DIR/AppIcon_1024.png" --out "$ICONSET_DIR/icon_${sz}x${sz}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET_DIR" -o "$RESOURCES_DIR/AppIcon.icns"

echo "2. Compiling WaystationAudioCore (Release -O -whole-module-optimization)..."
swiftc -sdk "$SDK_PATH" -target arm64-apple-macosx13.0 \
  -O -whole-module-optimization \
  -parse-as-library \
  -emit-module -emit-library \
  -module-name WaystationAudioCore \
  -emit-module-path "$BUILD_DIR/WaystationAudioCore.swiftmodule" \
  -o "$MACOS_DIR/libWaystationAudioCore.dylib" \
  "$ROOT_DIR"/Sources/WaystationAudioCore/**/*.swift

cp "$MACOS_DIR/libWaystationAudioCore.dylib" "$BUILD_DIR/libWaystationAudioCore.dylib"

echo "3. Compiling WaystationAudio SwiftUI App (Release -O -whole-module-optimization)..."
swiftc -sdk "$SDK_PATH" -target arm64-apple-macosx13.0 \
  -O -whole-module-optimization \
  -parse-as-library \
  -I "$BUILD_DIR" -L "$MACOS_DIR" -lWaystationAudioCore \
  -Xlinker -rpath -Xlinker @executable_path \
  -framework SwiftUI -framework AppKit -framework UniformTypeIdentifiers \
  "$ROOT_DIR"/Sources/WaystationAudio/**/*.swift \
  -o "$MACOS_DIR/WaystationAudio"

echo "4. Writing Info.plist..."
cat << 'EOF' > "$CONTENTS_DIR/Info.plist"
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>WaystationAudio</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>audio.waystation.observatory</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>Waystation Audio</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
EOF

echo "Built: $APP_BUNDLE"
