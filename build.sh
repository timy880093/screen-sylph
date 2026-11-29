#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"
build_dir=$(mktemp -d "${TMPDIR:-/tmp}/screensylph.XXXXXX")
trap 'rm -rf "$build_dir"' EXIT
app="$build_dir/ScreenSylph.app"
mkdir -p "$app/Contents/MacOS"
xcrun swiftc -swift-version 5 -target "$(uname -m)-apple-macosx15.0" -O Source/main.swift -o "$app/Contents/MacOS/ScreenSylph" -framework AppKit -framework AVFoundation -framework UniformTypeIdentifiers
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>ScreenSylph</string>
<key>CFBundleIdentifier</key><string>local.timmy.mp4wallpaper</string>
<key>CFBundleName</key><string>ScreenSylph</string>
<key>CFBundleDisplayName</key><string>ScreenSylph</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSUIElement</key><true/>
<key>LSMinimumSystemVersion</key><string>15.0</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
xattr -cr "$app"
codesign --force --sign - "$app"
ditto "$app" "$PWD/ScreenSylph.app"
ditto -c -k --keepParent "$app" "$PWD/ScreenSylph.zip"
echo "已建立 $PWD/ScreenSylph.app"
