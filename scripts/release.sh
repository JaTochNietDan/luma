#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
: "${LUMA_SIGN_IDENTITY:?Set your Developer ID signing identity}"
: "${LUMA_NOTARY_KEY:?Set the path to your App Store Connect .p8 key}"
: "${LUMA_NOTARY_KEY_ID:?Set your API key ID}"
: "${LUMA_NOTARY_ISSUER:?Set your API issuer ID}"
: "${LUMA_SPARKLE_KEY:?Set the path to your Sparkle private key}"
mise run bundle
APP="dist/Luma.app"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$APP/Contents/Info.plist")"
mkdir -p dist/notary dist/updates
ARCHIVE="dist/updates/Luma-${VERSION}-arm64.zip"
ditto -c -k --sequesterRsrc --keepParent "$APP" dist/notary/Luma.zip
xcrun notarytool submit dist/notary/Luma.zip --key "$LUMA_NOTARY_KEY" --key-id "$LUMA_NOTARY_KEY_ID" --issuer "$LUMA_NOTARY_ISSUER" --wait --output-format json > dist/notary/result.json
python3 - <<'PY'
import json
result = json.load(open('dist/notary/result.json'))
print('Notarization:', result.get('status'), result.get('id'))
if result.get('status') != 'Accepted':
    raise SystemExit('Notarization failed. Inspect the submission log before publishing.')
PY
xcrun stapler staple "$APP"
xcrun stapler validate "$APP"
codesign --verify --deep --strict "$APP"
spctl --assess --type execute --verbose "$APP"
ditto -c -k --sequesterRsrc --keepParent "$APP" "$ARCHIVE"
SPARKLE_ROOT="$(mise where github:sparkle-project/Sparkle)"
# Regenerate the single-current-version feed; do not retain stale delta references.
rm -f dist/updates/appcast.xml
"$SPARKLE_ROOT/bin/generate_appcast" --ed-key-file "$LUMA_SPARKLE_KEY" --maximum-versions 1 --maximum-deltas 0 --download-url-prefix "https://github.com/JaTochNietDan/luma/releases/download/v${VERSION}/" dist/updates
"$SPARKLE_ROOT/bin/sign_update" --verify --ed-key-file "$LUMA_SPARKLE_KEY" dist/updates/appcast.xml
shasum -a 256 "$ARCHIVE" > "$ARCHIVE.sha256"
echo "Ready: $ARCHIVE"
echo "Publish the archive first, then commit dist/updates/appcast.xml as appcast.xml."
