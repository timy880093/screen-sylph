#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h:h}"
app=${1:-build/compatibility/ScreenSylph.app}
app=${app:A}
zsh scripts/verify-artifact "$app" universal
mkdir -p build
test_dir=$(mktemp -d "$PWD/build/release-tests.XXXXXX")
mounted=0
cleanup() {
  if (( mounted )); then
    hdiutil detach "$test_dir/mount" || return 1
  fi
  rm -rf "$test_dir"
}
trap cleanup EXIT
expect_failure() {
  local message=$1
  shift
  if "$@" > "$test_dir/error.log" 2>&1; then
    print -u2 "預期失敗卻成功：$*"
    exit 1
  fi
  grep -F -- "$message" "$test_dir/error.log" >/dev/null || { cat "$test_dir/error.log"; exit 1; }
}
iconutil -c iconset "$app/Contents/Resources/AppIcon.icns" -o "$test_dir/AppIcon.iconset"
for size in 16 32 128 256 512; do
  for scale in 1 2; do
    suffix=""
    if (( scale == 2 )); then suffix="@2x"; fi
    png="$test_dir/AppIcon.iconset/icon_${size}x${size}${suffix}.png"
    pixels=$((size * scale))
    sips -g pixelWidth -g pixelHeight "$png" | awk -v n="$pixels" '
      /pixelWidth:|pixelHeight:/ && $2 == n { count++ }
      END { exit count != 2 }' || { print -u2 "圖示尺寸錯誤：$png"; exit 1; }
  done
done
expect_failure '用法' zsh build.sh invalid
expect_failure 'SIGNING_IDENTITY' env -u SIGNING_IDENTITY -u NOTARY_PROFILE zsh scripts/release
expect_failure 'NOTARY_PROFILE' env -u NOTARY_PROFILE SIGNING_IDENTITY='Developer ID Application: test' zsh scripts/release
expect_failure '必須使用 Developer ID' env SIGNING_IDENTITY=- NOTARY_PROFILE=test zsh scripts/release
expect_failure '沒有指定的有效簽章憑證' env SIGNING_IDENTITY='Developer ID Application: ScreenSylph Test Missing Identity' NOTARY_PROFILE=test zsh scripts/release
expect_failure 'requirement' zsh scripts/verify-artifact "$app" universal release
expect_failure '無效的驗證模式' zsh scripts/verify-artifact "$app" universal invalid
expect_failure '開發版不得作為發布產物' env SS_DEV=1 zsh scripts/verify-artifact "$app" universal release

bad="$test_dir/Bad.app"
ditto "$app" "$bad"
/usr/libexec/PlistBuddy -c 'Set :CFBundleIdentifier invalid.test' "$bad/Contents/Info.plist"
expect_failure 'CFBundleIdentifier 不符' zsh scripts/verify-artifact "$bad" universal
/usr/libexec/PlistBuddy -c 'Set :CFBundleIdentifier local.timmy.mp4wallpaper' "$bad/Contents/Info.plist"
/usr/libexec/PlistBuddy -c 'Set :LSMinimumSystemVersion 26.0' "$bad/Contents/Info.plist"
expect_failure 'LSMinimumSystemVersion 不符' zsh scripts/verify-artifact "$bad" universal
rm -rf "$bad"
ditto "$app" "$bad"
xcrun lipo "$bad/Contents/MacOS/ScreenSylph" -thin arm64 -output "$test_dir/thin"
mv "$test_dir/thin" "$bad/Contents/MacOS/ScreenSylph"
expect_failure '架構不符' zsh scripts/verify-artifact "$bad" universal
rm -rf "$bad"
ditto "$app" "$bad"
xcrun vtool -set-build-version macos 26.0 26.2 -replace -output "$test_dir/new-minos" "$bad/Contents/MacOS/ScreenSylph"
mv "$test_dir/new-minos" "$bad/Contents/MacOS/ScreenSylph"
expect_failure '最低版本不符' zsh scripts/verify-artifact "$bad" universal
rm -rf "$bad"
ditto "$app" "$bad"
print 'tampered' >> "$bad/Contents/MacOS/ScreenSylph"
expect_failure '' zsh scripts/verify-artifact "$bad" universal

zsh scripts/package-dmg "$app" "$test_dir/test.dmg"
before=$(shasum -a 256 "$test_dir/test.dmg")
expect_failure '不存在的 .dmg' zsh scripts/package-dmg "$app" "$test_dir/test.dmg"
[[ "$before" == "$(shasum -a 256 "$test_dir/test.dmg")" ]]
mkdir "$test_dir/mount"
hdiutil attach -nobrowse -readonly -mountpoint "$test_dir/mount" "$test_dir/test.dmg"
mounted=1
[[ -d "$test_dir/mount/ScreenSylph.app" ]]
[[ "$(readlink "$test_dir/mount/Applications")" == /Applications ]]
zsh scripts/verify-artifact "$test_dir/mount/ScreenSylph.app" universal
ditto "$test_dir/mount/ScreenSylph.app" "$test_dir/Installed.app"
hdiutil detach "$test_dir/mount"
mounted=0
zsh scripts/verify-artifact "$test_dir/Installed.app" universal
print '✓ 發布失敗路徑、DMG 封裝與複製後產物測試通過；未驗證正式簽章、公證或 GUI'
