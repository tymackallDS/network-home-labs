# Test results

Firewall: OPNsense 26.7 (`fw01.lab.local`). Tested 6 Dec 2026 with the automated test VMs in [`test-vms/`](test-vms/).

**Result: 17 of 17 tests passed.** Every blocked attempt shows in the firewall log, matched by the rule meant to block it.

## Configuration check

| Item | Result |
|---|---|
| Interfaces | WAN em0 10.0.2.15/24 (DHCP), LAN em1 192.168.56.101/24, GUEST em2 10.10.20.1/24, DMZ em3 10.10.30.1/24, all up ([screenshot](screenshots/01-interfaces-overview.jpg)) |
| GUEST DHCP | Dnsmasq range 10.10.20.100 to .199; the guest client leased 10.10.20.138 |
| Alias | RFC1918 = 10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16 |
| GUEST rules | 4 rules in order ([screenshot](screenshots/02-rules-guest.jpg)) |
| DMZ rules | 5 rules in order ([screenshot](screenshots/03-rules-dmz.jpg)) |
| Destination NAT | WAN TCP 8080 to 10.10.30.10:80, with linked WAN rule ([screenshot](screenshots/04-destination-nat.jpg)) |
| Hardening | No management access from WAN, SSH off, console menu password-protected, default-block logging on |

## From the Windows PC (LAN)

| # | Test | Expected | Result |
|---|---|---|---|
| 1 | Firewall GUI at http://192.168.56.101 | Loads | PASS |
| 2 | http://localhost:8080 through VirtualBox and the firewall's destination NAT | DMZ page loads | PASS ([screenshot](screenshots/06-dmz-page-via-port-forward.jpg)) |

## From `guest-client` (GUEST, 10.10.20.138)

[Console output](screenshots/08-guest-client-test-results.jpg)

| # | Test | Expected | Result |
|---|---|---|---|
| 3 | DHCP address in .100 to .199 | Allowed | PASS |
| 4a | Ping 1.1.1.1 | Allowed | PASS |
| 4b | DNS lookup via 10.10.20.1 | Allowed | PASS |
| 4c | HTTP to example.com | Allowed | PASS |
| 5 | Ping own gateway 10.10.20.1 | Allowed | PASS |
| 6 | HTTP to DMZ server 10.10.30.10 | Blocked | PASS |
| 7 | HTTP to firewall GUI on LAN (192.168.56.101) | Blocked | PASS |
| 7b | HTTP to firewall GUI on its own gateway (10.10.20.1) | Blocked | PASS |
| 7c | Ping the admin PC 192.168.56.1 | Blocked | PASS |

## From `dmz-web` (DMZ, 10.10.30.10)

[Console output](screenshots/07-dmz-web-test-results.jpg)

| # | Test | Expected | Result |
|---|---|---|---|
| 8a | DNS lookup via 10.10.30.1 | Allowed | PASS |
| 8 | `apk update` over HTTPS | Allowed | PASS |
| 9 | Ping a GUEST address (10.10.20.100) | Blocked | PASS |
| 9b | Ping the admin PC 192.168.56.1 | Blocked | PASS |
| 9c | HTTP to firewall GUI 192.168.56.101 | Blocked | PASS |
| 10 | Ping 1.1.1.1 | Blocked | PASS |

## Firewall log

[Live view screenshot](screenshots/05-live-log-blocks.jpg). Blocks recorded during the run:

| Source | Destination | Matched rule |
|---|---|---|
| 10.10.20.138 | 10.10.30.10 TCP/80 | GUEST: block all private networks |
| 10.10.20.138 | 192.168.56.101 TCP/80 | GUEST: block all private networks |
| 10.10.20.138 | 10.10.20.1 TCP/80 | GUEST: block all private networks |
| 10.10.20.138 | 192.168.56.1 ICMP | GUEST: block all private networks |
| 10.10.30.10 | 10.10.20.100 ICMP | DMZ: block all private networks |
| 10.10.30.10 | 192.168.56.1 ICMP | DMZ: block all private networks |
| 10.10.30.10 | 192.168.56.101 TCP/80 | DMZ: block all private networks |
| 10.10.30.10 | 1.1.1.1 ICMP | Default deny (nothing allows ICMP out of the DMZ) |

## Notes

- **Test 9 targeted an unused address.** The guest leased .138, not .100. The log still shows the firewall dropping the DMZ's packets with the DMZ block rule before they could go anywhere, so the rule is proven. The script now pings 10.10.20.1, which always exists.
- **Test 7b is the important one.** The firewall's GUEST address is itself a private address, so rule 3 also keeps guests off the management GUI. Only DNS and ping to it are allowed, by rules 1 and 2 above it.
- **Test 10 was dropped by the default deny**, not an explicit rule. That's least privilege working: only TCP 80 and 443 are allowed out of the DMZ, so everything else is denied without needing a rule.

## Later: guest network to the Lab 4 domain controller

When the Active Directory lab put a domain controller (DC01, 192.168.56.10) on the LAN, the guest test VM got four more checks: a control check (guest to internet TCP 443, allowed) and DNS, LDAP and SMB to DC01 (all blocked). Result on 8 Dec 2026: **13 of 13**. Details: [Lab 4 test results](../lab-04-active-directory/test-results.md).

Building Lab 4 also exposed that this firewall's LAN interface had been left on DHCP. See [Lab 4 troubleshooting #8](../lab-04-active-directory/troubleshooting.md); the LAN is now static at 192.168.56.101.
