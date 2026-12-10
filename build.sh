#!/bin/zsh
# Baut "Werbung & Abos-Aufräumer in E-Mails.app" in diesem Ordner.
set -e
cd "$(dirname "$0")"
swift build -c release
APP="Werbung & Abos-Aufräumer in E-Mails.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/de.lproj"
cp .build/release/AboAufraeumer "$APP/Contents/MacOS/AboAufraeumer"

# App-Symbol aus Icon/AppIcon.png (neu zeichnen: swift Icon/make_icon.swift Icon/AppIcon.png)
ICONSET="$(mktemp -d)/AppIcon.iconset"
mkdir -p "$ICONSET"
for s in 16 32 128 256 512; do
  sips -z $s $s Icon/AppIcon.png --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
  sips -z $((s*2)) $((s*2)) Icon/AppIcon.png --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key><string>de</string>
  <key>CFBundleLocalizations</key><array><string>de</string></array>
  <key>CFBundleName</key><string>Werbung &amp; Abos-Aufräumer in E-Mails</string>
  <key>CFBundleDisplayName</key><string>Werbung &amp; Abos-Aufräumer in E-Mails</string>
  <key>CFBundleIdentifier</key><string>io.github.pcmanny.abo-aufraeumer</string>
  <key>CFBundleExecutable</key><string>AboAufraeumer</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleShortVersionString</key><string>1.1.1</string>
  <key>CFBundleVersion</key><string>3</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.productivity</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSHumanReadableCopyright</key><string>© 2026 PcManny</string>
  <key>NSAppleEventsUsageDescription</key><string>Die App liest deinen Eingang in Apple Mail, verschiebt ausgewählte Werbemails in den Papierkorb und sendet Abmelde-Mails.</string>
</dict>
</plist>
PLIST
codesign --force --sign - "$APP"
echo "Fertig: $PWD/$APP"
