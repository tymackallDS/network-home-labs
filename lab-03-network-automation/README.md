# Lab 3: Network Automation with Python and Netmiko

Three Python tools that do common network operations jobs over SSH, against real Cisco IOS XE devices:

| Script | What it does | Real-world use |
|---|---|---|
| `backup_configs.py` | Saves every device's running config, with passwords and keys stripped out | Nightly backups; a known-good copy before any change |
| `push_config.py` | Pushes a config change, **dry run by default**, then checks it worked, saves it and prints a before/after diff | Rolling out a standard baseline or a STIG-style fix to many devices the same way |
| `health_check.py` | Finds interfaces that are enabled but down, and writes a CSV report | Quick checks after a migration or maintenance window |

**Skills shown:** Python, Netmiko/SSH, YAML inventories, configuration management, change safety (dry run, verify, record), handling secrets safely, unit testing with mocks, CI with GitHub Actions.

## How it works

```mermaid
flowchart LR
    INV["inventory.yaml<br/>(devices)"] --> S["Python scripts"]
    ENV["NET_USERNAME / NET_PASSWORD<br/>(env vars, never in git)"] --> S
    S -->|"SSH (Netmiko)"| D1["IOS XE device 1"]
    S -->|"SSH (Netmiko)"| D2["IOS XE device 2"]
    S --> OUT["backups/*.cfg (redacted)<br/>health_report.csv<br/>change diffs"]
```

## Devices to practice on (free)

- **Cisco DevNet Sandbox:** a free IOS XE router (Catalyst 8000V) on the internet. You don't install anything. Sign in at devnetsandbox.cisco.com, open the **"IOS XE on Catalyst 8000 Always-On"** tile and click **Launch**. After a minute or two, the **Quick Access** tab shows the hostname (currently `devnetsandboxiosxe.cisco.com`) and a username and password made just for your session.
  - It's shared with other people, so use it for **backups and health checks**. Only run `push_config.py --apply` on a device that's yours: a reserved sandbox or CML.
- **Cisco Modeling Labs (CML) Free:** runs a few real Cisco routers on your PC. Use it for practicing changes.

## Run it (Windows)

**Quickest way:** right-click `run-lab.ps1` and choose **Run with PowerShell**. It installs the packages, asks for the sandbox login, and runs the tests, a backup, a health check and a dry-run config push.

Or step by step:

```powershell
# one-time setup
cd lab-03-network-automation
python -m venv .venv
.venv\Scripts\activate
pip install -r requirements-dev.txt

# credentials for this window only (never saved to a file)
$env:NET_USERNAME = "admin"
$env:NET_PASSWORD = Read-Host "Device password"

python scripts\backup_configs.py --inventory inventory.yaml
python scripts\health_check.py --inventory inventory.yaml --report health_report.csv
python scripts\push_config.py --inventory inventory.yaml --snippet snippets\standard_baseline.txt          # dry run
python scripts\push_config.py --inventory inventory.yaml --snippet snippets\standard_baseline.txt --apply  # real change (your own device only)

# run the tests (no devices needed)
python -m pytest -q
```

## Safety built in

- **No credentials in the repo.** They come from environment variables or a prompt.
- **Backups are redacted.** Lines with `secret`, `password`, `community`, `key-string` or `pre-shared-key` have the value replaced with `<removed>`.
- **Dry run first.** `push_config.py` changes nothing without `--apply`.
- **Verify, then save.** After pushing, it re-reads the config, and only saves (`write memory`) if every line is really there. Otherwise it reports FAILED.
- **One bad device doesn't stop the run.** Each device succeeds or fails on its own, and the exit code is 1 if anything failed, so it works in scheduled jobs.

## Tests and CI

`tests/test_scripts.py` uses a fake connection, so the logic is tested without a router: redaction, inventory parsing, dry run vs. apply, verification failure, and the health report. GitHub Actions runs the tests on every push (`.github/workflows/tests.yml` at the repo root).

## Ideas to extend it

- Compare today's backup with yesterday's and alert on unexpected changes (configuration drift).
- Add `show version` parsing to report software versions across devices: the "which devices need patching?" question.
- Add an Ansible playbook that does the same backup, to compare the two approaches.

## What I learned

*(Fill in after you run it against a real device.)*
