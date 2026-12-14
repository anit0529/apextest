#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$ROOT_DIR"

echo "Building ApexDriveMac (release)..."
swift build -c release -j 4 --product ApexDriveMac

BIN_PATH="$(swift build -c release --show-bin-path)/ApexDriveMac"
APP_DIR="$ROOT_DIR/build/ApexDrive.app"
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"

cp "$BIN_PATH" "$APP_DIR/Contents/MacOS/ApexDriveMac"
cp -R "$ROOT_DIR/Vehicles" "$APP_DIR/Contents/Resources/Vehicles"

cat > "$APP_DIR/Contents/Info.plist" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>ApexDriveMac</string>
    <key>CFBundleIdentifier</key>
    <string>com.apexdrive.simulator.mac</string>
    <key>CFBundleName</key>
    <string>ApexDrive</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
EOF

echo "Built $APP_DIR successfully."
