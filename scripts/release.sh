#!/bin/zsh
# Builds a Developer ID signed, notarised Avatar Mint and a notarised, styled DMG.
#
#   scripts/release.sh                 -> build/release/AvatarMint-<version>.dmg
#   scripts/release.sh --layout-only   -> unsigned-for-distribution DMG, to check the window design
#
# Signing and notarisation use an App Store Connect API key. The script reads
# ~/.appstoreconnect/avatarmint.env if it exists, otherwise ~/.appstoreconnect/kotube.env:
#   ASC_KEY_ID=...        the key's ID
#   ASC_ISSUER_ID=...     team keys only; leave out for an individual key
# The key file goes in ~/.appstoreconnect/private_keys as AuthKey_<id>.p8 or ApiKey_<id>.p8
set -euo pipefail
cd "$(dirname "$0")/.."

settings="$HOME/.appstoreconnect/avatarmint.env"
[[ -r "$settings" ]] || settings="$HOME/.appstoreconnect/kotube.env"
ASC_KEY_ID=$(grep -E '^ASC_KEY_ID=' "$settings" | cut -d= -f2- | tr -d '[:space:]"' || true)
ASC_ISSUER_ID=$(grep -E '^ASC_ISSUER_ID=' "$settings" | cut -d= -f2- | tr -d '[:space:]"' || true)
# Team keys download as AuthKey_<id>.p8, individual keys as ApiKey_<id>.p8.
key="$HOME/.appstoreconnect/private_keys/AuthKey_${ASC_KEY_ID}.p8"
[[ -r "$key" ]] || key="$HOME/.appstoreconnect/private_keys/ApiKey_${ASC_KEY_ID}.p8"
[[ -n "$ASC_KEY_ID" && -r "$key" ]] || { echo "API key not found: set ASC_KEY_ID in $settings and put the .p8 in ~/.appstoreconnect/private_keys"; exit 1; }
nauth=(--key "$key" --key-id "$ASC_KEY_ID")
if [[ -n "$ASC_ISSUER_ID" ]]; then
  xauth=(-allowProvisioningUpdates -authenticationKeyPath "$key" -authenticationKeyID "$ASC_KEY_ID" -authenticationKeyIssuerID "$ASC_ISSUER_ID")
  nauth+=(--issuer "$ASC_ISSUER_ID")
else
  # xcodebuild only takes team keys; with an individual key it signs with the account signed into Xcode.
  xauth=(-allowProvisioningUpdates)
fi
echo "Using API key from $(basename "$settings") ($([[ -n "$ASC_ISSUER_ID" ]] && echo team || echo individual) key)"

TEAM=$(grep -E '^DEVELOPMENT_TEAM' Config/Shared.xcconfig | cut -d= -f2 | tr -d ' ')
VERSION=$(grep -E '^MARKETING_VERSION' Config/Shared.xcconfig | cut -d= -f2 | tr -d ' ')
BUILD=$(date +%Y%m%d%H%M)
OUT=build/release
APPNAME="Avatar Mint"
LAYOUT_ONLY=$([[ "${1:-}" == "--layout-only" ]] && echo 1 || echo 0)
mkdir -p "$OUT"; find "$OUT" -mindepth 1 -maxdepth 1 ! -name "AvatarMint-*.dmg" -exec rm -rf {} +   # keep earlier releases

echo "== Archive $VERSION ($BUILD)"
~/Applications/xcodegen-dl/xcodegen/bin/xcodegen generate --quiet
xcodebuild -scheme AvatarMint -configuration Release -destination 'generic/platform=macOS' \
  -archivePath "$OUT/AvatarMint.xcarchive" CURRENT_PROJECT_VERSION="$BUILD" "${xauth[@]}" archive -quiet

if (( LAYOUT_ONLY )); then
  mkdir -p "$OUT/export"; ditto "$OUT/AvatarMint.xcarchive/Products/Applications/AvatarMint.app" "$OUT/export/$APPNAME.app"
  APP="$OUT/export/$APPNAME.app"
else
echo "== Export with Developer ID"
cat > "$OUT/ExportOptions.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>method</key><string>developer-id</string>
  <key>signingStyle</key><string>automatic</string>
  <key>teamID</key><string>$TEAM</string>
