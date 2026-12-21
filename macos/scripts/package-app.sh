#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

configuration=release
scratch_path="${HANGLINE_MAC_BUILD_DIR:-.build}"
output_dir="${HANGLINE_MAC_OUTPUT_DIR:-dist}"
swift build --scratch-path "$scratch_path" -c "$configuration" --product HanglineMac
bin_dir="$(swift build --scratch-path "$scratch_path" -c "$configuration" --show-bin-path)"
app_dir="$output_dir/HanglineMac.app"
rm -rf "$app_dir"
mkdir -p "$app_dir/Contents/MacOS" "$app_dir/Contents/Resources"
cp "$bin_dir/HanglineMac" "$app_dir/Contents/MacOS/HanglineMac"
cp ../THIRD-PARTY-NOTICES.txt "$app_dir/Contents/Resources/"
chmod 755 "$app_dir/Contents/MacOS/HanglineMac"
cat > "$app_dir/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key><string>zh_CN</string>
    <key>CFBundleExecutable</key><string>HanglineMac</string>
    <key>CFBundleIdentifier</key><string>com.hangline.mac</string>
    <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
    <key>CFBundleName</key><string>Hangline Mac</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>0.1.0</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>LSUIElement</key><true/>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST
codesign --force --deep --sign - "$app_dir"
( cd "$output_dir" && ditto -c -k --keepParent HanglineMac.app HanglineMac-macOS.zip )
printf 'Built %s\n' "$app_dir"
