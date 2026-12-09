# Lab 3: Network Automation with Python and Netmiko

**Status: built and tested against a real Cisco Catalyst 9000 (IOS XE 17.15) on 6 Dec 2026.** Output: [sample-run.md](sample-run.md). Problems hit along the way: [troubleshooting.md](troubleshooting.md).

Three Python tools (plus a login checker) that do common network operations jobs over SSH, against real Cisco IOS XE devices:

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

- **Cisco DevNet Sandbox:** free IOS XE devices on the internet. You don't install anything. Sign in at developer.cisco.com/sandbox, find **"Catalyst 9000v Always On"** (or Catalyst 8000v) and click **Launch**. After a minute or two the sandbox page shows the hostname (`devnetsandboxiosxec9k.cisco.com`) and a username and password made just for your reservation.
  - It's shared with other people, so use it for **backups and health checks**. Only run `push_config.py --apply` on a device that's yours: a reserved sandbox or CML.
- **Cisco Modeling Labs (CML) Free:** runs a few real Cisco routers on your PC. Use it for practicing changes.

## Run it (Windows)

**Quickest way:** double-click `run-lab.cmd` (or right-click `run-lab.ps1`, Run with PowerShell). It installs the packages, asks for the sandbox hostname and login, runs the tests, a backup, a health check and a dry-run config push, and saves the output to `run-output-<date>.txt`.

**If a login fails** even though `ssh user@host` works, run `python scripts\ssh_auth_check.py --inventory inventory.yaml`. It shows which SSH login methods the device offers and which one accepts your credentials.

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
- **Backups are redacted.** Values after `secret`, `password`, `community`, `key-string`, `pre-shared-key`, `server-key`, `auth-key` and TACACS+/RADIUS `key` lines are replaced with `<removed>` (the Cisco type number, like `7`, is kept). Public SSH key hashes and commands like `crypto key generate` are left alone.
- **Dry run first.** `push_config.py` changes nothing without `--apply`.
- **Verify, then save.** After pushing, it re-reads the config, and only saves (`write memory`) if every line is really there. Otherwise it reports FAILED.
- **One bad device doesn't stop the run.** Each device succeeds or fails on its own, and the exit code is 1 if anything failed, so it works in scheduled jobs.

## Tests and CI

`tests/test_scripts.py` (14 tests) uses a fake connection, so the logic is tested without a router: redaction (including the TACACS+ key case found on a real device), inventory parsing, dry run vs. apply, verification failure, the health report, and keyboard-interactive login against a throwaway local SSH server. GitHub Actions runs the tests on every push (`.github/workflows/tests.yml` at the repo root).

## Ideas to extend it

- Compare today's backup with yesterday's and alert on unexpected changes (configuration drift).
- Add `show version` parsing to report software versions across devices: the "which devices need patching?" question.
- Add an Ansible playbook that does the same backup, to compare the two approaches.

## What I learned

- **Real devices catch what test data misses.** The first real backup still contained a TACACS+ key, because my redaction only looked for words like `secret` and `password`. I fixed it and added a test built from the exact lines on the switch.
- **Troubleshoot from the bottom up, even in code.** When the first sandbox wouldn't connect, I checked DNS, then whether the host answered on any port, then a second Cisco host. The problem was the remote router, not my script, and swapping devices only took an inventory change.
- **Split "credentials" from "tooling."** When the script's login failed but manual SSH worked, testing the same account both ways narrowed it down. I added a login checker, but I didn't confirm the root cause, and the log says so instead of claiming a fix I couldn't prove.
- **Never trust user input.** A pasted `https://` link broke the hostname, so the script now cleans the input and prints the host it will use.
- **Dry runs make changes safer.** Showing the exact lines a change will add before pushing anything is the same idea as a change window at work: know what you're changing before you change it.
