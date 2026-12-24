#!/usr/bin/env python3
"""以記憶體資料測試拒絕路徑，不建立宿主隔離標記"""

import importlib.util
from pathlib import Path
import unittest

spec = importlib.util.spec_from_file_location('preflight', Path(__file__).with_name('gui-preflight.py'))
preflight = importlib.util.module_from_spec(spec)
spec.loader.exec_module(preflight)


class PreflightTests(unittest.TestCase):
    def check(self, **changes):
        values = dict(system='Darwin', marker={'kind': 'macos-vm', 'hostname': 'guest'},
                      hostname='guest', uid=501, console_uid=501, xcode='Xcode 16.4', entrypoint=True)
        values.update(changes)
        return preflight.problems(**values)

    def test_configured_guest(self):
        self.assertEqual(self.check(), [])
        self.assertEqual(self.check(marker={'kind': 'dedicated-mac', 'hostname': 'guest'}), [])

    def test_hostname_case_is_ignored(self):
        self.assertEqual(self.check(hostname='Guest'), [])
        self.assertEqual(self.check(marker={'kind': 'macos-vm', 'hostname': 'GUEST'}), [])

    def test_missing_malformed_or_wrong_marker(self):
        for marker in (None, [], 'guest', {}, {'kind': 'host', 'hostname': 'guest'},
                       {'kind': 'macos-vm', 'hostname': 'other'},
                       {'kind': 'macos-vm', 'hostname': None}, {'kind': 'macos-vm', 'hostname': 7}):
            with self.subTest(marker=marker):
                self.assertTrue(self.check(marker=marker))

    def test_each_required_condition(self):
        for change in (dict(system='Linux'), dict(hostname=''), dict(uid=0, console_uid=0),
                       dict(console_uid=None), dict(console_uid=502), dict(xcode=''), dict(entrypoint=False)):
            with self.subTest(change=change):
                self.assertTrue(self.check(**change))


if __name__ == '__main__':
    unittest.main()
