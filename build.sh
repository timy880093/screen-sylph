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
# SS_DEV=1 產生獨立 Bundle ID 與設定網域的開發版，可與正式版並存安裝，測試換片不動正式選片
name=ScreenSylph${SS_DEV:+ Dev}
build_dir=$(mktemp -d "${TMPDIR:-/tmp}/screensylph.XXXXXX")
trap 'rm -rf "$build_dir"' EXIT
app="$build_dir/$name.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
zsh scripts/build-app-icon "$app/Contents/Resources/AppIcon.icns"
cp ScreenSylph/Resources/MenuBarTemplate*.png "$app/Contents/Resources/"
binaries=()
for arch in $archs; do
  xcrun --sdk macosx swiftc -sdk "$sdk" -swift-version "$SS_SWIFT_MODE" -target "$arch-apple-macosx$SS_MIN_MACOS" -O ScreenSylph/**/*.swift -o "$build_dir/$arch" -framework AppKit -framework AVFoundation -framework UniformTypeIdentifiers
  binaries+=("$build_dir/$arch")
done
xcrun lipo -create $binaries -output "$app/Contents/MacOS/ScreenSylph"
cp ScreenSylph/Resources/Info.plist "$app/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $SS_APP_VERSION" "$app/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $SS_BUILD_NUMBER" "$app/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :LSMinimumSystemVersion $SS_MIN_MACOS" "$app/Contents/Info.plist"
if [[ -n "${SS_DEV:-}" ]]; then
  /usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier local.timmy.mp4wallpaper.dev" "$app/Contents/Info.plist"
  /usr/libexec/PlistBuddy -c "Set :CFBundleName $name" -c "Set :CFBundleDisplayName $name" "$app/Contents/Info.plist"
fi
xattr -cr "$app"
codesign --force --sign - "$app"
zsh scripts/verify-artifact "$app" "$mode"
# 清除的範圍僅限指定輸出目錄內的本專案產物，避免 ditto 合併殘留檔案
rm -rf "$output/$name.app"
ditto "$app" "$output/$name.app"
echo "已建立 $output/$name.app（開發用 ad-hoc 簽章）"