</dict></plist>
EOF
xcodebuild -exportArchive -archivePath "$OUT/AvatarMint.xcarchive" -exportPath "$OUT/export" \
  -exportOptionsPlist "$OUT/ExportOptions.plist" "${xauth[@]}" -quiet
mv "$OUT/export/AvatarMint.app" "$OUT/export/$APPNAME.app"
APP="$OUT/export/$APPNAME.app"
codesign --verify --deep --strict "$APP"
codesign -dvv "$APP" 2>&1 | grep -E '^Authority=Developer ID Application' >/dev/null || { echo "Not signed with Developer ID"; exit 1; }

echo "== Notarise the app"
ditto -c -k --keepParent "$APP" "$OUT/app.zip"
xcrun notarytool submit "$OUT/app.zip" "${nauth[@]}" --wait --timeout 30m
xcrun stapler staple "$APP"
fi

echo "== Build the DMG"
swift scripts/dmg-background.swift "$OUT"
tiffutil -cathidpicheck "$OUT/bg.png" "$OUT/bg@2x.png" -out "$OUT/background.tiff" >/dev/null
mkdir -p "$OUT/AvatarMint.iconset"
for s in 16 32 128 256 512; do
  cp App/Assets.xcassets/AppIcon.appiconset/icon_${s}.png "$OUT/AvatarMint.iconset/icon_${s}x${s}.png"
  cp App/Assets.xcassets/AppIcon.appiconset/icon_${s}@2x.png "$OUT/AvatarMint.iconset/icon_${s}x${s}@2x.png"
done
iconutil -c icns "$OUT/AvatarMint.iconset" -o "$OUT/VolumeIcon.icns"

STAGE="$OUT/stage"; mkdir -p "$STAGE/.background"
ditto "$APP" "$STAGE/$APPNAME.app"
ln -s /Applications "$STAGE/Applications"
cp "$OUT/background.tiff" "$STAGE/.background/background.tiff"

RW="$OUT/rw.dmg"
hdiutil create -quiet -srcfolder "$STAGE" -volname "$APPNAME" -fs HFS+ -format UDRW -size 80m "$RW"
MOUNT=$(hdiutil attach -readwrite -noverify -noautoopen "$RW" | grep -o '/Volumes/.*$')
# Finder can take a few seconds to notice a freshly mounted disk.
for _ in {1..30}; do
  [[ $(osascript -e "tell application \"Finder\" to exists disk \"$(basename "$MOUNT")\"") == true ]] && break
  sleep 0.5
done
osascript <<EOF
tell application "Finder"
  tell disk "$(basename "$MOUNT")"
    open
    set w to container window
    set current view of w to icon view
    set toolbar visible of w to false
    set statusbar visible of w to false
    set bounds of w to {200, 120, 860, 520}
    set o to icon view options of w
    set arrangement of o to not arranged
    set icon size of o to 128
    set text size of o to 13
    set background picture of o to file ".background:background.tiff"
    set position of item "$APPNAME.app" of w to {170, 180}
    set position of item "Applications" of w to {490, 180}
    update without registering applications
    delay 1
    close
  end tell
end tell
EOF
sync; sleep 1
# After Finder's layout pass, which drops these if they are set earlier.
cp "$OUT/VolumeIcon.icns" "$MOUNT/.VolumeIcon.icns"
xcrun SetFile -a C "$MOUNT"
xcrun SetFile -a E "$MOUNT/$APPNAME.app"   # hide ".app" in the window
sync
chflags hidden "$MOUNT/.background" "$MOUNT/.VolumeIcon.icns" 2>/dev/null || true
hdiutil detach -quiet "$MOUNT"
DMG="$OUT/AvatarMint-$VERSION.dmg"
hdiutil convert -quiet "$RW" -format ULFO -o "$DMG"
rm -f "$RW"

if (( LAYOUT_ONLY )); then scripts/clean-builds.sh; echo "Layout test: $DMG (not notarised)"; exit 0; fi

echo "== Notarise the DMG"
xcrun notarytool submit "$DMG" "${nauth[@]}" --wait --timeout 30m
xcrun stapler staple "$DMG"

echo "== Check"
spctl -a -vv -t exec "$APP"
spctl -a -vv -t open --context context:primary-signature "$DMG" || true
xcrun stapler validate "$DMG"
scripts/clean-builds.sh
echo "Done: $DMG"
