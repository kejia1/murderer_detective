#!/bin/zsh
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="MurdererDetective.app"
APP_DIR="$ROOT_DIR/build/$APP_NAME"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

cd "$ROOT_DIR"

echo "🔨 Building MurdererDetectiveApp..."
swift build -c debug --product MurdererDetectiveApp

BIN_PATH="$ROOT_DIR/.build/arm64-apple-macosx/debug/MurdererDetectiveApp"
if [[ ! -f "$BIN_PATH" ]]; then
    BIN_PATH="$(swift build -c debug --show-bin-path)/MurdererDetectiveApp"
fi

echo "📦 Packaging $APP_DIR ..."
rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"
cp "$BIN_PATH" "$MACOS_DIR/MurdererDetectiveApp"
chmod +x "$MACOS_DIR/MurdererDetectiveApp"
cp -R "$ROOT_DIR/Scenarios" "$RESOURCES_DIR/Scenarios"
if [[ -f "$ROOT_DIR/assets/AppIcon.icns" ]]; then
    cp "$ROOT_DIR/assets/AppIcon.icns" "$RESOURCES_DIR/AppIcon.icns"
fi
if [[ -f "$ROOT_DIR/assets/logo.png" ]]; then
    cp "$ROOT_DIR/assets/logo.png" "$RESOURCES_DIR/logo.png"
fi

cat > "$CONTENTS_DIR/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>MurdererDetectiveApp</string>
    <key>CFBundleIdentifier</key>
    <string>com.murderdetective.app</string>
    <key>CFBundleName</key>
    <string>凶手查案</string>
    <key>CFBundleDisplayName</key>
    <string>凶手查案</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>0.1.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>15.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSLocalNetworkUsageDescription</key>
    <string>用于在局域网内自动发现并加入《凶手查案》多人联机房间。</string>
    <key>NSMicrophoneUsageDescription</key>
    <string>用于在《凶手查案》联机房间内进行实时近距离空间语音与圆桌开麦对话。</string>
    <key>NSBonjourServices</key>
    <array>
        <string>_murderdet._tcp</string>
    </array>
</dict>
</plist>
PLIST

echo "🚀 Launching $APP_DIR ..."
open -n "$APP_DIR"
