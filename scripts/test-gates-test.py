#!/usr/bin/env python3
"""不需 Xcode；驗證結果拒絕與乾淨 checkout 的已提交空白錯誤"""

import importlib.util
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

spec = importlib.util.spec_from_file_location('results', Path(__file__).with_name('check-test-results.py'))
results = importlib.util.module_from_spec(spec)
spec.loader.exec_module(results)


class ResultTests(unittest.TestCase):
    def fixture(self, plan):
        suites = [{'nodeType': 'Test Suite', 'name': name, 'children': [
            {'nodeType': 'Test Case', 'name': 'example()', 'result': 'Passed'}]}
            for name in sorted(results.REQUIRED_SUITES[plan])]
        return ({'totalTestCount': len(suites), 'skippedTests': 0, 'failedTests': 0, 'result': 'Passed'},
                {'testNodes': [{'nodeType': 'Test Plan', 'children': [
                    {'nodeType': 'Unit test bundle', 'children': suites}]}]})

    def test_normal_and_missing_suite_with_other_tests_passed(self):
        for plan in ('Unit', 'Integration', 'IntegrationGUI', 'UI'):
            summary, tests = self.fixture(plan)
            self.assertGreater(results.check(plan, summary, tests), 0)
            suites = tests['testNodes'][0]['children'][0]['children']
            for omitted in suites:
                with self.subTest(plan=plan, omitted=omitted['name']):
                    incomplete = {'testNodes': [suite for suite in suites if suite is not omitted]}
                    with self.assertRaisesRegex(ValueError, omitted['name']):
                        results.check(plan, dict(summary, totalTestCount=1), incomplete)

    def test_suite_name_alone_is_not_execution(self):
        for change in ({'children': []}, {'nodeType': 'Test Case'},
                       {'children': [{'nodeType': 'Test Case', 'result': 'Skipped'}]}):
            summary, tests = self.fixture('Unit')
            suite = tests['testNodes'][0]['children'][0]['children'][0]
            suite.update(change)
            with self.subTest(change=change), self.assertRaises(ValueError):
                results.check('Unit', summary, tests)

    def test_zero_skip_failure_and_missing_result(self):
        for field, value in (('totalTestCount', 0), ('skippedTests', 1),
                             ('failedTests', 1), ('result', 'Failed')):
            summary, tests = self.fixture('Unit')
            summary[field] = value
            with self.subTest(field=field), self.assertRaises(ValueError):
                results.check('Unit', summary, tests)
        with self.assertRaises(KeyError):
            results.check('Unit', {}, {})


