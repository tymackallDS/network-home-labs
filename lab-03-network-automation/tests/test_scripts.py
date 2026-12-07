"""Unit tests. No real devices needed: a fake connection stands in for Netmiko."""

import sys
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts"))

import backup_configs  # noqa: E402
import health_check  # noqa: E402
import push_config  # noqa: E402
from netlab import Device, load_inventory, parse_ip_int_brief, redact, select_devices  # noqa: E402

RUNNING_CONFIG = """\
hostname R1
service password-encryption
enable secret 9 $9$abcdefg
username admin privilege 15 secret 9 $9$hijklmn
snmp-server community public RO
ip ssh version 2
interface GigabitEthernet1
 ip address 10.0.0.1 255.255.255.0
end
"""

IP_INT_BRIEF = """\
Interface              IP-Address      OK? Method Status                Protocol
GigabitEthernet1       10.0.0.1        YES NVRAM  up                    up
GigabitEthernet2       unassigned      YES NVRAM  administratively down down
GigabitEthernet3       10.0.3.1        YES manual up                    down
Loopback0              1.1.1.1         YES manual up                    up
"""


class FakeConnection:
    """Behaves like a Netmiko connection, enough for these scripts."""

    def __init__(self, config=RUNNING_CONFIG, brief=IP_INT_BRIEF):
        self.config = config
        self.brief = brief
        self.pushed = []
        self.saved = False
        self.closed = False

    def send_command(self, command, read_timeout=None):
        if command == "show running-config":
            return self.config
        if command == "show ip interface brief":
            return self.brief
        raise AssertionError(f"unexpected command {command}")

    def send_config_set(self, commands):
        self.pushed.extend(commands)
        self.config = self.config.replace("end\n", "\n".join(commands) + "\nend\n")

    def save_config(self):
        self.saved = True

    def disconnect(self):
        self.closed = True


@pytest.fixture
def inventory(tmp_path):
    path = tmp_path / "inventory.yaml"
    path.write_text("devices:\n  - name: r1\n    host: 10.0.0.1\n  - name: r2\n    host: 10.0.0.2\n    port: 2222\n")
    return path


@pytest.fixture(autouse=True)
def creds(monkeypatch):
    monkeypatch.setenv("NET_USERNAME", "admin")
    monkeypatch.setenv("NET_PASSWORD", "lab")


# ---------- netlab helpers ----------

def test_redact_removes_secrets_but_keeps_normal_lines():
    clean = redact(RUNNING_CONFIG)
    assert "$9$" not in clean
    assert "public" not in clean
    assert "enable secret 9 <removed>" in clean  # type number kept, secret removed
    assert "username admin privilege 15 secret 9 <removed>" in clean
    assert "snmp-server community <removed>" in clean
    assert "service password-encryption" in clean  # not a secret
    assert " ip address 10.0.0.1 255.255.255.0" in clean  # indentation kept


def test_load_inventory_and_select(inventory):
    devices = load_inventory(inventory)
    assert [d.name for d in devices] == ["r1", "r2"]
    assert devices[1].port == 2222
    assert devices[0].device_type == "cisco_ios"
    assert [d.name for d in select_devices(devices, ["r2"])] == ["r2"]
    with pytest.raises(ValueError):
        select_devices(devices, ["r9"])


def test_load_inventory_rejects_bad_entries(tmp_path):
    bad = tmp_path / "bad.yaml"
    bad.write_text("devices:\n  - name: r1\n")
    with pytest.raises(ValueError):
        load_inventory(bad)


def test_parse_ip_int_brief():
    rows = parse_ip_int_brief(IP_INT_BRIEF)
    assert len(rows) == 4
    assert rows[1]["status"] == "administratively down"
    assert rows[2] == {"interface": "GigabitEthernet3", "ip": "10.0.3.1", "status": "up", "protocol": "down"}


# ---------- backup ----------

def test_backup_writes_redacted_file(tmp_path):
    conn = FakeConnection()
    path = backup_configs.backup_device(Device("r1", "10.0.0.1"), "u", "p", tmp_path, lambda *a: conn)
    text = path.read_text()
    assert path.name.startswith("r1_") and path.suffix == ".cfg"
    assert "hostname R1" in text and "$9$" not in text
    assert conn.closed


def test_backup_main_reports_failures(inventory, tmp_path, capsys):
    def connector(device, *_):
        if device.name == "r2":
            raise TimeoutError("no route to host")
        return FakeConnection()

    code = backup_configs.main(["--inventory", str(inventory), "--out", str(tmp_path / "b")], connector)
    out = capsys.readouterr().out
    assert code == 1
    assert "[ OK ] r1" in out and "[FAIL] r2" in out
    assert len(list((tmp_path / "b").glob("r1_*.cfg"))) == 1


# ---------- push ----------

def test_read_snippet_skips_comments(tmp_path):
    snippet = tmp_path / "s.txt"
    snippet.write_text("! comment\n# also comment\n\nntp server 192.0.2.10\nip ssh version 2\n")
    assert push_config.read_snippet(snippet) == ["ntp server 192.0.2.10", "ip ssh version 2"]


