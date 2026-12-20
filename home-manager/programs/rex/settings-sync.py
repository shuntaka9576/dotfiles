#!/usr/bin/env python3
"""Capture, diff, and apply portable Rex GUI preferences safely.

Only explicitly curated GUI preference keys from ``com.superlogical.rex`` are
captured or modified. Connection targets, server/tailnet/security settings,
history, window geometry, updater state, and one-time prompt/migration flags
are excluded and left untouched during apply.
"""

from __future__ import annotations

import argparse
import datetime
import hashlib
import math
import os
import plistlib
import subprocess
import sys
import tempfile
from dataclasses import dataclass
from pathlib import Path
from typing import Any, Callable

DOMAIN = "com.superlogical.rex"
SNAPSHOT_VERSION = 1
DEFAULT_SNAPSHOT = Path(__file__).with_name("gui-settings.plist")
DEFAULT_BACKUP_DIR = Path.home() / "Library/Application Support/RexSettingsSync"
MAX_ARGV_PLIST_BYTES = 200_000

# Explicitly curated portable GUI preference keys verified in com.superlogical.rex.
# Never add connection targets, auth/security settings, history, or transient state.
MANAGED_KEYS: frozenset[str] = frozenset(
    {
        "Workspace.activityGrouping",
        "Workspace.appearance",
        "Workspace.balancesSplitsOnCreation",
        "Workspace.customThemes",
        "Workspace.darkThemeID",
        "Workspace.inactivePaneContentOpacity",
        "Workspace.inactivePaneSurfaceOpacity",
        "Workspace.interfaceStyle",
        "Workspace.launchKeyboardLayoutID",
        "Workspace.lightThemeID",
        "Workspace.paneHeaderVisibility",
        "Workspace.shellIconTheme",
        "Workspace.showsPaneHeaders",
        "Workspace.tabBarEdge",
        "Workspace.tabIconCount",
        "Workspace.tabIconTintMode",
        "Workspace.tabStyle",
        "Workspace.tabsFillAvailableSpace",
        "Workspace.terminalFontPointSize",
        "Workspace.terminalImproveTextContrast",
        "Workspace.toolbarBehavior",
    }
)

# Known non-portable prefixes (AppKit UI state, Sparkle updater, onboarding,
# server/tailnet/security settings, and synced connection targets).
EXCLUDED_KEY_PREFIXES: tuple[str, ...] = (
    "NS",
    "SU",
    "Onboarding.",
    "RexSync.",
    "rex.",
)

# Known non-portable keys under Workspace.*/Shortcuts.* (history, session state,
# one-time prompt dismissals, and migration markers).
EXCLUDED_KEYS: frozenset[str] = frozenset(
    {
        "InsertPath.recentPaths.v2",
        "Shortcuts.newSessionSwapPrompt",
        "Shortcuts.tabMoveArrowsPrompt",
        "Workspace.activityGroupingResetToPriority",
        "Workspace.lastFocusedSession",
        "Workspace.programActivitySeen",
    }
)


@dataclass(frozen=True)
class DiffPlan:
    to_write: dict[str, Any]
    to_delete: list[str]
    unchanged: list[str]

    @property
    def has_changes(self) -> bool:
        return bool(self.to_write or self.to_delete)


def is_excluded_key(key: str) -> bool:
    return key in EXCLUDED_KEYS or key.startswith(EXCLUDED_KEY_PREFIXES)


def validate_plist_value(value: Any, path: str = "value") -> None:
    """Validate that value can be faithfully serialized to an XML plist."""
    value_type = type(value)
    if value_type in (bool, int, str, bytes, datetime.datetime):
        return
    if value_type is float:
        if not math.isfinite(value):
            raise ValueError(f"Non-finite float is not supported at {path}: {value!r}")
        return
    if value_type is list:
        for index, item in enumerate(value):
            validate_plist_value(item, f"{path}[{index}]")
        return
    if value_type is dict:
        for k, v in value.items():
            if type(k) is not str:
                raise TypeError(
                    f"Dictionary key must be str at {path}, got {type(k).__name__}"
                )
            validate_plist_value(v, f"{path}.{k}")
        return
    raise TypeError(f"Unsupported preference type at {path}: {value_type.__name__}")


