#!/bin/bash
set -eu
cd "$(dirname "$0")"
app="$PWD/build/SpamReturn.app"
mkdir -p "$app/Contents/"{MacOS,Resources}
cp Sources/Mail.js "$app/Contents/Resources/"
cat >"$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleName</key><string>SpamReturn</string>
<key>CFBundleIdentifier</key><string>local.spamreturn.mac</string>
<key>CFBundleExecutable</key><string>SpamReturn</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.1</string>
<key>CFBundleVersion</key><string>2</string>
<key>LSUIElement</key><true/>
<key>NSAppleEventsUsageDescription</key><string>SpamReturn needs Mail access to list mailboxes and return messages from selected Junk folders to Inbox.</string>
</dict></plist>
PLIST
ext="$app/Contents/PlugIns/SpamReturn.appex"
mkdir -p "$ext/Contents/MacOS"
cp Extension/Info.plist "$ext/Contents/"
swiftc -application-extension -parse-as-library Extension/MailExtension.swift \
    -Xlinker -e -Xlinker _NSExtensionMain -o "$ext/Contents/MacOS/MailExtension"
codesign --force --sign "${SIGN_ID:--}" --entitlements Extension/Sandbox.plist "$ext"
swiftc -parse-as-library Sources/App.swift -o "$app/Contents/MacOS/SpamReturn"
codesign --force --sign "${SIGN_ID:--}" "$app"
codesign --verify --strict "$app"
