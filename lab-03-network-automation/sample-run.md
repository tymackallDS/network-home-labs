# Sample run

Real output from `run-lab.cmd` against the Cisco DevNet **Catalyst 9000v Always On** sandbox (`devnetsandboxiosxec9k.cisco.com`, hostname `Cat9k-Lab7`, IOS XE 17.15) on **6 December 2026, 10:19 PM ET**. No passwords appear anywhere below: the scripts read them from environment variables and never print them.

## Unit tests

```
== Unit tests ==
.............                                                            [100%]
13 passed in 0.31s
```

(14 now: the redaction test from [troubleshooting.md](troubleshooting.md#5-a-tacacs-key-slipped-through-the-redaction) was added after this run.)

## SSH login check

```
== SSH login check ==
sandbox-iosxe: server offers publickey, keyboard-interactive, password
  password              accepted
  keyboard-interactive  accepted
```

## Backup

```
== Backup ==
[ OK ] sandbox-iosxe -> backups\sandbox-iosxe_20261206-221932.cfg

1/1 backups succeeded
```

The backup is 2,285 lines (50 KB). It stays out of Git (`.gitignore`), but here's an excerpt showing the redaction:

```
version 17.15
service tcp-keepalives-in
service tcp-keepalives-out
service timestamps debug datetime msec localtime
service timestamps log datetime msec localtime
service password-encryption
service internal
!
hostname Cat9k-Lab7
!
...
enable password <removed>
!
username dev privilege 15 secret <removed>
username yahoui privilege 15 secret <removed>
username admin privilege 15 secret <removed>
...
tacacs server sandboxtacacs
 address ipv4 10.17.248.43
 key 7 <removed>
```

The `key 7 <removed>` line is what the redaction looks like *after* the fix described in [troubleshooting.md](troubleshooting.md#5-a-tacacs-key-slipped-through-the-redaction): the first version of the script left that TACACS+ key in the file.

## Health check

```
== Health check ==
[ OK ] sandbox-iosxe: 29 interfaces, 0 with protocol down

Report saved to health_report.csv
```

"Problem" means *enabled but protocol down*. Interfaces an admin has shut down on purpose (`administratively down`) aren't flagged. Physical and logical interfaces from the report (18 loopbacks not shown):

| Interface | IP | Status | Protocol |
|---|---|---|---|
| Vlan1 | unassigned | up | up |
| GigabitEthernet0/0 | 10.10.20.66 | up | up |
| GigabitEthernet1/0/1 | unassigned | up | up |
| GigabitEthernet1/0/2 | unassigned | up | up |
| GigabitEthernet1/0/3 | unassigned | administratively down | down |
| GigabitEthernet1/0/4 | 10.20.40.1 | up | up |
| GigabitEthernet1/0/5 | 192.168.1.1 | up | up |
| GigabitEthernet1/0/6 | unassigned | administratively down | down |
| GigabitEthernet1/0/7 | unassigned | up | up |
| GigabitEthernet1/0/8 | unassigned | administratively down | down |
| Port-channel1 | unassigned | down | down |

## Config push (dry run)

```
== Config push (dry run only) ==
Mode: DRY RUN (nothing will change)

=== sandbox-iosxe (devnetsandboxiosxec9k.cisco.com): WOULD CHANGE
Lines to add:
  ip ssh version 2
  login block-for 120 attempts 3 within 60
  logging buffered 16384
  ntp server 192.0.2.10
  no ip http server
```

The script compared the baseline in `snippets/standard_baseline.txt` with the device's running config and listed only the lines that are missing. Nothing was pushed: this is a shared device, and `--apply` is only for a device that's yours.
