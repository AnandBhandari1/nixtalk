#!/bin/zsh
set -e
cd "$(dirname "$0")"

BUNDLE_MODEL=false
INSTALL=false
for arg in "$@"; do
    case "$arg" in
        --bundle-model) BUNDLE_MODEL=true ;;
        --install) INSTALL=true ;;
        *) echo "Usage: ./build.sh [--bundle-model] [--install]"; exit 1 ;;
    esac
done

VERSION=$(cat VERSION | tr -d '[:space:]')
APP=build/NixTalk.app
swift build -c release
BIN=$(swift build -c release --show-bin-path)
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/Frameworks"
cp "$BIN/NixTalk" "$APP/Contents/MacOS/NixTalk"
for f in "$BIN"/*.framework(N); do [ -e "$f" ] && cp -R "$f" "$APP/Contents/Frameworks/"; done
for b in "$BIN"/*.bundle(N); do [ -e "$b" ] && cp -R "$b" "$APP/Contents/Resources/"; done
[ -f Resources/AppIcon.icns ] && cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
LICENSES="$APP/Contents/Resources/licenses"
FLUID=.build/checkouts/FluidAudio
mkdir -p "$LICENSES"
cp LICENSE THIRD_PARTY_LICENSES.md "$LICENSES/"
cp "$FLUID/LICENSE" "$LICENSES/FluidAudio-LICENSE"
cp -R "$FLUID/ThirdPartyLicenses" "$LICENSES/FluidAudio-ThirdPartyLicenses"
install_name_tool -add_rpath @executable_path/../Frameworks "$APP/Contents/MacOS/NixTalk" 2>/dev/null || true

if $BUNDLE_MODEL; then
    if [ ! -d models/parakeet ]; then
        echo "Error: models/parakeet not found. See README.md to download Parakeet TDT v3 first." >&2
        exit 1
    fi
    mkdir -p "$APP/Contents/Resources/models"
    cp -R models/parakeet "$APP/Contents/Resources/models/parakeet"
fi

cat > "$APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
<key>CFBundleName</key><string>NixTalk</string>
<key>CFBundleDisplayName</key><string>NixTalk</string>
<key>CFBundleIdentifier</key><string>com.anand.nixtalk</string>
<key>CFBundleExecutable</key><string>NixTalk</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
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

if $INSTALL; then
    rm -rf /Applications/NixTalk.app
    cp -R "$APP" /Applications/NixTalk.app
    echo "Installed to /Applications/NixTalk.app"
fi
