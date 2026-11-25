#!/bin/zsh
set -e
cd "$(dirname "$0")"
VERSION=$(cat VERSION | tr -d '[:space:]')
APP=build/NixTalk.app
swift build -c release
BIN=$(swift build -c release --show-bin-path)
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/models" "$APP/Contents/Frameworks"
cp "$BIN/NixTalk" "$APP/Contents/MacOS/NixTalk"
for f in "$BIN"/*.framework; do [ -e "$f" ] && cp -R "$f" "$APP/Contents/Frameworks/"; done
for b in "$BIN"/*.bundle; do [ -e "$b" ] && cp -R "$b" "$APP/Contents/Resources/"; done
install_name_tool -add_rpath @executable_path/../Frameworks "$APP/Contents/MacOS/NixTalk" 2>/dev/null || true
cp -R models/parakeet "$APP/Contents/Resources/models/parakeet"
cp models/qwen2.5-1.5b-instruct-q4_k_m.gguf "$APP/Contents/Resources/models/"
cat > "$APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
<key>CFBundleName</key><string>NixTalk</string>
<key>CFBundleDisplayName</key><string>NixTalk</string>
<key>CFBundleIdentifier</key><string>com.anand.nixtalk</string>
<key>CFBundleExecutable</key><string>NixTalk</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$VERSION</string>
<key>CFBundleVersion</key><string>$VERSION</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
<key>NSMicrophoneUsageDescription</key><string>NixTalk records your voice while you hold the hotkey and turns it into text on this Mac.</string>
<key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
EOF
codesign --force --deep --sign - -r='designated => identifier "com.anand.nixtalk"' "$APP"
du -sh "$APP"