def types_match(left: Any, right: Any) -> bool:
    """Return True if two plist values have identical recursive Python types."""
    if type(left) is not type(right):
        return False
    if isinstance(left, list):
        return len(left) == len(right) and all(
            types_match(a, b) for a, b in zip(left, right)
        )
    if isinstance(left, dict):
        return left.keys() == right.keys() and all(
            types_match(left[k], right[k]) for k in left
        )
    return True


def strict_equal(left: Any, right: Any) -> bool:
    """Compare two plist values requiring exact Python types (e.g. True != 1)."""
    if type(left) is not type(right):
        return False
    if isinstance(left, list):
        return len(left) == len(right) and all(
            strict_equal(a, b) for a, b in zip(left, right)
        )
    if isinstance(left, dict):
        return left.keys() == right.keys() and all(
            strict_equal(left[k], right[k]) for k in left
        )
    return bool(left == right)


def format_value_summary(value: Any) -> str:
    """Return a concise, type-annotated representation safe for terminal output."""
    t = type(value)
    if t is bytes:
        digest = hashlib.sha256(value).hexdigest()[:12]
        return f"<bytes len={len(value)} sha256={digest}>"
    if t is str and len(value) > 80:
        return f"<str len={len(value)} {value[:40]!r}...>"
    return f"{value!r} ({t.__name__})"


def is_live_rex_domain(domain: str) -> bool:
    if domain in (DOMAIN, f"{DOMAIN}.plist"):
        return True
    live_plist = (Path.home() / "Library/Preferences" / f"{DOMAIN}.plist").resolve()
    try:
        candidate = Path(domain).expanduser().resolve()
    except OSError:
        return False
    return candidate == live_plist or candidate == live_plist.with_suffix("")


def is_rex_running() -> bool:
    """Return True if the Rex GUI app is currently running."""
    lsapp = subprocess.run(
        ["/usr/bin/lsappinfo", "find", f"bundleid={DOMAIN}"],
        capture_output=True,
        text=True,
        check=False,
    )
    if lsapp.returncode == 0 and lsapp.stdout.strip():
        return True
    pgrep = subprocess.run(
        ["/usr/bin/pgrep", "-x", "Rex"],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        check=False,
    )
    return pgrep.returncode == 0


def read_domain(domain: str = DOMAIN) -> dict[str, Any]:
    output = subprocess.check_output(["/usr/bin/defaults", "export", domain, "-"])
    data = plistlib.loads(output)
    if type(data) is not dict:
        raise ValueError(f"Expected dictionary from defaults export for {domain}")
    return data


def write_domain_key(domain: str, key: str, value: Any) -> None:
    """Write a single preference key preserving exact plist type."""
    validate_plist_value(value, key)
    if type(value) is str:
        subprocess.run(
            ["/usr/bin/defaults", "write", domain, key, "-string", value],
            check=True,
        )
        return
    xml = plistlib.dumps(value, fmt=plistlib.FMT_XML, sort_keys=True).decode("utf-8")
    if len(xml.encode("utf-8")) > MAX_ARGV_PLIST_BYTES:
        raise ValueError(
            f"Preference {key!r} exceeds argv size threshold ({MAX_ARGV_PLIST_BYTES} bytes)"
        )
    subprocess.run(["/usr/bin/defaults", "write", domain, key, xml], check=True)


def delete_domain_key(domain: str, key: str) -> None:
    subprocess.run(["/usr/bin/defaults", "delete", domain, key], check=True)


def import_domain(domain: str, prefs: dict[str, Any]) -> None:
    payload = plistlib.dumps(prefs, fmt=plistlib.FMT_XML, sort_keys=True)
    subprocess.run(
        ["/usr/bin/defaults", "import", domain, "-"],
        input=payload,
        check=True,
    )


