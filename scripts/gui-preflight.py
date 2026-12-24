#!/usr/bin/env python3
"""唯讀檢查已配置的 GUI runner，不啟動 App、不授權或建立隔離標記"""

import json
import os
from pathlib import Path
import platform
import subprocess
import sys


MARKER = Path('/Users/Shared/ScreenSylphUITestEnvironment.json')
ROOT = Path(__file__).resolve().parent.parent


def problems(system, marker, hostname, uid, console_uid, xcode, entrypoint):
    errors = []
    if system != 'Darwin':
        errors.append('需要 macOS')
    if not isinstance(marker, dict) or marker.get('kind') not in ('macos-vm', 'dedicated-mac'):
        errors.append('缺少有效的 VM／專用 Mac 管理者標記')
    # 主機名稱不分大小寫；VM 內 /bin/hostname 可能保留大寫，ProcessInfo 則為小寫
    marked = marker.get('hostname') if isinstance(marker, dict) else None
    if not isinstance(marked, str) or not hostname or marked.casefold() != hostname.casefold():
        errors.append('標記 hostname 與本機不符或無法讀取')
    if uid == 0 or console_uid != uid:
        errors.append('需以目前 console 登入使用者執行，不能使用 root')
    if not xcode.startswith('Xcode '):
        errors.append('目前工具鏈沒有可用的完整 Xcode')
    if not entrypoint:
        errors.append('缺少 foundation 的 scripts/test-xcode，先整合測試基礎')
    return errors


def output(command):
    try:
        result = subprocess.run(command, capture_output=True, text=True, timeout=15)
        return result.stdout.strip() if result.returncode == 0 else ''
    except (OSError, subprocess.TimeoutExpired):
        return ''


def main():
    if len(sys.argv) != 1:
        print('用法：python3 scripts/gui-preflight.py（唯讀，不接受覆寫環境的參數）', file=sys.stderr)
        return 2
    try:
        marker = json.loads(MARKER.read_text())
    except (OSError, ValueError):
        marker = None
    try:
        console_uid = Path('/dev/console').stat().st_uid
    except OSError:
        console_uid = None
    xcode = output(['/usr/bin/xcrun', 'xcodebuild', '-version'])
    errors = problems(platform.system(), marker, output(['/bin/hostname']),
                      os.getuid(), console_uid, xcode, (ROOT / 'scripts/test-xcode').is_file())
    print('macOS：' + (platform.mac_ver()[0] or '不可用'))
    print('架構：' + platform.machine())
    print('工具鏈：' + (xcode.replace('\n', ' / ') or '完整 Xcode 不可用'))
    for error in errors:
        print('BLOCKED：' + error)
    if not errors:
        print('配置檢查通過；尚未證明隔離、GUI 解鎖、權限、互斥或 UI 測試通過')
    print('本工具不啟動 GUI；實際執行前須完成 docs/qa/isolated-gui-runner.md 的人工驗收')
    return 2 if errors else 0


if __name__ == '__main__':
    sys.exit(main())
