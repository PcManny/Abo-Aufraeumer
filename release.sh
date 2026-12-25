#!/bin/bash
# Baut die App, signiert mit Developer ID (Hardened Runtime + Mail-Recht), lässt sie bei Apple beglaubigen
# und legt in „Installation/“ ab: ZIP, DMG (App links, Pfeil, Programme rechts, Anleitung dabei) und die Anleitung als PDF.
# Aufruf: ./release.sh            (installiert NICHT nach /Applications)
#         ./release.sh --install  (zusätzlich nach /Applications – vorher die App beenden)
set -euo pipefail
cd "$(dirname "$0")"
PROFILE="${NOTARY_PROFILE:-MacCleaner-Notar}"
# Zertifikat aus dem Anmelde-Schlüsselbund (das im System-Schlüsselbund fragt nach dem Admin-Passwort)
ID=$(security find-identity -v -p codesigning ~/Library/Keychains/login.keychain-db | awk '/Developer ID Application/ {print $2; exit}')
[[ -n "$ID" ]] || { echo "FEHLER: kein Zertifikat „Developer ID Application“ im Schlüsselbund"; exit 1; }
NAME="Werbung & Abos-Aufräumer in E-Mails"
ZIEL="Installation"
WORK=$(mktemp -d)
mkdir -p "$ZIEL"

./build.sh
APP="$WORK/$NAME.app"
ditto "$NAME.app" "$APP"

# Anleitung immer frisch erzeugen, damit nicht die alte ins DMG kommt
PDF="$ZIEL/Anleitung – Werbung & Abos-Aufräumer.pdf"
rm -f "$PDF"
"$APP/Contents/MacOS/AboAufraeumer" --anleitung-pdf "$PWD/$PDF"
[ -s "$PDF" ] || { echo "FEHLER: Anleitung-PDF nicht erzeugt"; exit 1; }

codesign --force --deep --options runtime --timestamp --entitlements Notar.entitlements --sign "$ID" "$APP"
codesign -v --strict "$APP"

echo "App wird bei Apple beglaubigt …"
ditto -c -k --keepParent "$APP" "$WORK/notar.zip"
xcrun notarytool submit "$WORK/notar.zip" --keychain-profile "$PROFILE" --wait | tee "$WORK/notar.log"
grep -q "status: Accepted" "$WORK/notar.log" || { echo "Beglaubigung fehlgeschlagen"; exit 1; }
xcrun stapler staple "$APP"
spctl -a -vv "$APP"

# ZIP
rm -f "$ZIEL/$NAME.zip"
(cd "$WORK" && ditto -c -k --keepParent "$NAME.app" "$NAME.zip")
cp "$WORK/$NAME.zip" "$ZIEL/"

# DMG-Hintergrund (Farbe passend zum Symbol) und DMG; make_dmg.sh beglaubigt das DMG selbst.
swift Tools/make_dmg_bg.swift "$WORK/dmg-background.png" C2459C
NOTARY_PROFILE="$PROFILE" Tools/make_dmg.sh "$APP" "$ZIEL/$NAME.dmg" "$WORK/dmg-background.png" "$PDF"

if [[ "${1:-}" == "--install" ]]; then
    rm -rf "/Applications/$NAME.app"
    ditto "$APP" "/Applications/$NAME.app"
    echo "Installiert in /Applications."
fi
rm -rf "$WORK"
echo "Fertig: $ZIEL/$NAME.dmg, $ZIEL/$NAME.zip und die Anleitung"
