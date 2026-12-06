"""Check interface health on every device and write a CSV report.

Flags any interface that is enabled but has its line protocol down: usually a cable,
speed/duplex or far-end problem worth a ticket.

Usage:
    python scripts/health_check.py --inventory inventory.yaml --report health_report.csv
"""

from __future__ import annotations

import argparse
import csv
import sys

from netlab import connect, get_credentials, load_inventory, parse_ip_int_brief, select_devices


def problems(rows: list[dict]) -> list[dict]:
    """Interfaces that are turned on but not working."""
    return [r for r in rows if r["status"] == "up" and r["protocol"] == "down"]


def main(argv: list[str] | None = None, connector=connect) -> int:
    parser = argparse.ArgumentParser(description="Interface health check.")
    parser.add_argument("--inventory", default="inventory.yaml")
    parser.add_argument("--device", action="append")
    parser.add_argument("--report", default="health_report.csv")
    args = parser.parse_args(argv)

    devices = select_devices(load_inventory(args.inventory), args.device)
    username, password = get_credentials()
    all_rows, issues, unreachable = [], 0, 0

    for device in devices:
        try:
            conn = connector(device, username, password)
            try:
                rows = parse_ip_int_brief(conn.send_command("show ip interface brief"))
            finally:
                conn.disconnect()
        except Exception as exc:
            unreachable += 1
            print(f"[UNREACHABLE] {device.name}: {exc}")
            continue
        bad = problems(rows)
        issues += len(bad)
        print(f"[{'WARN' if bad else ' OK '}] {device.name}: {len(rows)} interfaces, {len(bad)} with protocol down")
        for r in bad:
            print(f"        {r['interface']} is up/down")
        all_rows += [{"device": device.name, **r} for r in rows]

    with open(args.report, "w", newline="") as fh:
        writer = csv.DictWriter(fh, fieldnames=["device", "interface", "ip", "status", "protocol"])
        writer.writeheader()
        writer.writerows(all_rows)
    print(f"\nReport saved to {args.report}")
    return 1 if (issues or unreachable) else 0


if __name__ == "__main__":
    sys.exit(main())