def build_snapshot(prefs: dict[str, Any]) -> dict[str, Any]:
    values: dict[str, Any] = {}
    for key in sorted(MANAGED_KEYS):
        if key in prefs:
            validate_plist_value(prefs[key], key)
            values[key] = prefs[key]
    absent = sorted(MANAGED_KEYS - values.keys())
    return {
        "version": SNAPSHOT_VERSION,
        "values": values,
        "absent": absent,
    }


def serialize_snapshot(snapshot: dict[str, Any]) -> bytes:
    return plistlib.dumps(snapshot, fmt=plistlib.FMT_XML, sort_keys=True)


def parse_and_validate_snapshot(raw: bytes) -> tuple[dict[str, Any], list[str]]:
    snapshot = plistlib.loads(raw)
    if type(snapshot) is not dict:
        raise ValueError("Invalid snapshot: root must be a plist dictionary")
    if set(snapshot.keys()) != {"version", "values", "absent"}:
        raise ValueError(
            "Invalid snapshot: expected keys 'version', 'values', and 'absent'"
        )
    version = snapshot["version"]
    if type(version) is not int or version != SNAPSHOT_VERSION:
        raise ValueError(
            f"Unsupported snapshot version: {version!r} (expected {SNAPSHOT_VERSION})"
        )
    values = snapshot["values"]
    absent = snapshot["absent"]
    if type(values) is not dict:
        raise ValueError("Invalid snapshot: 'values' must be a dictionary")
    if type(absent) is not list:
        raise ValueError("Invalid snapshot: 'absent' must be a list")
    for key in values:
        if type(key) is not str:
            raise ValueError("Invalid snapshot: all keys in 'values' must be strings")
    for key in absent:
        if type(key) is not str:
            raise ValueError(
                "Invalid snapshot: all entries in 'absent' must be strings"
            )
    if len(set(absent)) != len(absent):
        raise ValueError("Invalid snapshot: 'absent' contains duplicate keys")
    absent_set = set(absent)
    value_keys = set(values.keys())
    overlap = sorted(value_keys & absent_set)
    if overlap:
        raise ValueError(
            f"Invalid snapshot: keys present in both 'values' and 'absent': {', '.join(overlap)}"
        )
    unmanaged = sorted((value_keys | absent_set) - MANAGED_KEYS)
    if unmanaged:
        raise ValueError(
            f"Refusing to process unmanaged keys in snapshot: {', '.join(unmanaged)}"
        )
    for key, value in values.items():
        validate_plist_value(value, f"values.{key}")
    return values, sorted(absent_set)


def compute_diff_plan(
    current: dict[str, Any], values: dict[str, Any], absent: list[str]
) -> DiffPlan:
    to_write: dict[str, Any] = {}
    unchanged: list[str] = []
    for key in sorted(values):
        desired = values[key]
        if key in current and strict_equal(current[key], desired):
            unchanged.append(key)
        else:
            to_write[key] = desired
    to_delete: list[str] = []
    for key in sorted(absent):
        if key in current:
            to_delete.append(key)
        else:
            unchanged.append(key)
    return DiffPlan(to_write=to_write, to_delete=to_delete, unchanged=sorted(unchanged))


def write_backup(content: bytes, prefix: str, backup_dir: Path) -> Path:
    """Create a 0o600 collision-free backup file inside a 0o700 directory."""
    backup_dir.mkdir(mode=0o700, parents=True, exist_ok=True)
    os.chmod(backup_dir, 0o700)
    stamp = datetime.datetime.now(datetime.timezone.utc).strftime("%Y%m%dT%H%M%SZ")
    for attempt in range(100):
        suffix = f"-{attempt}" if attempt else ""
        filename = f"{prefix}-{stamp}-{os.getpid()}{suffix}.plist"
        path = backup_dir / filename
        try:
            fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
        except FileExistsError:
            continue
        try:
            with os.fdopen(fd, "wb") as handle:
                handle.write(content)
                handle.flush()
                os.fsync(handle.fileno())
        except Exception:
            path.unlink(missing_ok=True)
            raise
        if path.read_bytes() != content:
            raise IOError(f"Backup verification failed for {path}")
        return path
    raise RuntimeError(f"Could not allocate unique backup filename in {backup_dir}")


