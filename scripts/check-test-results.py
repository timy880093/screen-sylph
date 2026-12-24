#!/usr/bin/env python3
"""核對 xcresulttool get test-results 的 summary 與 tests JSON"""

import json
import sys


REQUIRED_SUITES = {
    'Unit': {'AppStateTests', 'SettingsStoreTests', 'LoginItemTests'},
    'Integration': {'MediaIntegrationTests', 'VideoPreviewTests'},
    'IntegrationGUI': {'PlaybackWindowIntegrationTests'},
    'UI': {'MenuBarUITests'},
}


def walk(nodes):
    for node in nodes:
        yield node
        yield from walk(node.get('children', []))


def check(plan, summary, tests):
    if (summary['totalTestCount'] <= 0 or summary['skippedTests'] != 0
            or summary['failedTests'] != 0 or summary['result'] != 'Passed'):
        raise ValueError('測試結果包含零案例、跳過或未通過，請檢查 xcresult')

    executed = set()
    for node in walk(tests['testNodes']):
        if node.get('nodeType') != 'Test Suite':
            continue
        cases = [child for child in walk(node.get('children', []))
                 if child.get('nodeType') == 'Test Case']
        if cases and all(case.get('result') == 'Passed' for case in cases):
            executed.add(node['name'])
    missing = REQUIRED_SUITES[plan] - executed
    if missing:
        raise ValueError('必要 suite 未完整執行成功：' + ', '.join(sorted(missing)))
    return summary['totalTestCount']


def main():
    if len(sys.argv) != 4 or sys.argv[1] not in REQUIRED_SUITES:
        sys.exit('用法：check-test-results.py [Unit|Integration|IntegrationGUI|UI] summary.json tests.json')
    try:
        with open(sys.argv[2]) as source:
            summary = json.load(source)
        with open(sys.argv[3]) as source:
            tests = json.load(source)
        count = check(sys.argv[1], summary, tests)
    except (OSError, ValueError, KeyError, TypeError) as error:
        sys.exit(f'測試結果檢查失敗：{error}')
    print('測試案例數：', count, '；必要 suite 已通過')


if __name__ == '__main__':
    main()
