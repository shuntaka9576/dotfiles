#!/usr/bin/env python3
"""Isolated tests for Rex GUI settings synchronization.

All tests operate exclusively on temporary plist files and temporary backup
directories, never modifying the live ``com.superlogical.rex`` domain.
"""

from __future__ import annotations

import datetime
import importlib.util
import io
import os
import plistlib
import stat
import subprocess
import sys
import tempfile
import unittest
from contextlib import redirect_stderr, redirect_stdout
from pathlib import Path
from unittest import mock

SCRIPT_PATH = Path(__file__).with_name("settings-sync.py")


def load_module():
    spec = importlib.util.spec_from_file_location("rex_settings_sync", SCRIPT_PATH)
    assert spec is not None and spec.loader is not None
    module = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = module
    spec.loader.exec_module(module)
    return module


sync = load_module()


class RexSettingsSyncTests(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory(prefix="rex-settings-sync-test-")
        self.root = Path(self._tmp.name)
        self.backup_dir = self.root / "backups"
        self.snapshot_path = self.root / "gui-settings.plist"
        self.source_plist = str(self.root / "source.plist")
        self.target_plist = str(self.root / "target.plist")

    def tearDown(self) -> None:
        self._tmp.cleanup()

    def _seed_plist(self, plist_path: str, data: dict) -> None:
        sync.import_domain(plist_path, data)

    def _sample_managed(self) -> dict:
        return {
            "Workspace.activityGrouping": "priority",
            "Workspace.appearance": "dark",
            "Workspace.balancesSplitsOnCreation": False,
            "Workspace.customThemes": b'[{"id":"custom-1","name":"tokyonight_night"}]',
            "Workspace.darkThemeID": "custom-1",
            "Workspace.inactivePaneContentOpacity": 0.7,
            "Workspace.inactivePaneSurfaceOpacity": 0.7,
            "Workspace.interfaceStyle": "blendTheme",
            "Workspace.launchKeyboardLayoutID": "com.apple.keylayout.ABC",
            "Workspace.lightThemeID": "merino-light",
            "Workspace.paneHeaderVisibility": "never",
            "Workspace.shellIconTheme": "themedAlt",
            "Workspace.showsPaneHeaders": False,
            "Workspace.tabBarEdge": "top",
            "Workspace.tabIconCount": 0,
            "Workspace.tabIconTintMode": "off",
            "Workspace.tabStyle": "horizontal",
            "Workspace.tabsFillAvailableSpace": True,
            "Workspace.terminalFontPointSize": 22.0,
            "Workspace.terminalImproveTextContrast": False,
            "Workspace.toolbarBehavior": "alwaysShow",
        }

    def _sample_unmanaged(self) -> dict:
        return {
            "NSWindow Frame Workspace": "472 166 2064 1330 0 0 3008 1662 ",
            "NSOSPLastRootDirectory": b"\x00\x01bookmark-secret-path",
            "SUUpdateGroupIdentifier": 141611203,
            "SULastCheckTime": datetime.datetime(2026, 12, 19, 1, 0, 0),
            "Onboarding.firstRun": "done",
            "RexSync.servers": b"secret-server-token-data",
            "rex.local-server.cached-route.v1": {"host": "100.64.0.1", "port": 1234},
            "rex.server.tailnet-enabled": True,
            "rex.server.web-client-origin-patterns": ["https://example.internal"],
            "InsertPath.recentPaths.v2": ["/Users/example/secret-project"],
            "Shortcuts.newSessionSwapPrompt": "asked",
            "Shortcuts.tabMoveArrowsPrompt": "asked",
            "Workspace.activityGroupingResetToPriority": True,
            "Workspace.lastFocusedSession": b"session-uuid-1234",
            "Workspace.programActivitySeen": {"nvim": True},
        }

    def test_capture_filters_sensitive_keys_and_reports_unclassified(self) -> None:
        managed = self._sample_managed()
        del managed["Workspace.lightThemeID"]  # leave one managed key absent
        unmanaged = self._sample_unmanaged()
        seeded = {**managed, **unmanaged, "Workspace.unreviewedNewOption": "hello"}
        self._seed_plist(self.source_plist, seeded)

        stdout = io.StringIO()
        with redirect_stdout(stdout):
            result = sync.capture(
                self.snapshot_path,
                domain=self.source_plist,
                backup_dir=self.backup_dir,
            )

        self.assertEqual(result["values_count"], len(sync.MANAGED_KEYS) - 1)
        self.assertEqual(result["absent_count"], 1)
        self.assertEqual(result["unclassified"], ["Workspace.unreviewedNewOption"])
        self.assertEqual(set(result["excluded"]), set(unmanaged.keys()))
        self.assertIn("Workspace.unreviewedNewOption", stdout.getvalue())
        self.assertNotIn("RexSync.servers", stdout.getvalue())

        snapshot = plistlib.loads(self.snapshot_path.read_bytes())
        self.assertEqual(snapshot["version"], 1)
        self.assertEqual(snapshot["values"], managed)
        self.assertEqual(snapshot["absent"], ["Workspace.lightThemeID"])
        for sensitive in unmanaged:
            self.assertNotIn(sensitive, snapshot["values"])
            self.assertNotIn(sensitive, snapshot["absent"])

    def test_type_preservation_across_all_plist_types(self) -> None:
        cases = {
            "bool_true": True,
            "bool_false": False,
            "int_zero": 0,
            "int_one": 1,
            "int_negative": -9876543210,
            "float_double_precision": 819300905.804832,
            "float_zero": 0.0,
            "str_empty": "",
            "str_dash": "-bool",
            "str_xml": '<?xml version="1.0"?><plist version="1.0"><true/></plist>',
            "str_unicode": "日本語\n改行",
            "bytes_empty": b"",
            "bytes_binary": bytes(range(256)) * 120,
            "list_mixed": [True, 1, 1.5, "abc", b"xyz", []],
            "dict_nested": {"flag": False, "count": 2, "raw": b"\x00\xff"},
            "datetime_val": datetime.datetime(2026, 12, 19, 1, 2, 3),
        }
        for key, value in cases.items():
            sync.write_domain_key(self.target_plist, key, value)

        loaded = sync.read_domain(self.target_plist)
        for key, expected in cases.items():
            self.assertIn(key, loaded)
            self.assertTrue(
                sync.strict_equal(loaded[key], expected),
                f"Type/value mismatch for {key}: expected ({type(expected).__name__}, {expected!r}), "
                f"got ({type(loaded[key]).__name__}, {loaded[key]!r})",
            )

    def test_apply_fixes_type_mismatch_between_int_and_bool(self) -> None:
        # Target mistakenly has int(1) and int(0) where snapshot expects bool True/False
        self._seed_plist(
            self.target_plist,
            {
                "Workspace.tabsFillAvailableSpace": 1,
                "Workspace.showsPaneHeaders": 0,
                "Workspace.terminalImproveTextContrast": True,
                "RexSync.servers": b"keep-intact",
            },
        )
        snapshot = {
            "version": 1,
            "values": {
                "Workspace.tabsFillAvailableSpace": True,
                "Workspace.showsPaneHeaders": False,
                "Workspace.terminalImproveTextContrast": False,
            },
            "absent": [],
        }
        self.snapshot_path.write_bytes(sync.serialize_snapshot(snapshot))

        with redirect_stdout(io.StringIO()):
            result = sync.apply(
                self.snapshot_path,
                domain=self.target_plist,
                backup_dir=self.backup_dir,
            )

        self.assertEqual(result["written"], 3)
        after = sync.read_domain(self.target_plist)
        self.assertIs(type(after["Workspace.tabsFillAvailableSpace"]), bool)
        self.assertIs(after["Workspace.tabsFillAvailableSpace"], True)
        self.assertIs(type(after["Workspace.showsPaneHeaders"]), bool)
        self.assertIs(after["Workspace.showsPaneHeaders"], False)
        self.assertIs(after["Workspace.terminalImproveTextContrast"], False)
        self.assertEqual(after["RexSync.servers"], b"keep-intact")

    def test_apply_preserves_float_types_for_pane_opacity_and_font_size(self) -> None:
        self._seed_plist(
            self.target_plist,
            {
                "Workspace.inactivePaneContentOpacity": 1.0,
                "Workspace.inactivePaneSurfaceOpacity": 1.0,
                "Workspace.terminalFontPointSize": 22,  # int instead of float
                "RexSync.servers": b"keep-intact",
            },
        )
        snapshot = {
            "version": 1,
            "values": {
                "Workspace.inactivePaneContentOpacity": 0.7,
                "Workspace.inactivePaneSurfaceOpacity": 0.7,
                "Workspace.terminalFontPointSize": 22.0,
            },
            "absent": [],
        }
        self.snapshot_path.write_bytes(sync.serialize_snapshot(snapshot))

        with redirect_stdout(io.StringIO()):
            result = sync.apply(
                self.snapshot_path,
                domain=self.target_plist,
                backup_dir=self.backup_dir,
            )

        self.assertEqual(result["written"], 3)
        after = sync.read_domain(self.target_plist)
        self.assertIs(type(after["Workspace.inactivePaneContentOpacity"]), float)
        self.assertEqual(after["Workspace.inactivePaneContentOpacity"], 0.7)
        self.assertIs(type(after["Workspace.inactivePaneSurfaceOpacity"]), float)
        self.assertEqual(after["Workspace.inactivePaneSurfaceOpacity"], 0.7)
        self.assertIs(type(after["Workspace.terminalFontPointSize"]), float)
        self.assertEqual(after["Workspace.terminalFontPointSize"], 22.0)
        self.assertEqual(after["RexSync.servers"], b"keep-intact")

    def test_repo_snapshot_is_valid_canonical_and_has_expected_float_keys(
        self,
    ) -> None:
        raw = sync.DEFAULT_SNAPSHOT.read_bytes()
        values, absent = sync.parse_and_validate_snapshot(raw)
        self.assertEqual(set(values) | set(absent), sync.MANAGED_KEYS)
        canonical = sync.serialize_snapshot(
            {"version": sync.SNAPSHOT_VERSION, "values": values, "absent": absent}
        )
        self.assertEqual(raw, canonical)
        self.assertIs(type(values["Workspace.inactivePaneContentOpacity"]), float)
        self.assertAlmostEqual(
            values["Workspace.inactivePaneContentOpacity"], 0.86, places=2
        )
        self.assertIs(type(values["Workspace.inactivePaneSurfaceOpacity"]), float)
        self.assertAlmostEqual(
            values["Workspace.inactivePaneSurfaceOpacity"], 0.84, places=2
        )
        self.assertIs(type(values["Workspace.terminalFontPointSize"]), float)
        self.assertEqual(values["Workspace.terminalFontPointSize"], 12.0)

    def test_apply_to_fresh_nonexistent_domain(self) -> None:
        managed = self._sample_managed()
        del managed["Workspace.paneHeaderVisibility"]
        snapshot = {
            "version": 1,
            "values": managed,
            "absent": ["Workspace.paneHeaderVisibility"],
        }
        self.snapshot_path.write_bytes(sync.serialize_snapshot(snapshot))

        fresh_plist = str(self.root / "fresh-machine.plist")
        self.assertFalse(Path(fresh_plist).exists())

        with redirect_stdout(io.StringIO()):
            result = sync.apply(
                self.snapshot_path,
                domain=fresh_plist,
                backup_dir=self.backup_dir,
            )

        self.assertEqual(result["written"], len(managed))
        self.assertEqual(result["deleted"], 0)
        self.assertIsNotNone(result["backup_path"])

        loaded = sync.read_domain(fresh_plist)
        for key, expected in managed.items():
            self.assertTrue(sync.strict_equal(loaded[key], expected))
        self.assertNotIn("Workspace.paneHeaderVisibility", loaded)

    def test_apply_preserves_unmanaged_deletes_absent_and_supports_rollback(
        self,
    ) -> None:
        source_managed = self._sample_managed()
        del source_managed["Workspace.lightThemeID"]
        self._seed_plist(self.source_plist, source_managed)
        with redirect_stdout(io.StringIO()):
            sync.capture(
                self.snapshot_path,
                domain=self.source_plist,
                backup_dir=self.backup_dir,
            )

        unmanaged = self._sample_unmanaged()
        original_target_managed = {
            "Workspace.appearance": "light",
            "Workspace.lightThemeID": "custom-old-light",
            "Workspace.tabsFillAvailableSpace": False,
        }
        self._seed_plist(self.target_plist, {**unmanaged, **original_target_managed})

        with redirect_stdout(io.StringIO()):
            apply_res = sync.apply(
                self.snapshot_path,
                domain=self.target_plist,
                backup_dir=self.backup_dir,
            )

        backup_path = apply_res["backup_path"]
        self.assertIsNotNone(backup_path)
        assert backup_path is not None
        self.assertTrue(backup_path.exists())
        self.assertEqual(stat.S_IMODE(self.backup_dir.stat().st_mode), 0o700)
        self.assertEqual(stat.S_IMODE(backup_path.stat().st_mode), 0o600)

        after_apply = sync.read_domain(self.target_plist)
        # Managed keys applied, absent key deleted
        for key, expected in source_managed.items():
            self.assertTrue(sync.strict_equal(after_apply[key], expected))
        self.assertNotIn("Workspace.lightThemeID", after_apply)
        # Unmanaged keys completely untouched
        for key, expected in unmanaged.items():
            self.assertIn(key, after_apply)
            self.assertTrue(sync.strict_equal(after_apply[key], expected))

        # Idempotent re-apply makes no changes and writes no new backup
        with redirect_stdout(io.StringIO()):
            second_res = sync.apply(
                self.snapshot_path,
                domain=self.target_plist,
                backup_dir=self.backup_dir,
            )
        self.assertEqual(second_res["written"], 0)
        self.assertEqual(second_res["deleted"], 0)
        self.assertIsNone(second_res["backup_path"])

        # Rollback using the pre-apply backup file restores original managed state
        with redirect_stdout(io.StringIO()):
            sync.apply(
                backup_path,
                domain=self.target_plist,
                backup_dir=self.backup_dir,
            )
        after_rollback = sync.read_domain(self.target_plist)
        for key in sync.MANAGED_KEYS:
            if key in original_target_managed:
                self.assertTrue(
                    sync.strict_equal(after_rollback[key], original_target_managed[key])
                )
            else:
                self.assertNotIn(key, after_rollback)
        # Unmanaged keys still untouched after rollback
        for key, expected in unmanaged.items():
            self.assertTrue(sync.strict_equal(after_rollback[key], expected))

    def test_apply_large_custom_themes_uses_import_fallback_and_preserves_unmanaged(
        self,
    ) -> None:
        large_blob = b'{"theme":"big"}\n' * 16_000  # ~256KB (> MAX_ARGV_PLIST_BYTES)
        unmanaged = self._sample_unmanaged()
        self._seed_plist(
            self.target_plist,
            {**unmanaged, "Workspace.lightThemeID": "old-light"},
        )
        snapshot = {
            "version": 1,
            "values": {
                "Workspace.customThemes": large_blob,
                "Workspace.appearance": "dark",
            },
            "absent": ["Workspace.lightThemeID"],
        }
        self.snapshot_path.write_bytes(sync.serialize_snapshot(snapshot))

        with redirect_stdout(io.StringIO()):
            res = sync.apply(
                self.snapshot_path,
                domain=self.target_plist,
                backup_dir=self.backup_dir,
            )
        self.assertEqual(res["written"], 2)
        self.assertEqual(res["deleted"], 1)

        after = sync.read_domain(self.target_plist)
        self.assertEqual(after["Workspace.customThemes"], large_blob)
        self.assertEqual(after["Workspace.appearance"], "dark")
        self.assertNotIn("Workspace.lightThemeID", after)
        for key, expected in unmanaged.items():
            self.assertTrue(sync.strict_equal(after[key], expected))

    def test_capture_idempotent_and_backs_up_on_change(self) -> None:
        self._seed_plist(self.source_plist, {"Workspace.appearance": "dark"})
        with redirect_stdout(io.StringIO()):
            first = sync.capture(
                self.snapshot_path,
                domain=self.source_plist,
                backup_dir=self.backup_dir,
            )
        self.assertFalse(first["unchanged"])
        self.assertIsNone(first["backup_path"])

        # Second identical capture should not create a backup
        with redirect_stdout(io.StringIO()):
            second = sync.capture(
                self.snapshot_path,
                domain=self.source_plist,
                backup_dir=self.backup_dir,
            )
        self.assertTrue(second["unchanged"])
        self.assertIsNone(second["backup_path"])

        # Changing preference should back up old snapshot before overwriting
        sync.write_domain_key(self.source_plist, "Workspace.appearance", "light")
        with redirect_stdout(io.StringIO()):
            third = sync.capture(
                self.snapshot_path,
                domain=self.source_plist,
                backup_dir=self.backup_dir,
            )
        self.assertFalse(third["unchanged"])
        self.assertIsNotNone(third["backup_path"])
        assert third["backup_path"] is not None
        old_snap = plistlib.loads(third["backup_path"].read_bytes())
        self.assertEqual(old_snap["values"]["Workspace.appearance"], "dark")

    def test_refuses_apply_when_rex_is_running_on_live_domain(self) -> None:
        self.snapshot_path.write_bytes(
            sync.serialize_snapshot(
                {"version": 1, "values": {"Workspace.appearance": "dark"}, "absent": []}
            )
        )
        live_paths = [
            sync.DOMAIN,
            f"{sync.DOMAIN}.plist",
            str(Path.home() / "Library/Preferences" / f"{sync.DOMAIN}.plist"),
        ]
        for target in live_paths:
            with mock.patch.object(sync, "read_domain") as mocked_read:
                with self.assertRaises(RuntimeError):
                    sync.apply(
                        self.snapshot_path,
                        domain=target,
                        backup_dir=self.backup_dir,
                        is_running_fn=lambda: True,
                    )
                mocked_read.assert_not_called()

    def test_dry_run_allowed_while_running_and_makes_no_changes(self) -> None:
        self._seed_plist(self.target_plist, {"Workspace.appearance": "light"})
        self.snapshot_path.write_bytes(
            sync.serialize_snapshot(
                {"version": 1, "values": {"Workspace.appearance": "dark"}, "absent": []}
            )
        )
        with redirect_stdout(io.StringIO()):
            res = sync.apply(
                self.snapshot_path,
                domain=self.target_plist,
                backup_dir=self.backup_dir,
                dry_run=True,
                is_running_fn=lambda: True,
            )
        self.assertTrue(res["dry_run"])
        self.assertEqual(res["written"], 1)
        self.assertIsNone(res["backup_path"])
        self.assertFalse(self.backup_dir.exists())
        self.assertEqual(
            sync.read_domain(self.target_plist)["Workspace.appearance"], "light"
        )

    def test_capture_warns_when_rex_running_on_live_domain(self) -> None:
        stderr = io.StringIO()
        stdout = io.StringIO()
        with mock.patch.object(
            sync, "read_domain", return_value={"Workspace.appearance": "dark"}
        ):
            with redirect_stderr(stderr), redirect_stdout(stdout):
                sync.capture(
                    self.snapshot_path,
                    domain=sync.DOMAIN,
                    backup_dir=self.backup_dir,
                    is_running_fn=lambda: True,
                )
        self.assertIn("Rex is running", stderr.getvalue())

    def test_rejects_invalid_and_unmanaged_snapshots(self) -> None:
        invalid_snapshots = [
            {"version": 2, "values": {}, "absent": []},
            {"version": True, "values": {}, "absent": []},
            {"values": {}, "absent": []},
            {"version": 1, "values": {"RexSync.servers": b"x"}, "absent": []},
            {
                "version": 1,
                "values": {},
                "absent": ["rex.server.tailnet-enabled"],
            },
            {
                "version": 1,
                "values": {"Workspace.appearance": "dark"},
                "absent": ["Workspace.appearance"],
            },
            {
                "version": 1,
                "values": {},
                "absent": ["Workspace.appearance", "Workspace.appearance"],
            },
            {
                "version": 1,
                "values": {"Workspace.appearance": float("nan")},
                "absent": [],
            },
        ]
        for payload in invalid_snapshots:
            raw = plistlib.dumps(payload, fmt=plistlib.FMT_XML)
            with self.assertRaises(ValueError, msg=f"Should reject {payload!r}"):
                sync.parse_and_validate_snapshot(raw)

    def test_cli_end_to_end_isolated(self) -> None:
        self._seed_plist(self.source_plist, self._sample_managed())
        self._seed_plist(
            self.target_plist,
            {
                **self._sample_unmanaged(),
                "Workspace.appearance": "light",
            },
        )

        # capture
        r_cap = subprocess.run(
            [
                sys.executable,
                str(SCRIPT_PATH),
                "capture",
                str(self.snapshot_path),
                "--domain",
                self.source_plist,
                "--backup-dir",
                str(self.backup_dir),
            ],
            capture_output=True,
            text=True,
            check=False,
        )
        self.assertEqual(r_cap.returncode, 0, r_cap.stderr)

        # diff --exit-code detects difference
        r_diff1 = subprocess.run(
            [
                sys.executable,
                str(SCRIPT_PATH),
                "diff",
                str(self.snapshot_path),
                "--domain",
                self.target_plist,
                "--exit-code",
            ],
            capture_output=True,
            text=True,
            check=False,
        )
        self.assertEqual(r_diff1.returncode, 1)
        self.assertIn("Workspace.appearance", r_diff1.stdout)

        # apply --dry-run exits 0 and does not mutate target
        r_dry = subprocess.run(
            [
                sys.executable,
                str(SCRIPT_PATH),
                "apply",
                str(self.snapshot_path),
                "--domain",
                self.target_plist,
                "--backup-dir",
                str(self.backup_dir),
                "--dry-run",
            ],
            capture_output=True,
            text=True,
            check=False,
        )
        self.assertEqual(r_dry.returncode, 0, r_dry.stderr)
        self.assertIn("[dry-run]", r_dry.stdout)

        # apply mutates target safely
        r_apply = subprocess.run(
            [
                sys.executable,
                str(SCRIPT_PATH),
                "apply",
                str(self.snapshot_path),
                "--domain",
                self.target_plist,
                "--backup-dir",
                str(self.backup_dir),
            ],
            capture_output=True,
            text=True,
            check=False,
        )
        self.assertEqual(r_apply.returncode, 0, r_apply.stderr)

        # diff --exit-code now returns 0
        r_diff2 = subprocess.run(
            [
                sys.executable,
                str(SCRIPT_PATH),
                "diff",
                str(self.snapshot_path),
                "--domain",
                self.target_plist,
                "--exit-code",
            ],
            capture_output=True,
            text=True,
            check=False,
        )
        self.assertEqual(r_diff2.returncode, 0, r_diff2.stdout + r_diff2.stderr)


if __name__ == "__main__":
    unittest.main()
