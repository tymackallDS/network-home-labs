"""Back up the running config of every device in the inventory.

Usage:
    python scripts/backup_configs.py --inventory inventory.yaml
    python scripts/backup_configs.py --inventory inventory.yaml --device sandbox-iosxe

Each backup is saved as backups/<device>_<timestamp>.cfg with secrets removed.
"""

from __future__ import annotations

import argparse
import sys
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime
from pathlib import Path

from netlab import Device, connect, get_credentials, load_inventory, redact, select_devices


def backup_device(device: Device, username: str, password: str, out_dir: Path, connector=connect) -> Path:
    """Connect to one device, pull its running config and save a redacted copy."""
    conn = connector(device, username, password)
    try:
        config = conn.send_command("show running-config", read_timeout=60)
    finally:
        conn.disconnect()
    if "hostname" not in config:
        raise RuntimeError("Output doesn't look like a running config")
    stamp = datetime.now().strftime("%Y%m%d-%H%M%S")
    path = out_dir / f"{device.name}_{stamp}.cfg"
    path.write_text(redact(config))
    return path


def main(argv: list[str] | None = None, connector=connect) -> int:
    parser = argparse.ArgumentParser(description="Back up device running configs.")
    parser.add_argument("--inventory", default="inventory.yaml")
    parser.add_argument("--device", action="append", help="Only back up this device (repeatable)")
    parser.add_argument("--out", default="backups")
    args = parser.parse_args(argv)

    devices = select_devices(load_inventory(args.inventory), args.device)
    out_dir = Path(args.out)
    out_dir.mkdir(parents=True, exist_ok=True)
    username, password = get_credentials()

    def run(device: Device):
        try:
            return device, backup_device(device, username, password, out_dir, connector), None
        except Exception as exc:  # one bad device shouldn't stop the rest
            return device, None, exc

    failures = 0
    with ThreadPoolExecutor(max_workers=5) as pool:
        for device, path, error in pool.map(run, devices):
            if error:
                failures += 1
                print(f"[FAIL] {device.name} ({device.host}): {error}")
            else:
                print(f"[ OK ] {device.name} -> {path}")
    print(f"\n{len(devices) - failures}/{len(devices)} backups succeeded")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
