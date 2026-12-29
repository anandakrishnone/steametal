#!/usr/bin/env bash
set -euo pipefail

# SteaMetal macOS Apple Silicon .app & Retina .dmg Packager
# Uses locked AppIcon (1.07x pure round obsidian disc) and locked `03 · Twin Silk Streams` Steam Navy DMG backdrop.

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_PKG_DIR="$ROOT_DIR/app/SteaMetal"
VERSION="${STEAMETAL_VERSION:-0.4.0-beta}"
BUILD_VERSION="${VERSION%%-*}"
BUNDLE_ID="in.airaai.steametal"
SIGN_IDENTITY="${SIGN_IDENTITY:--}"

BUILD_OUT="$ROOT_DIR/build/dist"
ASSETS_TMP="$ROOT_DIR/build/dmg-assets"
STAGING_DIR="$ROOT_DIR/build/dmg-staging"
APP_BUNDLE="$BUILD_OUT/SteaMetal.app"
DMG_RW="$ROOT_DIR/build/SteaMetal-rw.dmg"
DMG_FINAL="$BUILD_OUT/SteaMetal-${VERSION}-AppleSilicon.dmg"

echo "==> Packaging SteaMetal v${VERSION} (Apple Silicon arm64)..."
rm -rf "$ASSETS_TMP" "$STAGING_DIR" "$APP_BUNDLE" "$DMG_RW" "$DMG_FINAL" "${DMG_FINAL}.sha256"
mkdir -p "$BUILD_OUT" "$ASSETS_TMP" "$STAGING_DIR"

echo "==> [1/6] Rendering locked AppIcon.iconset + Twin Silk Streams Retina DMG backdrop..."
swift "$ROOT_DIR/scripts/render-dmg-assets.swift" "$ASSETS_TMP"
/usr/bin/iconutil -c icns "$ASSETS_TMP/AppIcon.iconset" -o "$ASSETS_TMP/AppIcon.icns"
/usr/bin/tiffutil -cathidpicheck "$ASSETS_TMP/backdrop_1x.png" "$ASSETS_TMP/backdrop_2x.png" -out "$ASSETS_TMP/backdrop.tiff"

echo "==> [2/6] Building native Swift release binary (arm64 -O, dead-stripped)..."
swift build --package-path "$APP_PKG_DIR" -c release --product SteaMetalApp --arch arm64 -Xlinker -dead_strip
BIN_DIR="$(swift build --package-path "$APP_PKG_DIR" -c release --product SteaMetalApp --arch arm64 --show-bin-path)"
EXE_PATH="$BIN_DIR/SteaMetalApp"
RESOURCE_BUNDLE="$BIN_DIR/SteaMetal_SteaMetalCore.bundle"

if [[ ! -x "$EXE_PATH" ]]; then
  echo "ERROR: Missing compiled binary at $EXE_PATH" >&2
  exit 1
fi

echo "==> [3/6] Assembling SteaMetal.app bundle..."
mkdir -p \
  "$APP_BUNDLE/Contents/MacOS" \
  "$APP_BUNDLE/Contents/Resources/profiles" \
  "$APP_BUNDLE/Contents/Resources/lib"

cp "$EXE_PATH" "$APP_BUNDLE/Contents/MacOS/SteaMetalApp"
chmod +x "$APP_BUNDLE/Contents/MacOS/SteaMetalApp"
strip -x "$APP_BUNDLE/Contents/MacOS/SteaMetalApp" || true
cp "$ASSETS_TMP/AppIcon.icns" "$APP_BUNDLE/Contents/Resources/AppIcon.icns"

if [[ -d "$RESOURCE_BUNDLE" ]]; then
  cp -R "$RESOURCE_BUNDLE" "$APP_BUNDLE/Contents/Resources/"
fi

