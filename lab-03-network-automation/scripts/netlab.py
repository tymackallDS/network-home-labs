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
SECRET_WORDS = {"secret", "password", "community", "key-string", "pre-shared-key", "server-key", "auth-key"}
# Cisco's "type" numbers that come before an encoded secret (key 7 ..., secret 9 ...).
SECRET_TYPES = {"0", "5", "6", "7", "8", "9"}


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


def _keyboard_interactive_client():
    """A Paramiko client that tries keyboard-interactive login before plain password.

    Some devices (including Cisco's DevNet always-on sandboxes) only accept logins
    through keyboard-interactive, the method the OpenSSH client uses by default.
    Paramiko tries "password" first and doesn't always fall back.
    """
    import paramiko

    class Client(paramiko.SSHClient):
        def _auth(self, username, password, *args, **kwargs):
            if password is not None:
                def answer(title, instructions, prompts):
                    return [password for _ in prompts]
                try:
                    self._transport.auth_interactive(username, answer)
                    if self._transport.is_authenticated():
                        return
                except paramiko.SSHException:
                    pass  # not offered or rejected: try the normal methods below
            return super()._auth(username, password, *args, **kwargs)

    return Client


def connect(device: Device, username: str, password: str):
    """Open an SSH session with Netmiko.

    Tries the normal login first. If the device rejects it, retries using
    keyboard-interactive authentication.
    """
    from netmiko import ConnectHandler  # imported here so tests can run without a device
    from netmiko.exceptions import NetmikoAuthenticationException

    params = dict(
        device_type=device.device_type,
        host=device.host,
        port=device.port,
        username=username,
        password=password,
        conn_timeout=15,
    )
    try:
        return ConnectHandler(**params)
    except NetmikoAuthenticationException:
        client_class = _keyboard_interactive_client()
        from netmiko.ssh_dispatcher import CLASS_MAPPER

        base = CLASS_MAPPER[device.device_type]

        class KbdInteractive(base):
            def _get_ssh_client_instance(self):
                return client_class()

        return KbdInteractive(**params)


def _is_secret_key(tokens: list[str], i: int) -> bool:
    """'key' on its own is common ("crypto key generate"), so only treat it as a secret
    when it starts the line (tacacs/radius server blocks) or is followed by a type number."""
    if tokens[i].lower() != "key" or i == len(tokens) - 1:
        return False
    return i == 0 or tokens[i + 1] in SECRET_TYPES


def redact(config: str) -> str:
    """Replace secrets in a config with <removed> so backups are safe to share."""
    clean = []
    for line in config.splitlines():
        tokens = line.split()
        for i, token in enumerate(tokens):
            if (token.lower() in SECRET_WORDS and i < len(tokens) - 1) or _is_secret_key(tokens, i):
                keep = i + 1
                if keep < len(tokens) - 1 and tokens[keep] in SECRET_TYPES:
                    keep += 1  # keep the type number, e.g. "key 7 <removed>"
                indent = line[: len(line) - len(line.lstrip())]
                line = indent + " ".join(tokens[:keep]) + " <removed>"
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
