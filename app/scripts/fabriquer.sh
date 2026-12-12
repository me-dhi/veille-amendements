#!/bin/bash
# Fabrique « Veille amendements.app » et le .dmg. À lancer sur macOS (GitHub Actions ou Mac avec Xcode).
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${VERSION:-1.0.0}"
NOM="Veille amendements"
APP="build/$NOM.app"

rm -rf build
swift build -c release --arch arm64
BIN="$(swift build -c release --arch arm64 --show-bin-path)/VeilleAmendements"

mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/VeilleAmendements"
sed "s/__VERSION__/$VERSION/g" Resources/Info.plist > "$APP/Contents/Info.plist"

# Icône : PNG 1024 px → .icns
ICONSET="build/AppIcon.iconset"
mkdir -p "$ICONSET"
for t in 16 32 128 256 512; do
  sips -z $t $t Resources/AppIcon.png --out "$ICONSET/icon_${t}x${t}.png" >/dev/null
  d=$((t * 2))
  sips -z $d $d Resources/AppIcon.png --out "$ICONSET/icon_${t}x${t}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

# Signature « ad hoc » (gratuite, sans compte développeur Apple)
codesign --force --deep --sign - "$APP"

# Image disque avec raccourci vers Applications
mkdir -p build/dmg
cp -R "$APP" build/dmg/
ln -s /Applications build/dmg/Applications
hdiutil create -volname "$NOM" -srcfolder build/dmg -ov -format UDZO build/VeilleAmendements.dmg
echo "✓ build/VeilleAmendements.dmg"