def test_dry_run_changes_nothing():
    conn = FakeConnection()
    status, details = push_config.push_device(
        Device("r1", "10.0.0.1"), ["ntp server 192.0.2.10"], "u", "p", apply=False, connector=lambda *a: conn)
    assert status == "WOULD CHANGE" and "ntp server 192.0.2.10" in details
    assert conn.pushed == [] and not conn.saved


def test_apply_pushes_verifies_and_saves():
    conn = FakeConnection()
    status, details = push_config.push_device(
        Device("r1", "10.0.0.1"), ["ntp server 192.0.2.10"], "u", "p", apply=True, connector=lambda *a: conn)
    assert status == "CHANGED"
    assert "+ntp server 192.0.2.10" in details
    assert "$9$" not in details
    assert conn.saved and conn.closed


def test_already_compliant_is_no_change():
    conn = FakeConnection()
    status, _ = push_config.push_device(
        Device("r1", "10.0.0.1"), ["ip ssh version 2"], "u", "p", apply=True, connector=lambda *a: conn)
    assert status == "NO CHANGE" and conn.pushed == []


def test_apply_reports_failure_when_device_rejects_change():
    conn = FakeConnection()
    conn.send_config_set = lambda commands: None  # device silently ignores the change
    status, details = push_config.push_device(
        Device("r1", "10.0.0.1"), ["ntp server 192.0.2.10"], "u", "p", apply=True, connector=lambda *a: conn)
    assert status == "FAILED" and not conn.saved


# ---------- health check ----------

def test_health_check_flags_up_down_and_writes_csv(inventory, tmp_path, capsys):
    report = tmp_path / "report.csv"
    code = health_check.main(["--inventory", str(inventory), "--report", str(report)], lambda *a: FakeConnection())
    out = capsys.readouterr().out
    assert code == 1
    assert "GigabitEthernet3 is up/down" in out
    lines = report.read_text().splitlines()
    assert lines[0] == "device,interface,ip,status,protocol"
    assert len(lines) == 1 + 8  # 4 interfaces x 2 devices


def test_keyboard_interactive_fallback_logs_in():
    """A device that only accepts keyboard-interactive (like DevNet's always-on sandboxes)."""
    import socket
    import threading

    import paramiko

    import netlab

    key = paramiko.RSAKey.generate(1024)

    class Server(paramiko.ServerInterface):
        def get_allowed_auths(self, username):
            return "keyboard-interactive,password"

        def check_auth_password(self, username, password):
            return paramiko.AUTH_FAILED  # password method always fails, as on the sandbox

        def check_auth_interactive(self, username, submethods):
            return paramiko.InteractiveQuery("", "", ("Password: ", False))

        def check_auth_interactive_response(self, responses):
            return paramiko.AUTH_SUCCESSFUL if responses == ["s3cret"] else paramiko.AUTH_FAILED

    listener = socket.socket()
    listener.bind(("127.0.0.1", 0))
    listener.listen(2)
    port = listener.getsockname()[1]

    def serve():
        for _ in range(2):
            conn, _ = listener.accept()
            t = paramiko.Transport(conn)
            t.add_server_key(key)
            t.start_server(server=Server())

    threading.Thread(target=serve, daemon=True).start()

    def login(client_class):
        client = client_class()
        client.set_missing_host_key_policy(paramiko.AutoAddPolicy())
        try:
            client.connect("127.0.0.1", port=port, username="u", password="s3cret",
                           look_for_keys=False, allow_agent=False, timeout=5)
            return True
        except paramiko.AuthenticationException:
            return False
        finally:
            client.close()

    assert login(paramiko.SSHClient) is False          # stock client: rejected
    assert login(netlab._keyboard_interactive_client()) is True  # lab client: logged in


def test_redact_tacacs_and_radius_keys():
    """Found on a real Catalyst 9000 backup: the TACACS+ key slipped through."""
    config = (
        "tacacs server sandboxtacacs\n"
        " address ipv4 10.0.0.5\n"
        " key 7 030D480E050E351445\n"
        "radius server r1\n"
        " key 0 PlainTextKey\n"
        "ip ssh pubkey-chain\n"
        "  key-hash ssh-rsa AC64DAD4BA206A3449A5A8FD76F93903\n"
        "crypto key generate rsa modulus 2048\n"
        "username admin privilege 15 secret 9 $9$abc\n"
    )
    out = redact(config)
    assert "030D480E050E351445" not in out
    assert "PlainTextKey" not in out
    assert "$9$abc" not in out
    assert " key 7 <removed>" in out
    assert "username admin privilege 15 secret 9 <removed>" in out
    # Not secrets: left alone
    assert "key-hash ssh-rsa AC64DAD4BA206A3449A5A8FD76F93903" in out
    assert "crypto key generate rsa modulus 2048" in out
