#!/bin/sh
# Baut OpenDock.app (SwiftUI-Oberfläche + Kern + Gerätewerkzeuge + Lizenzen + Quelltexte)
# und ein DMG zum Weitergeben. Voraussetzung: Xcode-Werkzeuge, Rust, Homebrew mit
#   brew install libimobiledevice ideviceinstaller
# Aufruf aus dem Projektordner:  packaging/macos/bundle.sh
set -eu
cd "$(dirname "$0")/../.."
ROOT=$(pwd)
DIST="$ROOT/dist"
APP="$DIST/OpenDock.app"
C="$APP/Contents"

echo "1/6 Kern und Oberfläche bauen"
cargo build --release
UI="$ROOT/target/release/swift-ui/release/OpenDockUI"
[ -x "$UI" ] || { echo "SwiftUI-Oberfläche fehlt ($UI)"; exit 1; }

echo "2/6 Programmpaket anlegen"
rm -rf "$APP"
mkdir -p "$C/MacOS" "$C/Resources/bin" "$C/Resources/tools" "$C/Resources/licenses" "$C/Frameworks"
cp "$UI" "$C/MacOS/OpenDockUI"
cp "$ROOT/target/release/opendock" "$C/Resources/bin/opendock"
cp "$ROOT/LICENSE" "$ROOT/THIRD_PARTY_LICENSES.md" "$C/Resources/"
VERSION=$(sed -n 's/^version = "\(.*\)"/\1/p' Cargo.toml | head -1)
cat > "$C/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>OpenDock</string>
  <key>CFBundleDisplayName</key><string>OpenDock</string>
  <key>CFBundleIdentifier</key><string>org.opendock.OpenDock</string>
  <key>CFBundleExecutable</key><string>OpenDockUI</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>NSHumanReadableCopyright</key><string>GPL-3.0-or-later</string>
  <key>NSLocalNetworkUsageDescription</key><string>OpenDock sucht iPhones im WLAN, um sie zu sichern.</string>
  <key>NSBonjourServices</key><array><string>_apple-mobdev2._tcp</string></array>
</dict></plist>
EOF

# App-Symbol (.icns) aus der Vorlage assets/org.opendock.OpenDock.png
ICONSET="$DIST/AppIcon.iconset"
rm -rf "$ICONSET" && mkdir -p "$ICONSET"
for s in 16 32 128 256 512; do
    sips -z $s $s "$ROOT/assets/org.opendock.OpenDock.png" --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
    d=$((s * 2))
    sips -z $d $d "$ROOT/assets/org.opendock.OpenDock.png" --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$C/Resources/AppIcon.icns"
rm -rf "$ICONSET"

echo "3/6 Gerätewerkzeuge und Bibliotheken übernehmen"
BREW=$(brew --prefix)
for t in idevice_id ideviceinfo idevicebackup2 idevicepair ideviceinstaller; do
    cp "$BREW/bin/$t" "$C/Resources/tools/$t"
done
# Alle Homebrew-Bibliotheken einsammeln, von denen die Werkzeuge abhängen (rekursiv)
collect() {
    otool -L "$1" | awk 'NR>1 {print $1}' | grep "^$BREW" || true
}
todo=$(for f in "$C/Resources/tools/"*; do collect "$f"; done | sort -u)
while [ -n "$todo" ]; do
    next=""
    for lib in $todo; do
        name=$(basename "$lib")
        [ -f "$C/Frameworks/$name" ] && continue
        cp "$(realpath "$lib")" "$C/Frameworks/$name"
        chmod u+w "$C/Frameworks/$name"
        next="$next $(collect "$lib")"
    done
    todo=$(echo "$next" | tr ' ' '\n' | sort -u | grep . || true)
done
# Verweise auf die mitgelieferten Bibliotheken umbiegen
fix() { # fix <datei> <präfix>
    for lib in $(collect "$1"); do
        install_name_tool -change "$lib" "$2/$(basename "$lib")" "$1" 2>/dev/null
    done
}
for f in "$C/Resources/tools/"*; do fix "$f" "@executable_path/../../Frameworks"; done
for f in "$C/Frameworks/"*.dylib; do
    install_name_tool -id "@rpath/$(basename "$f")" "$f" 2>/dev/null
    fix "$f" "@loader_path"
done

echo "4/6 Lizenztexte der Bibliotheken"
for formula in libtatsu libplist libimobiledevice-glue libusbmuxd libimobiledevice ideviceinstaller libzip openssl@3; do
    dir="$BREW/opt/$formula"
    [ -d "$dir" ] || continue
    mkdir -p "$C/Resources/licenses/$formula"
    find "$dir/" -maxdepth 1 \( -iname 'COPYING*' -o -iname 'LICENSE*' -o -iname 'NOTICE*' \) -exec cp {} "$C/Resources/licenses/$formula/" \;
done

echo "5/6 Signieren (ad hoc; für die Weitergabe mit eigener Developer-ID ersetzen)"
codesign --force --sign - "$C/Frameworks/"*.dylib "$C/Resources/tools/"* "$C/Resources/bin/opendock"
codesign --force --sign - "$APP"

echo "6/6 Quelltexte und DMG"
sh "$ROOT/packaging/fetch-sources.sh" "$DIST/sources"
rm -f "$DIST/OpenDock-$VERSION.dmg"
STAGE="$DIST/dmg"
rm -rf "$STAGE" && mkdir -p "$STAGE"
cp -R "$APP" "$STAGE/"
cp -R "$DIST/sources" "$STAGE/Quelltexte"
ln -s /Applications "$STAGE/Programme"
hdiutil create -volname OpenDock -srcfolder "$STAGE" -ov -format UDZO "$DIST/OpenDock-$VERSION.dmg" >/dev/null
rm -rf "$STAGE"
echo "Fertig: $DIST/OpenDock-$VERSION.dmg"
