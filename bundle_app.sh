#!/bin/zsh
# Builds "Exploding Fist.app" (Swift) outside iCloud Drive, in
#   ~/Developer/Builds/ExplodingFist/Exploding Fist.app
# (EXPLODING_FIST_BUILD_DIR=<dir> to change it) with SwiftPM's build folder beside it.
set -euo pipefail

cd "$(dirname "$0")"
BUILD_DIR="${EXPLODING_FIST_BUILD_DIR:-$HOME/Developer/Builds/ExplodingFist}"
mkdir -p "$BUILD_DIR"

BUILD_FLAGS=(${=SWIFT_BUILD_FLAGS:-} --scratch-path "$BUILD_DIR/.build")
swift build -c release "${BUILD_FLAGS[@]}"

BIN_DIR="$(swift build -c release --show-bin-path "${BUILD_FLAGS[@]}")"
BIN_PATH="$BIN_DIR/ExplodingFistApp"

if [[ ! -x "$BIN_PATH" ]]; then
    echo "Release binary not found at $BIN_PATH" >&2
    exit 1
fi

APP_NAME="Exploding Fist.app"
VERSION="1.3.0"
BUILD_NUM="3"

WORK="$(mktemp -d)"
APP="$WORK/$APP_NAME"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

cp "$BIN_PATH" "$APP/Contents/MacOS/ExplodingFistApp"
chmod +x "$APP/Contents/MacOS/ExplodingFistApp"

if [[ -d "Sources/ExplodingFistApp/Resources/HiRes" ]]; then
    mkdir -p "$APP/Contents/Resources/HiRes"
    cp -R Sources/ExplodingFistApp/Resources/HiRes/* "$APP/Contents/Resources/HiRes/"
fi

mkdir -p assets
if [[ ! -f "assets/AppIcon.png" || "Sources/ExplodingFistApp/IconRenderer.swift" -nt "assets/AppIcon.png" || "$BIN_PATH" -nt "assets/AppIcon.png" ]]; then
    "$BIN_PATH" --icon "assets/AppIcon.png"
fi

if [[ ! -f "assets/AppIcon.icns" || "assets/AppIcon.png" -nt "assets/AppIcon.icns" ]]; then
    ICONSET="$WORK/AppIcon.iconset"
    mkdir -p "$ICONSET"
    for sz in 16 32 128 256 512; do
        sips -s format png -z "$sz" "$sz" "assets/AppIcon.png" --out "$ICONSET/icon_${sz}x${sz}.png" >/dev/null
        sz2=$((sz * 2))
        sips -s format png -z "$sz2" "$sz2" "assets/AppIcon.png" --out "$ICONSET/icon_${sz}x${sz}@2x.png" >/dev/null
    done
    iconutil -c icns "$ICONSET" -o "assets/AppIcon.icns"
fi
cp "assets/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>ExplodingFistApp</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>uk.co.redbreva.explodingfist</string>
    <key>CFBundleDisplayName</key>
    <string>Exploding Fist</string>
    <key>CFBundleName</key>
    <string>Exploding Fist</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>${VERSION}</string>
    <key>CFBundleVersion</key>
    <string>${BUILD_NUM}</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.arcade-games</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSHumanReadableCopyright</key>
    <string>Classic 1985 martial arts duelling from Beam Software, with instant switching between Hi-Res and ZX Spectrum modes.</string>
    <key>GCSupportedGameControllers</key>
    <array>
        <dict>
            <key>ProfileName</key>
            <string>ExtendedGamepad</string>
        </dict>
    </array>
    <key>GCSupportsControllerUserInteraction</key>
    <true/>
</dict>
</plist>
PLIST

printf 'APPL????' > "$APP/Contents/PkgInfo"
xattr -cr "$APP"
codesign --force --deep -s - "$APP"
codesign --verify --deep --strict "$APP"

rm -rf "$BUILD_DIR/$APP_NAME"
ditto --norsrc --noextattr "$APP" "$BUILD_DIR/$APP_NAME"
rm -rf "$WORK"

echo "Built $BUILD_DIR/$APP_NAME"
