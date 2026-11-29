#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"
source config/build.env
mode=${1:-native}
[[ $# -le 2 && "$mode" == (native|universal) ]] || { print -u2 '用法：zsh build.sh [native|universal] [輸出目錄]'; exit 1; }
output=${2:-$PWD}
mkdir -p "$output"
output=${output:A}
sdk=$(xcrun --sdk macosx --show-sdk-path)
archs=("$(uname -m)")
[[ "$mode" == universal ]] && archs=(${=SS_RELEASE_ARCHS})
build_dir=$(mktemp -d "${TMPDIR:-/tmp}/screensylph.XXXXXX")
trap 'rm -rf "$build_dir"' EXIT
app="$build_dir/ScreenSylph.app"
mkdir -p "$app/Contents/MacOS"
binaries=()
for arch in $archs; do
  xcrun --sdk macosx swiftc -sdk "$sdk" -swift-version "$SS_SWIFT_MODE" -target "$arch-apple-macosx$SS_MIN_MACOS" -O Source/main.swift -o "$build_dir/$arch" -framework AppKit -framework AVFoundation -framework UniformTypeIdentifiers
  binaries+=("$build_dir/$arch")
done
xcrun lipo -create $binaries -output "$app/Contents/MacOS/ScreenSylph"
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>ScreenSylph</string>
<key>CFBundleIdentifier</key><string>local.timmy.mp4wallpaper</string>
<key>CFBundleName</key><string>ScreenSylph</string>
<key>CFBundleDisplayName</key><string>ScreenSylph</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$SS_APP_VERSION</string>
<key>CFBundleVersion</key><string>$SS_BUILD_NUMBER</string>
<key>LSUIElement</key><true/>
<key>LSMinimumSystemVersion</key><string>$SS_MIN_MACOS</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
xattr -cr "$app"
codesign --force --sign - "$app"
zsh scripts/verify-artifact "$app" "$mode"
# 清除的範圍僅限指定輸出目錄內的本專案產物，避免 ditto 合併殘留檔案
rm -rf "$output/ScreenSylph.app"
ditto "$app" "$output/ScreenSylph.app"
echo "已建立 $output/ScreenSylph.app（開發用 ad-hoc 簽章）"
