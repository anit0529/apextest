#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$ROOT_DIR"

if ! xcodebuild -version >/dev/null 2>&1; then
    echo "ERROR: Full Xcode.app (with iOS SDK) is required to compile an iOS/iPadOS .ipa."
    echo "Current developer dir: $(xcode-select -p)"
    echo "Install Xcode from the App Store, run: sudo xcode-select -s /Applications/Xcode.app/Contents/Developer"
    echo "Then install xcodegen (brew install xcodegen) and re-run this script."
    exit 1
fi

if ! command -v xcodegen >/dev/null 2>&1; then
    echo "ERROR: xcodegen is required to generate ApexDriveSim.xcodeproj from project.yml (brew install xcodegen)."
    exit 1
fi

xcodegen generate

ARCHIVE_PATH="$ROOT_DIR/build/ApexDriveiOS.xcarchive"
PAYLOAD_DIR="$ROOT_DIR/build/ipa_payload/Payload"
IPA_PATH="$ROOT_DIR/build/ApexDrive.ipa"

rm -rf "$ARCHIVE_PATH" "$ROOT_DIR/build/ipa_payload" "$IPA_PATH"
mkdir -p "$PAYLOAD_DIR"

xcodebuild \
    -project ApexDriveSim.xcodeproj \
    -scheme ApexDriveiOS \
    -configuration Release \
    -destination "generic/platform=iOS" \
    -archivePath "$ARCHIVE_PATH" \
    CODE_SIGNING_ALLOWED=NO \
    CODE_SIGNING_REQUIRED=NO \
    archive

cp -R "$ARCHIVE_PATH/Products/Applications/ApexDriveiOS.app" "$PAYLOAD_DIR/"
(cd "$ROOT_DIR/build/ipa_payload" && zip -qry "$IPA_PATH" Payload)

echo "Built unsigned IPA for Sideloadly at: $IPA_PATH"
