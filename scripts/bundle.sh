#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release
APP="dist/Luma.app"
SPARKLE_ROOT="$(mise where github:sparkle-project/Sparkle)"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/Frameworks" dist/Luma.iconset
cp "$(swift build -c release --show-bin-path)/Luma" "$APP/Contents/MacOS/Luma"
cp THIRD_PARTY_NOTICES.txt "$APP/Contents/Resources/THIRD_PARTY_NOTICES.txt"
ditto "$SPARKLE_ROOT/Sparkle.framework" "$APP/Contents/Frameworks/Sparkle.framework"
swift scripts/icon.swift dist/icon.png
for size in 16 32 128 256 512; do
  sips -z "$size" "$size" dist/icon.png --out "dist/Luma.iconset/icon_${size}x${size}.png" >/dev/null
  double=$((size * 2))
  sips -z "$double" "$double" dist/icon.png --out "dist/Luma.iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns dist/Luma.iconset -o "$APP/Contents/Resources/Luma.icns"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>Luma</string>
<key>CFBundleIdentifier</key><string>io.github.jatochnietdan.luma</string>
<key>CFBundleName</key><string>Luma</string>
<key>CFBundleDisplayName</key><string>Luma</string>
<key>CFBundleIconFile</key><string>Luma</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.1.3</string>
<key>CFBundleVersion</key><string>4</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>LSUIElement</key><true/>
<key>NSHighResolutionCapable</key><true/>
<key>NSAccessibilityUsageDescription</key><string>Luma reads app menus and runs the command you select.</string>
<key>SUFeedURL</key><string>https://raw.githubusercontent.com/JaTochNietDan/luma/main/appcast.xml</string>
<key>SUPublicEDKey</key><string>2kSdftds1g33vppmbkCYKtPuRR07IyBXQ+vxv2yoYKU=</string>
<key>SURequireSignedFeed</key><true/>
<key>SUVerifyUpdateBeforeExtraction</key><true/>
<key>SUEnableAutomaticChecks</key><true/>
<key>SUEnableSystemProfiling</key><false/>
</dict></plist>
PLIST
IDENTITY="${LUMA_SIGN_IDENTITY:--}"
SIGN_ARGS=(--force --sign "$IDENTITY" --options runtime)
if [[ "$IDENTITY" != "-" ]]; then SIGN_ARGS+=(--timestamp); fi
FRAMEWORK="$APP/Contents/Frameworks/Sparkle.framework"
for component in XPCServices/Installer.xpc XPCServices/Downloader.xpc Autoupdate Updater.app; do
  if [[ -e "$FRAMEWORK/Versions/B/$component" ]]; then
    codesign "${SIGN_ARGS[@]}" "$FRAMEWORK/Versions/B/$component"
  fi
done
codesign "${SIGN_ARGS[@]}" "$FRAMEWORK"
codesign "${SIGN_ARGS[@]}" "$APP"
codesign --verify --deep --strict "$APP"
"$APP/Contents/MacOS/Luma" --check-updater
echo "Built $APP"
