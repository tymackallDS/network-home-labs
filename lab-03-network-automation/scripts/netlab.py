"""Shared helpers: inventory loading, credentials, connections and secret redaction."""

from __future__ import annotations

import getpass
import os
import re
from dataclasses import dataclass
from pathlib import Path

import yaml

# Words that come right before a secret in Cisco configs. We match whole words only,
# so harmless lines like "service password-encryption" are left alone.
SECRET_WORDS = {"secret", "password", "community", "key-string", "pre-shared-key"}


@dataclass
class Device:
    name: str
    host: str
    device_type: str = "cisco_ios"
    port: int = 22


def load_inventory(path: str | Path) -> list[Device]:
    """Read devices from a YAML inventory file."""
    data = yaml.safe_load(Path(path).read_text()) or {}
    devices = []
    for entry in data.get("devices", []):
        if "name" not in entry or "host" not in entry:
            raise ValueError(f"Inventory entry needs 'name' and 'host': {entry}")
        devices.append(
            Device(
                name=entry["name"],
                host=entry["host"],
                device_type=entry.get("device_type", "cisco_ios"),
                port=int(entry.get("port", 22)),
            )
        )
    if not devices:
        raise ValueError(f"No devices found in {path}")
    return devices


def select_devices(devices: list[Device], names: list[str] | None) -> list[Device]:
    """Keep only the named devices (all of them when no names are given)."""
    if not names:
        return devices
    wanted = set(names)
    chosen = [d for d in devices if d.name in wanted]
    missing = wanted - {d.name for d in chosen}
    if missing:
        raise ValueError(f"Not in inventory: {', '.join(sorted(missing))}")
    return chosen


def get_credentials() -> tuple[str, str]:
    """Credentials come from environment variables or a prompt, never from files in the repo."""
    username = os.environ.get("NET_USERNAME") or input("Username: ")
    password = os.environ.get("NET_PASSWORD") or getpass.getpass("Password: ")
    return username, password


def connect(device: Device, username: str, password: str):
    """Open an SSH session with Netmiko."""
    from netmiko import ConnectHandler  # imported here so tests can run without a device

    return ConnectHandler(
        device_type=device.device_type,
        host=device.host,
        port=device.port,
        username=username,
        password=password,
        conn_timeout=15,
    )


def redact(config: str) -> str:
    """Replace secrets in a config with <removed> so backups are safe to share."""
    clean = []
    for line in config.splitlines():
        tokens = line.split()
        for i, token in enumerate(tokens):
            if token.lower() in SECRET_WORDS and i < len(tokens) - 1:
                indent = line[: len(line) - len(line.lstrip())]
                line = indent + " ".join(tokens[: i + 1]) + " <removed>"
                break
        clean.append(line)
    return "\n".join(clean) + ("\n" if config.endswith("\n") else "")


_IP_INT_BRIEF = re.compile(
    r"^(?P<interface>\S+)\s+(?P<ip>\S+)\s+\S+\s+\S+\s+"
    r"(?P<status>administratively down|up|down)\s+(?P<protocol>up|down)\s*$"
)


def parse_ip_int_brief(output: str) -> list[dict]:
    """Turn 'show ip interface brief' output into a list of rows."""
    rows = []
    for line in output.splitlines():
        match = _IP_INT_BRIEF.match(line.strip())
        if match:
            rows.append(match.groupdict())
    return rows