class PlaybackEntryTests(unittest.TestCase):
    entry = 'test-playback-gui'
    plan = 'IntegrationGUI'
    enabled_key = 'SCREENSYLPH_PLAYBACK_GUI'

    def run_entry(self, directory, *, preflight=0, build=0, enabled='1', summary=None, tests=None, real_git=False):
        root = Path(directory)
        source = Path(__file__).resolve().parent.parent
        for relative in (f'scripts/{self.entry}', 'scripts/check-test-results.py',
                         'Tests/Support/MediaFixture.swift'):
            target = root / relative
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(source / relative, target)
        good_summary, good_tests = ResultTests().fixture(self.plan)
        (root / 'summary.json').write_text(json.dumps(good_summary if summary is None else summary))
        (root / 'tests.json').write_text(json.dumps(good_tests if tests is None else tests))
        # 只在暫存副本替換命令，不建立隔離標記、不呼叫 Xcode 或 GUI
        harness = r'''
python3() {
  if [[ "$1" == scripts/gui-preflight.py ]]; then
    print 'fixture preflight'
    return "$PREFLIGHT_EXIT"
  fi
  command python3 "$@"
}
git() { print fixture-commit; }
xcodebuild() {
  print -r -- "$@" > build-args.txt
  while (( $# )); do
    if [[ "$1" == -resultBundlePath ]]; then mkdir -p "$2"; fi
    shift
  done
  print -u2 'fixture build diagnostic'
  return "$BUILD_EXIT"
}
xcrun() {
  [[ "$1" == xcodebuild ]] && return 0
  cat "$4.json"
}
entry_path=$1
shift
source "$entry_path"
'''
        if real_git:
            harness = harness.replace('git() { print fixture-commit; }', '')
        env = dict(os.environ, GIT_CEILING_DIRECTORIES=str(root), PREFLIGHT_EXIT=str(preflight), BUILD_EXIT=str(build),
                   **{self.enabled_key: enabled})
        return subprocess.run(['zsh', '-c', harness, 'self-check', str(root / f'scripts/{self.entry}'), self.plan],
                              env=env, capture_output=True, text=True)

    def test_success_retains_results_and_serial_gui_selection(self):
        with tempfile.TemporaryDirectory() as directory:
            result = self.run_entry(directory)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            root = Path(directory)
            args = (root / 'build-args.txt').read_text()
            self.assertIn(f'-testPlan {self.plan}', args)
            self.assertIn('-parallel-testing-enabled NO', args)
            output = root / 'build/test-results'
            suffixes = ('.xcresult', '-summary.json', '-tests.json', '.log')
            if self.plan == 'IntegrationGUI':
                suffixes += ('-fixture.swift',)
            for suffix in suffixes:
                self.assertEqual(len(list(output.glob('*' + suffix))), 1, suffix)
            log = next(output.glob('*.log')).read_text()
            self.assertIn('fixture-commit', log)
            self.assertIn('fixture build diagnostic', log)

    def test_failures_are_not_hidden_by_log_capture(self):
        for options, expected in (({'preflight': 2}, 2), ({'enabled': '0'}, 2),
                                  ({'build': 65}, 65), ({'build': 124}, 124),
                                  ({'summary': {'totalTestCount': 1, 'skippedTests': 0,
                                                'failedTests': 0, 'result': 'Cancelled'}}, 1),
                                  ({'tests': {'testNodes': []}}, 1)):
            with self.subTest(options=options), tempfile.TemporaryDirectory() as directory:
                result = self.run_entry(directory, **options)
                self.assertEqual(result.returncode, expected, result.stdout + result.stderr)
                root = Path(directory)
                self.assertEqual((root / 'build-args.txt').exists(),
                                 'preflight' not in options and 'enabled' not in options)
                self.assertEqual(len(list((root / 'build/test-results').glob('*.log'))), 1)


class UIEntryTests(PlaybackEntryTests):
    entry = 'test-xcode'
    plan = 'UI'
    enabled_key = 'SCREENSYLPH_UI_TESTS'

    def test_mutation_copy_without_git_still_runs_unit(self):
        self.plan = 'Unit'
        with tempfile.TemporaryDirectory() as directory:
            result = self.run_entry(directory, real_git=True)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            root = Path(directory)
            self.assertIn('-testPlan Unit', (root / 'build-args.txt').read_text())
            log = next((root / 'build/test-results').glob('*.log')).read_text()
            self.assertIn('SHA 不可用', log)


class CommittedWhitespaceTests(unittest.TestCase):
    def test_committed_error_in_clean_checkout(self):
        with tempfile.TemporaryDirectory(prefix='screensylph-diff-') as directory:
            def git(*args, check=True):
                return subprocess.run(['git', *args], cwd=directory, check=check,
                                      capture_output=True, text=True)

            git('init', '-q')
            git('config', 'user.name', 'ScreenSylph Test')
            git('config', 'user.email', 'test@example.invalid')
            git('config', 'commit.gpgsign', 'false')
            git('config', 'core.hooksPath', '/dev/null')
            path = Path(directory) / 'sample.txt'
            path.write_text('base\n')
            git('add', '.')
            git('commit', '-qm', 'base')
            base = git('rev-parse', 'HEAD').stdout.strip()
            for content, rejected in (('clean\n', False), ('trailing space \n', True)):
                path.write_text(content)
                git('commit', '-qam', 'change')
                head = git('rev-parse', 'HEAD').stdout.strip()
                self.assertEqual(git('status', '--porcelain').stdout, '')
                self.assertEqual(git('diff', '--check').returncode, 0)
                for span in (f'{base}...{head}', f'{base}..{head}'):
                    result = git('diff', '--check', span, check=False)
                    self.assertEqual(result.returncode != 0, rejected, result.stdout)
                    if rejected:
                        self.assertIn('sample.txt:1:', result.stdout)


if __name__ == '__main__':
    unittest.main()
