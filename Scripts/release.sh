#!/bin/bash
# Build an exported Developer ID app, notarized DMG, and signed Sparkle appcast.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
IDENTITY="${VOLANT_SIGNING_IDENTITY:-Developer ID Application: Mystic Coders, LLC (REMBT6JY4N)}"
PROFILE="${VOLANT_NOTARY_PROFILE:-volant}"
# Without an explicit key, use the App Store Connect API key kept in ~/.appstoreconnect
# (private_keys/AuthKey_<id>.p8 and issuer_id) whenever it is there, and the Keychain profile only
# without it. Reading the profile from the Keychain can work for the pre-build check and then fail for
# the submission minutes later, as it did for 0.3.26 when run from an agent session, while the key file
# reads the same every time.
ASC_DIR="${VOLANT_ASC_DIR:-$HOME/.appstoreconnect}"
ASC_KEY_ID="${VOLANT_NOTARY_KEY_ID:-SCV5964PL2}"
if [[ -z "${VOLANT_NOTARY_KEY:-}" && -f "$ASC_DIR/private_keys/AuthKey_$ASC_KEY_ID.p8" && -s "$ASC_DIR/issuer_id" ]]; then
  VOLANT_NOTARY_KEY="$ASC_DIR/private_keys/AuthKey_$ASC_KEY_ID.p8"
  VOLANT_NOTARY_KEY_ID="$ASC_KEY_ID"
  VOLANT_NOTARY_ISSUER="${VOLANT_NOTARY_ISSUER:-$(tr -d '[:space:]' < "$ASC_DIR/issuer_id")}"
  echo "Notarizing with App Store Connect key $ASC_KEY_ID from $ASC_DIR."
fi
if [[ -n "${VOLANT_NOTARY_KEY:-}" ]]; then
  : "${VOLANT_NOTARY_KEY_ID:?Set the App Store Connect key ID}"
  : "${VOLANT_NOTARY_ISSUER:?Set the App Store Connect issuer ID}"
  NOTARY_ARGS=(--key "$VOLANT_NOTARY_KEY" --key-id "$VOLANT_NOTARY_KEY_ID" --issuer "$VOLANT_NOTARY_ISSUER")
else
  NOTARY_ARGS=(--keychain-profile "$PROFILE")