if [[ -d "$ROOT_DIR/profiles" ]]; then
  cp "$ROOT_DIR"/profiles/*.toml "$APP_BUNDLE/Contents/Resources/profiles/" 2>/dev/null || true
fi

if [[ -f "$ROOT_DIR/THIRD_PARTY_LICENSES.md" ]]; then
  cp "$ROOT_DIR/THIRD_PARTY_LICENSES.md" "$APP_BUNDLE/Contents/Resources/"
fi

# Compile universal (x86_64 + arm64) libm4bench.dylib so DYLD_INSERT_LIBRARIES works on Rosetta 2 Wine games & native arm64 games
if [[ -f "$ROOT_DIR/bench/m4bench.m" ]]; then
  clang -arch x86_64 -arch arm64 -O3 -dynamiclib -fobjc-arc \
    -framework Foundation -framework QuartzCore -framework Metal \
    "$ROOT_DIR/bench/m4bench.m" \
    -o "$APP_BUNDLE/Contents/Resources/lib/libm4bench.dylib" 2>/dev/null || true
fi
if [[ ! -f "$APP_BUNDLE/Contents/Resources/lib/libm4bench.dylib" && -f "$HOME/.m4run/lib/libm4bench.dylib" ]]; then
  cp "$HOME/.m4run/lib/libm4bench.dylib" "$APP_BUNDLE/Contents/Resources/lib/libm4bench.dylib"
fi

cat > "$APP_BUNDLE/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>en</string>
  <key>CFBundleDisplayName</key>
  <string>SteaMetal</string>
  <key>CFBundleExecutable</key>
  <string>SteaMetalApp</string>
  <key>CFBundleIconFile</key>
  <string>AppIcon</string>
  <key>CFBundleIdentifier</key>
  <string>${BUNDLE_ID}</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
  <string>SteaMetal</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>${VERSION}</string>
  <key>CFBundleVersion</key>
  <string>${BUILD_VERSION}</string>
  <key>LSApplicationCategoryType</key>
  <string>public.app-category.games</string>
  <key>LSArchitecturePriority</key>
  <array>
    <string>arm64</string>
  </array>
  <key>LSMinimumSystemVersion</key>
  <string>14.0</string>
  <key>NSHighResolutionCapable</key>
  <true/>
  <key>NSHumanReadableCopyright</key>
  <string>Copyright 2026 Ananda Krishnan. MIT License.</string>
  <key>NSPrincipalClass</key>
  <string>NSApplication</string>
  <key>NSSupportsAutomaticGraphicsSwitching</key>
  <true/>
</dict>
</plist>
EOF

echo "==> [4/6] Codesigning SteaMetal.app (identity: ${SIGN_IDENTITY})..."
codesign --force --deep --sign "$SIGN_IDENTITY" "$APP_BUNDLE"
codesign --verify --deep --strict "$APP_BUNDLE"

echo "==> [5/6] Staging Retina Twin Silk Streams DMG volume..."
cp -R "$APP_BUNDLE" "$STAGING_DIR/SteaMetal.app"
ln -s /Applications "$STAGING_DIR/Applications"
mkdir -p "$STAGING_DIR/.background"
cp "$ASSETS_TMP/backdrop.tiff" "$STAGING_DIR/.background/backdrop.tiff"
cp "$ASSETS_TMP/AppIcon.icns" "$STAGING_DIR/.VolumeIcon.icns"

hdiutil create \
  -srcfolder "$STAGING_DIR" \
  -volname "SteaMetal" \
  -fs HFS+ \
  -fsargs "-c c=64,a=16,e=16" \
  -format UDRW \
  -ov \
  "$DMG_RW" >/dev/null

MOUNT_DIR="/Volumes/SteaMetal"
if [[ -d "$MOUNT_DIR" ]]; then
  hdiutil detach "$MOUNT_DIR" -force >/dev/null 2>&1 || true
fi

ATTACH_OUT="$(hdiutil attach -readwrite -noverify -noautoopen "$DMG_RW")"
DEV_NODE="$(echo "$ATTACH_OUT" | awk '/\/Volumes\/SteaMetal/ {print $1; exit}')"
if [[ -z "$DEV_NODE" ]]; then
  DEV_NODE="$(echo "$ATTACH_OUT" | awk '/Apple_HFS/ {print $1; exit}')"
fi

# Copy custom volume icon onto mounted RW volume and set Custom Icon bit cleanly
cp "$ASSETS_TMP/AppIcon.icns" "$MOUNT_DIR/.VolumeIcon.icns"
if command -v SetFile >/dev/null 2>&1; then
  SetFile -a C "$MOUNT_DIR" || true
  SetFile -a V "$MOUNT_DIR/.VolumeIcon.icns" || true
fi

# Configure exact 660x420 Finder icon layout aligned to Twin Silk Streams backdrop
if osascript <<'APPLESCRIPT' >/dev/null 2>&1
tell application "Finder"
  tell disk "SteaMetal"
    open
    delay 0.6
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set the bounds of container window to {240, 140, 900, 560}
    set viewOptions to the icon view options of container window
    set arrangement of viewOptions to not arranged
    set icon size of viewOptions to 122
    set text size of viewOptions to 12
    set background picture of viewOptions to file ".background:backdrop.tiff"
    set position of item "SteaMetal.app" of container window to {192, 181}
    set position of item "Applications" of container window to {468, 181}
    update without registering applications
    delay 0.8
    close
  end tell
end tell
APPLESCRIPT
then
  echo "  [+] Applied Retina Finder window geometry (660x420, icons at {192,181} & {468,181})."
else
  echo "  [warn] Finder AppleScript layout skipped (headless/non-interactive session); backdrop still bundled."
fi

sync
sleep 1
hdiutil detach "$DEV_NODE" >/dev/null 2>&1 || hdiutil detach "$MOUNT_DIR" -force >/dev/null 2>&1 || true

echo "==> [6/6] Compressing final UDZO DMG + SHA-256 checksum..."
hdiutil convert "$DMG_RW" -format UDZO -imagekey zlib-level=9 -o "$DMG_FINAL" >/dev/null
rm -f "$DMG_RW"
(cd "$BUILD_OUT" && shasum -a 256 "$(basename "$DMG_FINAL")" > "$(basename "$DMG_FINAL").sha256")

ls -lh "$APP_BUNDLE" "$DMG_FINAL" "${DMG_FINAL}.sha256"
cat "${DMG_FINAL}.sha256"
echo "==> Done: $DMG_FINAL"
