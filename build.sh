#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"
build_dir=$(mktemp -d "${TMPDIR:-/tmp}/screensylph.XXXXXX")
trap 'rm -rf "$build_dir"' EXIT
app="$build_dir/ScreenSylph.app"
mkdir -p "$app/Contents/MacOS"
xcrun swiftc -swift-version 5 -target "$(uname -m)-apple-macosx15.0" -O ScreenSylph/**/*.swift -o "$app/Contents/MacOS/ScreenSylph" -framework AppKit -framework AVFoundation -framework UniformTypeIdentifiers
cp ScreenSylph/Resources/Info.plist "$app/Contents/Info.plist"
xattr -cr "$app"
codesign --force --sign - "$app"
ditto "$app" "$PWD/ScreenSylph.app"
ditto -c -k --keepParent "$app" "$PWD/ScreenSylph.zip"
echo "已建立 $PWD/ScreenSylph.app"
