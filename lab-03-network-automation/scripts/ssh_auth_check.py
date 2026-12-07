"""Check which SSH login methods a device offers and which one accepts your login.

Useful when `ssh user@host` works but a script gets "Authentication failed".
Never prints the password.

Usage:
    python scripts/ssh_auth_check.py --inventory inventory.yaml
"""

from __future__ import annotations

import argparse
import socket
import sys

import paramiko

from netlab import get_credentials, load_inventory, select_devices


def _transport(host: str, port: int) -> paramiko.Transport:
    sock = socket.create_connection((host, port), timeout=15)
    t = paramiko.Transport(sock)
    t.start_client(timeout=15)
    return t


def offered_methods(host: str, port: int, username: str) -> list[str]:
    t = _transport(host, port)
    try:
        t.auth_none(username)
        return ["none"]
    except paramiko.BadAuthenticationType as exc:
        return list(exc.allowed_types)
    finally:
        t.close()


def try_method(host: str, port: int, username: str, password: str, method: str) -> str:
    t = _transport(host, port)
    try:
        if method == "password":
            t.auth_password(username, password, fallback=False)
        else:
            t.auth_interactive(username, lambda title, instr, prompts: [password for _ in prompts])
        return "accepted" if t.is_authenticated() else "rejected"
    except paramiko.BadAuthenticationType:
        return "not offered"
    except paramiko.AuthenticationException:
        return "rejected"
    finally:
        t.close()


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="SSH login method check.")
    parser.add_argument("--inventory", default="inventory.yaml")
    parser.add_argument("--device", action="append")
    args = parser.parse_args(argv)

    username, password = get_credentials()
    ok = True
    for device in select_devices(load_inventory(args.inventory), args.device):
        try:
            methods = offered_methods(device.host, device.port, username)
        except OSError as exc:
            print(f"[FAIL] {device.name}: can't reach {device.host}:{device.port} ({exc})")
            ok = False
            continue
        print(f"{device.name}: server offers {', '.join(methods)}")
        results = {m: try_method(device.host, device.port, username, password, m)
                   for m in ("password", "keyboard-interactive")}
        for m, r in results.items():
            print(f"  {m:<21} {r}")
        if "accepted" not in results.values():
            print("  -> Neither method accepted the login: check the username and password.")
            ok = False
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
