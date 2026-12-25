#!/bin/zsh
# 以假工具驗證未公證封裝的拒絕條件與步驟順序，不建置、不掛載、不簽章
set -euo pipefail
cd "${0:A:h:h:h}"
fixture=$(mktemp -d "${TMPDIR:-/tmp}/screensylph-unnotarized.XXXXXX")
fixture=${fixture:A}
trap 'rm -rf "$fixture"' EXIT
mkdir -p "$fixture"/{scripts,config,bin}
cp scripts/package-unnotarized "$fixture/scripts/"
cp config/build.env "$fixture/config/"
print -r -- 'print -r -- "worktree-setup $*" >> "$MOCK_LOG"' > "$fixture/scripts/worktree-setup"
print -r -- 'print -r -- "build.sh $*" >> "$MOCK_LOG"; mkdir -p "$2/ScreenSylph.app"' > "$fixture/build.sh"
print -r -- 'print -r -- "package-dmg $*" >> "$MOCK_LOG"; : > "$2"' > "$fixture/scripts/package-dmg"
print -r -- '#!/bin/zsh
[[ "$1" == status ]] && { print -r -- "${MOCK_DIRTY:-}"; exit 0; }
print -r -- fixed-commit' > "$fixture/bin/git"
print -r -- '#!/bin/zsh
print -r -- "digest  $3"' > "$fixture/bin/shasum"
chmod +x "$fixture/bin/"*
export PATH="$fixture/bin:$PATH"
export MOCK_LOG="$fixture/calls.log"
source config/build.env
release_dir="$fixture/dist/unnotarized-$SS_APP_VERSION-$SS_BUILD_NUMBER"
run() {
  local expected=$1 actual=0 output
  output=$(cd "$fixture" && zsh scripts/package-unnotarized "${@:2}" 2>&1) || actual=$?
  [[ "$actual" == "$expected" ]] || { print -u2 "預期 $expected，實際 $actual：$output"; exit 1; }
}
refused() {
  [[ ! -e "$fixture/dist" ]] || { print -u2 '拒絕時不應產生 dist'; exit 1; }
}
run 1 extra-argument
refused
MOCK_DIRTY='?? local' run 1
refused
SS_DEV=1 run 1
refused
mkdir -p "$release_dir"
run 1
[[ ! -e "$release_dir/ScreenSylph.app" ]] || { print -u2 '既有目錄不應被覆寫'; exit 1; }
rm -rf "$fixture/dist"

run 0
calls=$(cat "$MOCK_LOG")
expected_build="build.sh universal $release_dir"
expected_dmg="package-dmg $release_dir/ScreenSylph.app $release_dir/ScreenSylph-$SS_APP_VERSION-$SS_BUILD_NUMBER-unnotarized.dmg"
[[ "$calls" == *"$expected_build"* ]] || { print -u2 "缺少建置呼叫：$calls"; exit 1; }
[[ "$calls" == *"$expected_dmg"* ]] || { print -u2 "封裝參數不符：$calls"; exit 1; }
[[ -f "$release_dir/SHA256SUMS" ]] || { print -u2 '缺少 SHA256SUMS'; exit 1; }
[[ "$(cat "$release_dir/build-info.txt")" == *fixed-commit* && "$(cat "$release_dir/build-info.txt")" == *未公證* ]] || { print -u2 'build-info 缺少 commit 或未公證標記'; exit 1; }
print '✓ 未公證封裝的拒絕條件與步驟順序通過'
