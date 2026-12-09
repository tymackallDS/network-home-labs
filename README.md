# Network Home Labs

[![tests](https://github.com/tymackallDS/network-home-labs/actions/workflows/tests.yml/badge.svg)](https://github.com/tymackallDS/network-home-labs/actions/workflows/tests.yml)

Hands-on networking and systems labs I built while studying for the CCNA (exam January 2027). Each lab is a small but realistic piece of a company network, documented the way I'd document work on the job: design, configuration, verification, and break/fix troubleshooting.

| Lab | Platform | What it covers | Status |
|---|---|---|---|
| [1. Two-site enterprise network](lab-01-packet-tracer-two-site/) | Cisco Packet Tracer | VLANs, trunking, inter-VLAN routing, OSPF, DHCP, NAT/PAT, ACLs, SSH, port security | Built and tested, 6 break/fix tickets |
| [2. Segmented network with a firewall](lab-02-opnsense-firewall/) | OPNsense in VirtualBox | Firewall zones (LAN/Guest/DMZ), stateful rules, port forwarding, logging, hardening, automated testing | Built and tested (17/17) |
| [3. Network automation](lab-03-network-automation/) | Python + Netmiko, Cisco DevNet Sandbox | Config backups, safe config changes with verification, health checks, tests and CI | Built and tested on a Catalyst 9000 |
| [4. Active Directory behind the firewall](lab-04-active-directory/) | Windows Server 2022, Windows 11, VirtualBox | AD DS, DNS, DHCP, OUs and AGDLP groups, Group Policy, fine-grained password policy, help desk delegation, PowerShell onboarding/offboarding, help desk break/fix tickets | Built and tested (all 11 tests passed) |

## Skills

- **Routing and switching:** VLANs, 802.1Q, router-on-a-stick, OSPF, static and default routes
- **Network services:** DHCP, NAT/PAT, DNS, NTP
- **Security:** ACLs, firewall zones and rules, port security, DHCP snooping, BPDU guard, SSH-only management, hardening
- **Operations:** verification with `show` commands, structured troubleshooting, change control (dry run, verify, record)
- **Windows and identity:** Active Directory, Group Policy, DNS and DHCP on Windows Server, NTFS and share permissions, delegation, fine-grained password policy
- **Automation:** Python, Netmiko, PowerShell, YAML, Git, GitHub Actions CI

## How each lab is organized

- `README.md`: the goal, topology, addressing, build steps, test plan and break/fix tickets
- `configs/` or `scripts/`: everything needed to rebuild it
- `verification.md` / `test-results.md`: real output proving it works
- `troubleshooting.md`: problems I hit or caused on purpose, and how I fixed them
- `WALKTHROUGH.md` (Labs 2 and 4): step-by-step build instructions

## Related project

[Harbor Point Night Shift](https://github.com/tymackallDS/ccna-trouble-ticket): a free CCNA study game I built, with a simulated Cisco IOS CLI, hosted on AWS.

