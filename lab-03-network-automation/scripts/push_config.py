"""Push a block of config commands to devices, safely.

Dry run is the default: it shows what would change and touches nothing.

Usage:
    python scripts/push_config.py --snippet snippets/standard_baseline.txt            # dry run
    python scripts/push_config.py --snippet snippets/standard_baseline.txt --apply    # make the change

With --apply, each device is changed, checked, and saved. The before/after diff is printed
so every change has a record, like a change ticket.
"""

from __future__ import annotations

import argparse
import difflib
import sys
from pathlib import Path

from netlab import Device, connect, get_credentials, load_inventory, redact, select_devices


def read_snippet(path: str | Path) -> list[str]:
    """Read config lines, skipping blanks and comment lines that start with '!' or '#'."""
    lines = []
    for raw in Path(path).read_text().splitlines():
        stripped = raw.strip()
        if stripped and not stripped.startswith(("!", "#")):
            lines.append(raw.rstrip())
    if not lines:
        raise ValueError(f"No commands found in {path}")
    return lines


def missing_lines(commands: list[str], running_config: str) -> list[str]:
    """Commands that don't appear in the running config yet (a simple check, good for global lines)."""
    present = {line.strip() for line in running_config.splitlines()}
    return [cmd for cmd in commands if cmd.strip() not in present]


def config_diff(before: str, after: str, name: str) -> str:
    """Unified diff of two configs, with secrets removed."""
    return "".join(
        difflib.unified_diff(
            redact(before).splitlines(keepends=True),
            redact(after).splitlines(keepends=True),
            fromfile=f"{name} (before)",
            tofile=f"{name} (after)",
        )
    )


def push_device(device: Device, commands: list[str], username: str, password: str,
                apply: bool, connector=connect) -> tuple[str, str]:
    """Returns (status, details) for one device."""
    conn = connector(device, username, password)
    try:
        before = conn.send_command("show running-config", read_timeout=60)
        needed = missing_lines(commands, before)
        if not needed:
            return "NO CHANGE", "Already compliant."
        if not apply:
            return "WOULD CHANGE", "Lines to add:\n  " + "\n  ".join(needed)
        conn.send_config_set(commands)
        after = conn.send_command("show running-config", read_timeout=60)
        still_missing = missing_lines(commands, after)
        if still_missing:
            return "FAILED", "Not in config after push:\n  " + "\n  ".join(still_missing)
        conn.save_config()
        return "CHANGED", config_diff(before, after, device.name)
    finally:
        conn.disconnect()


def main(argv: list[str] | None = None, connector=connect) -> int:
    parser = argparse.ArgumentParser(description="Push config to devices (dry run by default).")
    parser.add_argument("--inventory", default="inventory.yaml")
    parser.add_argument("--snippet", required=True, help="File with config commands")
    parser.add_argument("--device", action="append", help="Only this device (repeatable)")
    parser.add_argument("--apply", action="store_true", help="Actually make the change")
    args = parser.parse_args(argv)

    commands = read_snippet(args.snippet)
    devices = select_devices(load_inventory(args.inventory), args.device)
    username, password = get_credentials()
    print(f"Mode: {'APPLY' if args.apply else 'DRY RUN (nothing will change)'}\n")

    failures = 0
    for device in devices:
        try:
            status, details = push_device(device, commands, username, password, args.apply, connector)
        except Exception as exc:
            status, details = "FAILED", str(exc)
        if status == "FAILED":
            failures += 1
        print(f"=== {device.name} ({device.host}): {status}\n{details}\n")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