def write_file_atomic(path: Path, content: bytes) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp_name = tempfile.mkstemp(
        prefix=f".{path.name}.", suffix=".tmp", dir=str(path.parent)
    )
    tmp_path = Path(tmp_name)
    try:
        with os.fdopen(fd, "wb") as handle:
            handle.write(content)
            handle.flush()
            os.fsync(handle.fileno())
        os.chmod(tmp_path, 0o644)
        os.replace(tmp_path, path)
    except Exception:
        tmp_path.unlink(missing_ok=True)
        raise


def capture(
    snapshot_path: Path = DEFAULT_SNAPSHOT,
    *,
    domain: str = DOMAIN,
    backup_dir: Path = DEFAULT_BACKUP_DIR,
    verbose: bool = False,
    is_running_fn: Callable[[], bool] = is_rex_running,
) -> dict[str, Any]:
    if is_live_rex_domain(domain) and is_running_fn():
        print(
            "Note: Rex is running. Reading current cfprefsd state; ensure recent GUI changes are saved.",
            file=sys.stderr,
        )

    prefs = read_domain(domain)
    snapshot = build_snapshot(prefs)
    encoded = serialize_snapshot(snapshot)

    backup_path: Path | None = None
    unchanged = False
    if snapshot_path.exists():
        existing = snapshot_path.read_bytes()
        if existing == encoded:
            unchanged = True
        else:
            backup_path = write_backup(existing, "snapshot-before-capture", backup_dir)

    if unchanged:
        print(
            f"Snapshot already up to date ({len(snapshot['values'])} captured, "
            f"{len(snapshot['absent'])} absent): {snapshot_path}"
        )
    else:
        write_file_atomic(snapshot_path, encoded)
        if backup_path is not None:
            print(f"Backup: {backup_path}")
        print(
            f"Captured {len(snapshot['values'])} preferences "
            f"({len(snapshot['absent'])} absent) to {snapshot_path}"
        )

    other_keys = sorted(set(prefs) - MANAGED_KEYS)
    excluded = [k for k in other_keys if is_excluded_key(k)]
    unclassified = [k for k in other_keys if not is_excluded_key(k)]

    if unclassified:
        print(
            "Unclassified keys (not captured; review before adding to MANAGED_KEYS): "
            + ", ".join(unclassified)
        )
    if verbose and excluded:
        print(f"Excluded non-portable keys ({len(excluded)}): " + ", ".join(excluded))

    return {
        "values_count": len(snapshot["values"]),
        "absent_count": len(snapshot["absent"]),
        "unchanged": unchanged,
        "backup_path": backup_path,
        "unclassified": unclassified,
        "excluded": excluded,
    }


def diff(
    snapshot_path: Path = DEFAULT_SNAPSHOT,
    *,
    domain: str = DOMAIN,
    verbose: bool = False,
) -> DiffPlan:
    if not snapshot_path.exists():
        raise FileNotFoundError(f"Snapshot not found: {snapshot_path}")
    values, absent = parse_and_validate_snapshot(snapshot_path.read_bytes())
    current = read_domain(domain)
    plan = compute_diff_plan(current, values, absent)

    if not plan.has_changes:
        print(
            f"In sync with {snapshot_path} ({len(plan.unchanged)} managed keys match)"
        )
    else:
        print(f"Differences between {domain} and {snapshot_path}:")
        for key, desired in plan.to_write.items():
            if key in current:
                print(
                    f"  ~ {key}: {format_value_summary(current[key])} -> {format_value_summary(desired)}"
                )
            else:
                print(f"  + {key}: {format_value_summary(desired)}")
        for key in plan.to_delete:
            print(f"  - {key}: {format_value_summary(current[key])} (will delete)")

    other_keys = sorted(set(current) - MANAGED_KEYS)
    unclassified = [k for k in other_keys if not is_excluded_key(k)]
    if unclassified:
        print("Unclassified keys in domain (ignored): " + ", ".join(unclassified))
    elif verbose:
        excluded = [k for k in other_keys if is_excluded_key(k)]
        print(f"Excluded non-portable keys in domain ({len(excluded)})")

    return plan


