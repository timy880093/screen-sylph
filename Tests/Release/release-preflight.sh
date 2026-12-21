#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h:h}"
fixture=$(mktemp -d "${TMPDIR:-/tmp}/screensylph-preflight.XXXXXX")
trap 'rm -rf "$fixture"' EXIT
mkdir -p "$fixture"/{scripts,config,bin}
cp scripts/release-preflight "$fixture/scripts/"
cp config/build.env "$fixture/config/"
print -r -- 'exit ${MOCK_SETUP:-0}' > "$fixture/scripts/worktree-setup"
print -r -- '#!/bin/zsh
exit ${MOCK_XCRUN:-0}' > "$fixture/bin/xcrun"
print -r -- '#!/bin/zsh
print -r -- "${MOCK_IDENTITY:-}"
exit ${MOCK_SECURITY:-0}' > "$fixture/bin/security"
print -r -- '#!/bin/zsh
print -r -- "${MOCK_DIRTY:-}"
exit ${MOCK_GIT:-0}' > "$fixture/bin/git"
chmod +x "$fixture/bin/"*
export PATH="$fixture/bin:$PATH"
export MOCK_IDENTITY='1) PRIVATE_HASH "Developer ID Application: PRIVATE_NAME (PRIVATE_TEAM)"'
unset SIGNING_IDENTITY
check() {
  local expected=$1 actual=0 output
  output=$(zsh "$fixture/scripts/release-preflight" 2>&1) || actual=$?
  [[ "$actual" == "$expected" ]] || { print -u2 "預期 $expected，實際 $actual：$output"; exit 1; }
  [[ "$output" != *PRIVATE_* ]] || { print -u2 '輸出洩漏 identity'; exit 1; }
}
check 0
MOCK_SETUP=1 check 1
MOCK_XCRUN=1 check 1
MOCK_IDENTITY='0 valid identities found' check 1
MOCK_SECURITY=1 check 1
SIGNING_IDENTITY='Developer ID Application: PRIVATE_NAME (PRIVATE_TEAM)' check 0
SIGNING_IDENTITY='Developer ID Application: missing' check 1
SIGNING_IDENTITY='Apple Development: wrong' check 1
MOCK_DIRTY='?? change' check 1
MOCK_GIT=1 check 1
source config/build.env
mkdir -p "$fixture/dist/$SS_APP_VERSION-$SS_BUILD_NUMBER"
check 1
print '✓ preflight 成功、阻擋與 identity 不外洩測試通過'
