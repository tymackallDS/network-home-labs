# Troubleshooting log

Real problems I hit while running this lab, and how I narrowed them down.

## 1. "TCP connection to device failed" (6 Dec 2026)

**Symptom.** The first run against the Cisco DevNet *Catalyst 8000v Always On* sandbox failed before login:

```
== Backup ==
[FAIL] sandbox-iosxe (devnetsandboxiosxec8k.cisco.com): TCP connection to device failed.
...
Device settings: cisco_ios devnetsandboxiosxec8k.cisco.com:22

0/1 backups succeeded
```

The script handled it cleanly: it reported the failure for that device, kept going and exited normally instead of crashing.

**Narrowing it down, one layer at a time:**

| Check | Result | What it ruled out |
|---|---|---|
| Unit tests (no network) | 12 passed | The code itself |
| DNS lookup for `devnetsandboxiosxec8k.cisco.com` | Resolved to 131.226.217.182 | Typo in the hostname, DNS problems |
| HTTPS to the same host in a browser | No response at all | Just SSH/port 22 being blocked |
| HTTPS to the *Catalyst 9000v* sandbox (`devnetsandboxiosxec9k.cisco.com`) | Answered (certificate warning, as expected) | My PC, home network or ISP blocking Cisco |

**Conclusion.** The name resolved but the host answered on no port, while another Cisco host on the same network answered. The problem was on the remote router, not in my code or my network. The DevNet community forum showed the same always-on sandboxes going down from time to time.

**Fix.** Ended the Catalyst 8000v reservation, launched the *Catalyst 9000v Always On* sandbox instead, and pointed the inventory at `devnetsandboxiosxec9k.cisco.com`. No code changes were needed, because the device is just an entry in `inventory.yaml`.

**Takeaway.** Work from the bottom up: is the name right (DNS), is the host up (any port), is the service up (port 22), and only then is it the login or the code.

## 2. "Python was not found" on the first run

**Symptom.** `run-lab.ps1` stopped immediately with *"Python was not found; run without arguments to install from the Microsoft Store"*, even though Python 3.13 was installed.

**Cause.** The Python installer didn't add `python` to PATH, so Windows used its built-in `python` shortcut, which just points to the Microsoft Store.

**Fix.** The script now looks for a real interpreter in order: the `py` launcher, a `python` on PATH that isn't the Store shortcut, then the default install folders. It also cleans up a half-made `.venv` left by a failed run.

## 3. "Authentication to device failed" when `ssh` by hand worked

**Symptom.** Against the Catalyst 9000v sandbox the script reached the router but was refused: *Authentication to device failed.* Logging in by hand with `ssh tymackal@devnetsandboxiosxec9k.cisco.com` and the same password worked.

**Theory.** The OpenSSH client logs in with *keyboard-interactive* authentication, while Paramiko (the SSH library under Netmiko) tries plain *password* authentication first and doesn't always fall back. Some devices only accept one of them.

**What I did.**

- Added `scripts/ssh_auth_check.py`, which asks the server which methods it offers and tries each one separately, without printing the password.
- Made `connect()` retry with keyboard-interactive if the normal login is rejected.
- Proved the fallback with a unit test: a throwaway local SSH server that only accepts keyboard-interactive. Stock Paramiko is refused, the lab's client logs in.

**Result.** The next run logged in, backed up the config and ran the health check. But the login check showed the sandbox accepting *both* methods:

```
sandbox-iosxe: server offers publickey, keyboard-interactive, password
  password              accepted
  keyboard-interactive  accepted
```

So I can't claim the fallback was what fixed it. The earlier failure was more likely the password itself, for example an extra character picked up when pasting into a hidden prompt, or a brand-new sandbox account that wasn't active yet. **Root cause not confirmed.** I kept the fallback and the checker because they make the tool work on devices that do require keyboard-interactive, and the checker now answers the question "is it my credentials or my code?" in one step.

**Takeaway.** Test the same credentials two different ways (by hand and by script) to split "credentials" from "tooling", and don't claim a fix you didn't prove.

## 4. Hostname entered as a URL

**Symptom.** *TCP connection to device failed* with `Device settings: cisco_ios https://devnetsandboxiosxec9k.cisco.com:22`.

**Cause.** The sandbox page shows the dashboard as a link (`https://...`), and that got pasted into the hostname prompt. SSH needs the bare hostname.

**Fix.** `run-lab.ps1` now cleans the input: it strips `https://`, `ssh user@` and anything after a `/`, then prints `Connecting to <host>` so you can see what it will use.

## 5. A TACACS+ key slipped through the redaction

**Found by:** reading the first real backup instead of assuming the redaction worked.

```
tacacs server sandboxtacacs
 address ipv4 10.17.248.43
 key 7 030D480E05...        <- still in the "redacted" backup
```

**Cause.** The redaction only looked for words like `secret`, `password` and `community`. TACACS+ and RADIUS server blocks store their shared key on a line that just starts with `key`. A Type 7 value like this is reversible in seconds, so it's effectively plain text.

**Fix.** `redact()` now also removes the value when `key` starts a line or is followed by a Cisco type number (`key 0 ...`, `key 7 ...`), plus `server-key` and `auth-key`. It keeps the type number so you can still see *what kind* of secret was there, and leaves public SSH key hashes and commands like `crypto key generate rsa` alone. A new unit test uses the exact lines from the real device.

**Takeaway.** Test data from a real device catches what made-up test data misses. The backup file on my PC was regenerated after the fix, and backups are never committed to Git anyway.