def apply(
    snapshot_path: Path = DEFAULT_SNAPSHOT,
    *,
    domain: str = DOMAIN,
    backup_dir: Path = DEFAULT_BACKUP_DIR,
    dry_run: bool = False,
    is_running_fn: Callable[[], bool] = is_rex_running,
) -> dict[str, Any]:
    if not dry_run and is_live_rex_domain(domain) and is_running_fn():
        raise RuntimeError(
            "Rex is currently running. Quit Rex (Cmd+Q) before applying settings, then relaunch it afterwards."
        )

    if not snapshot_path.exists():
        raise FileNotFoundError(f"Snapshot not found: {snapshot_path}")

    values, absent = parse_and_validate_snapshot(snapshot_path.read_bytes())
    current = read_domain(domain)
    plan = compute_diff_plan(current, values, absent)

    if not plan.has_changes:
        print(f"Already up to date with {snapshot_path} (no changes needed)")
        return {
            "written": 0,
            "deleted": 0,
            "unchanged": len(plan.unchanged),
            "backup_path": None,
            "dry_run": dry_run,
        }

    if dry_run:
        print(f"[dry-run] Would apply changes from {snapshot_path} to {domain}:")
        for key, desired in plan.to_write.items():
            if key in current:
                print(
                    f"  ~ {key}: {format_value_summary(current[key])} -> {format_value_summary(desired)}"
                )
            else:
                print(f"  + {key}: {format_value_summary(desired)}")
        for key in plan.to_delete:
            print(f"  - {key}: {format_value_summary(current[key])} (delete)")
        return {
            "written": len(plan.to_write),
            "deleted": len(plan.to_delete),
            "unchanged": len(plan.unchanged),
            "backup_path": None,
            "dry_run": True,
        }

    previous_snapshot = build_snapshot(current)
    backup_path = write_backup(
        serialize_snapshot(previous_snapshot), "domain-before-apply", backup_dir
    )
    print(f"Backup: {backup_path}")

    needs_import = any(
        (
            len(val.encode("utf-8")) > MAX_ARGV_PLIST_BYTES
            if type(val) is str
            else len(plistlib.dumps(val, fmt=plistlib.FMT_XML, sort_keys=True))
            > MAX_ARGV_PLIST_BYTES
        )
        for val in plan.to_write.values()
    )

    if needs_import:
        for key in plan.to_delete:
            delete_domain_key(domain, key)
        for key, val in plan.to_write.items():
            if key in current and not types_match(current[key], val):
                delete_domain_key(domain, key)
        merged = dict(current)
        for key, val in plan.to_write.items():
            merged[key] = val
        for key in plan.to_delete:
            merged.pop(key, None)
        import_domain(domain, merged)
    else:
        for key, val in plan.to_write.items():
            if key in current and not types_match(current[key], val):
                delete_domain_key(domain, key)
            write_domain_key(domain, key, val)
        for key in plan.to_delete:
            delete_domain_key(domain, key)

    verified = read_domain(domain)
    remaining = compute_diff_plan(verified, values, absent)
    if remaining.has_changes:
        raise RuntimeError(
            "Post-apply verification failed; preferences did not match snapshot "
            f"(backup saved at {backup_path})"
        )

    print(
        f"Applied {len(plan.to_write)} updated and {len(plan.to_delete)} deleted "
        f"preferences from {snapshot_path} ({len(plan.unchanged)} unchanged)"
    )
    return {
        "written": len(plan.to_write),
        "deleted": len(plan.to_delete),
        "unchanged": len(plan.unchanged),
        "backup_path": backup_path,
        "dry_run": False,
    }


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description="Capture, diff, and apply portable Rex GUI preferences."
    )
    subparsers = parser.add_subparsers(dest="command", required=True)

    capture_parser = subparsers.add_parser(
        "capture", help="Capture managed Rex GUI preferences into a plist snapshot."
    )
    capture_parser.add_argument(
        "snapshot",
        nargs="?",
        type=Path,
        default=DEFAULT_SNAPSHOT,
        help=f"Snapshot plist path (default: {DEFAULT_SNAPSHOT})",
    )
    capture_parser.add_argument(
        "--domain",
        default=DOMAIN,
        help=f"macOS defaults domain or plist path (default: {DOMAIN})",
    )
    capture_parser.add_argument(
        "--backup-dir",
        type=Path,
        default=DEFAULT_BACKUP_DIR,
        help=f"Directory for pre-change backups (default: {DEFAULT_BACKUP_DIR})",
    )
    capture_parser.add_argument(
        "-v",
        "--verbose",
        action="store_true",
        help="Also list excluded non-portable keys.",
    )

    apply_parser = subparsers.add_parser(
        "apply",
        help="Apply managed Rex GUI preferences from a snapshot (or backup) plist.",
    )
    apply_parser.add_argument(
        "snapshot",
        nargs="?",
        type=Path,
        default=DEFAULT_SNAPSHOT,
        help=f"Snapshot plist path (default: {DEFAULT_SNAPSHOT})",
    )
    apply_parser.add_argument(
        "--domain",
        default=DOMAIN,
        help=f"macOS defaults domain or plist path (default: {DOMAIN})",
    )
    apply_parser.add_argument(
        "--backup-dir",
        type=Path,
        default=DEFAULT_BACKUP_DIR,
        help=f"Directory for pre-apply backups (default: {DEFAULT_BACKUP_DIR})",
    )
    apply_parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Show planned changes without modifying preferences or writing a backup.",
    )

    diff_parser = subparsers.add_parser(
        "diff",
        help="Show differences between live Rex GUI preferences and the snapshot.",
    )
    diff_parser.add_argument(
        "snapshot",
        nargs="?",
        type=Path,
        default=DEFAULT_SNAPSHOT,
        help=f"Snapshot plist path (default: {DEFAULT_SNAPSHOT})",
    )
    diff_parser.add_argument(
        "--domain",
        default=DOMAIN,
        help=f"macOS defaults domain or plist path (default: {DOMAIN})",
    )
    diff_parser.add_argument(
        "--exit-code",
        action="store_true",
        help="Exit with status 1 if differences exist.",
    )
    diff_parser.add_argument(
        "-v",
        "--verbose",
        action="store_true",
        help="Also report count of excluded non-portable keys.",
    )

    return parser


def main(argv: list[str] | None = None) -> int:
    parser = build_parser()
    args = parser.parse_args(argv)
    snapshot_path = args.snapshot.expanduser()

    try:
        if args.command == "capture":
            capture(
                snapshot_path,
                domain=args.domain,
                backup_dir=args.backup_dir.expanduser(),
                verbose=args.verbose,
            )
            return 0
        if args.command == "apply":
            apply(
                snapshot_path,
                domain=args.domain,
                backup_dir=args.backup_dir.expanduser(),
                dry_run=args.dry_run,
            )
            return 0
        if args.command == "diff":
            plan = diff(
                snapshot_path,
                domain=args.domain,
                verbose=args.verbose,
            )
            return 1 if (args.exit_code and plan.has_changes) else 0
    except (FileNotFoundError, RuntimeError, ValueError, TypeError, IOError) as exc:
        print(f"Error: {exc}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
