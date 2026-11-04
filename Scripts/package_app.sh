#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."

APP_NAME="AGY Switch"
BUNDLE="dist/${APP_NAME}.app"
BIN_PATH="$(swift build -c release --show-bin-path)"

swift build -c release

rm -rf "$BUNDLE"
mkdir -p "$BUNDLE/Contents/MacOS"

cp "$BIN_PATH/AGYSwitch" "$BUNDLE/Contents/MacOS/AGYSwitch"
chmod +x "$BUNDLE/Contents/MacOS/AGYSwitch"

cat > "$BUNDLE/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>AGY Switch</string>
    <key>CFBundleDisplayName</key>
    <string>AGY Switch</string>
    <key>CFBundleIdentifier</key>
    <string>com.arogya.agyswitch</string>
    <key>CFBundleExecutable</key>
    <string>AGYSwitch</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
</dict>
</plist>
PLIST

codesign --force --deep --sign - "$BUNDLE"

echo "Packaged $BUNDLE"
