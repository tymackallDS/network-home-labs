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
    assert "enable secret <removed>" in clean
    assert "username admin privilege 15 secret <removed>" in clean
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