fi
# Fail before building if Apple credentials are unavailable.
xcrun notarytool history "${NOTARY_ARGS[@]}" --output-format json > /dev/null
FEED="${VOLANT_UPDATE_FEED_URL:-https://usevolant.com/updates/appcast.xml}"
VOLANT_UPDATE_PUBLIC_KEY="${VOLANT_UPDATE_PUBLIC_KEY:-iygB/kS8RY5Jh1g/IkvPRHy47iXRWqFR71jJCz9oTgY=}"
export VOLANT_UPDATE_PUBLIC_KEY
python3 - <<'PY'
import base64, os
assert len(base64.b64decode(os.environ['VOLANT_UPDATE_PUBLIC_KEY'], validate=True)) == 32, 'Invalid Sparkle public key'
PY
[[ "$FEED" == https://* ]] || { echo 'Update feed must use HTTPS'; exit 1; }
VERSION="$(sed -n 's/.*MARKETING_VERSION: "\(.*\)"/\1/p' project.yml | head -1)"
OUT="${VOLANT_RELEASE_OUT:-$(mktemp -d "$ROOT/dist-release.XXXXXX")}"
mkdir -p "$OUT"
echo "Release output: $OUT"
xcodegen generate --quiet
xcodebuild -project Volant.xcodeproj -scheme Volant -configuration Release \
  -derivedDataPath "$ROOT/build" -archivePath "$OUT/Volant.xcarchive" archive \
  CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="$IDENTITY" DEVELOPMENT_TEAM=REMBT6JY4N \
  VOLANT_PROVISIONING_PROFILE="Volant Developer ID" VOLANT_WEATHER_PROVISIONING_PROFILE="Volant mobile weather Developer ID" \
  VOLANT_UPDATE_PUBLIC_KEY="$VOLANT_UPDATE_PUBLIC_KEY" VOLANT_UPDATE_FEED_URL="$FEED" \
  OTHER_CODE_SIGN_FLAGS="--timestamp --options runtime" > "$OUT/archive.log" 2>&1
# Export re-signs Sparkle's nested tools and XPC services, not just the framework.
xcodebuild -exportArchive -archivePath "$OUT/Volant.xcarchive" \
  -exportPath "$OUT/export" -exportOptionsPlist Scripts/ExportOptions.plist > "$OUT/export.log" 2>&1
APP="$OUT/export/Volant.app"
codesign --verify --deep --strict --verbose=2 "$APP"
codesign -d --entitlements - --xml "$APP" > "$OUT/entitlements.plist" 2>/dev/null
python3 - "$OUT/entitlements.plist" <<'PY'
import plistlib, sys
with open(sys.argv[1], 'rb') as f: ent = plistlib.load(f)
assert ent.get('com.apple.security.app-sandbox') is True
assert not ent.get('com.apple.security.get-task-allow')
assert not ent.get('com.apple.security.network.client')
assert not ent.get('com.apple.security.network.server')
assert set(ent.get('com.apple.security.temporary-exception.apple-events', [])) <= {'com.apple.loginwindow', 'com.apple.systemevents', 'com.apple.Safari', 'com.apple.SafariTechnologyPreview', 'com.google.Chrome', 'com.brave.Browser', 'com.brave.Browser.origin', 'com.vivaldi.Vivaldi', 'com.microsoft.edgemac', 'company.thebrowser.Browser', 'org.chromium.Chromium'}
assert ent.get('com.apple.developer.ubiquity-kvstore-identifier') == 'REMBT6JY4N.com.mysticcoders.volant'
assert ent.get('com.apple.developer.icloud-container-identifiers') == ['iCloud.com.mysticcoders.volant']
assert ent.get('com.apple.developer.ubiquity-container-identifiers') == ['iCloud.com.mysticcoders.volant']
assert ent.get('com.apple.developer.icloud-container-environment') == 'Production'
PY
test -f "$APP/Contents/embedded.provisionprofile"
# The weather helper alone has network access beside the other network helpers, plus WeatherKit.
WEATHER="$APP/Contents/XPCServices/VolantWeatherHost.xpc"
test -f "$WEATHER/Contents/embedded.provisionprofile"
codesign -d --entitlements - --xml "$WEATHER" > "$OUT/weather-entitlements.plist" 2>/dev/null
python3 - "$OUT/weather-entitlements.plist" <<'PY'
import plistlib, sys
with open(sys.argv[1], 'rb') as f: ent = plistlib.load(f)
granted = {key for key, value in ent.items() if value is True}
assert granted == {'com.apple.security.app-sandbox', 'com.apple.security.network.client', 'com.apple.developer.weatherkit'}, granted
PY
# Parakeet's two helpers (ADR 0015): the model helper downloads with network access and the app group;
# the speech helper runs the model with the app group and no network.
for helper in ModelHost:network SpeechHost:none; do
  name="${helper%%:*}"
  codesign -d --entitlements - --xml "$APP/Contents/XPCServices/Volant$name.xpc" > "$OUT/$name-entitlements.plist" 2>/dev/null
  python3 - "$OUT/$name-entitlements.plist" "${helper##*:}" <<'PY'
import plistlib, sys
with open(sys.argv[1], 'rb') as f: ent = plistlib.load(f)
granted = {key for key, value in ent.items() if value is True}
expected = {'com.apple.security.app-sandbox'} | ({'com.apple.security.network.client'} if sys.argv[2] == 'network' else set())
assert granted == expected, granted
assert ent.get('com.apple.security.application-groups') == ['REMBT6JY4N.com.mysticcoders.volant'], ent.get('com.apple.security.application-groups')
PY
done
codesign -dvvv "$APP" 2> "$OUT/signature.txt"
grep -q 'Authority=Developer ID Application' "$OUT/signature.txt"
ditto -c -k --keepParent "$APP" "$OUT/notarize.zip"
xcrun notarytool submit "$OUT/notarize.zip" "${NOTARY_ARGS[@]}" --wait --timeout 30m
xcrun stapler staple "$APP"
xcrun stapler validate "$APP"
mkdir "$OUT/dmg" "$OUT/updates"
ditto "$APP" "$OUT/dmg/Volant.app"
ln -s /Applications "$OUT/dmg/Applications"
DMG="$OUT/updates/Volant-$VERSION.dmg"
# LZMA (ULMO, macOS 10.15 and later) rather than zlib: Cloudflare Workers serves assets of at most
# 25 MiB, and 0.4.8's zlib DMG was 25.6 MiB. Fail here, before notarizing, if a DMG is still too large.
hdiutil create -volname Volant -srcfolder "$OUT/dmg" -ov -format ULMO "$DMG"
SIZE="$(stat -f %z "$DMG")"
(( SIZE <= 25 * 1024 * 1024 )) || { echo "DMG is $SIZE bytes; Cloudflare Workers serves at most 25 MiB" >&2; exit 1; }
codesign --force --sign "$IDENTITY" --timestamp "$DMG"
xcrun notarytool submit "$DMG" "${NOTARY_ARGS[@]}" --wait --timeout 30m
xcrun stapler staple "$DMG"
xcrun stapler validate "$DMG"
spctl --assess --type execute --verbose=2 "$APP"
spctl --assess --type open --context context:primary-signature --verbose=2 "$DMG"
SPARKLE_BIN="$ROOT/build/SourcePackages/artifacts/sparkle/Sparkle/bin"
"$SPARKLE_BIN/generate_appcast" --account volant --download-url-prefix "${FEED%/*}/" "$OUT/updates"
"$SPARKLE_BIN/sign_update" --account volant "$OUT/updates/appcast.xml"
"$SPARKLE_BIN/sign_update" --account volant --verify "$OUT/updates/appcast.xml"
(cd "$OUT/updates" && shasum -a 256 "Volant-$VERSION.dmg") > "$OUT/updates/SHA256SUMS"
echo "Validated release assets: $OUT/updates (not published)"
