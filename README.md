# Network Home Labs

[![tests](https://github.com/tymackallDS/network-home-labs/actions/workflows/tests.yml/badge.svg)](https://github.com/tymackallDS/network-home-labs/actions/workflows/tests.yml)

Hands-on networking labs I'm building while studying for the CCNA (exam January 2027). Each lab is a small but realistic piece of an enterprise network, documented the way I'd document work on the job: design, configuration, verification, and break/fix troubleshooting.

| Lab | Platform | What it covers | Status |
|---|---|---|---|
| [1. Two-site enterprise network](lab-01-packet-tracer-two-site/) | Cisco Packet Tracer | VLANs, trunking, inter-VLAN routing, OSPF, DHCP, NAT/PAT, ACLs, SSH, port security | Built and tested |
| [2. Segmented network with a firewall](lab-02-pfsense-firewall/) | OPNsense in VirtualBox | Firewall zones (LAN/Guest/DMZ), stateful rules, port forwarding, logging, hardening, automated testing | Built and tested (17/17) |
| [3. Network automation](lab-03-network-automation/) | Python + Netmiko, Cisco DevNet Sandbox | Config backups, safe config changes with verification, health checks, tests and CI | Built and tested on a Catalyst 9000 |
| [4. Active Directory behind the firewall](lab-04-active-directory/) | Windows Server 2022, Windows 11, VirtualBox | AD DS, DNS, DHCP, OUs and AGDLP groups, Group Policy, fine-grained password policy, help desk delegation, PowerShell onboarding/offboarding, help desk break/fix tickets | Server tested (35/35), client joined and tested (16/16); more tests in progress |

## Skills

- **Routing and switching:** VLANs, 802.1Q, router-on-a-stick, OSPF, static and default routes
- **Network services:** DHCP, NAT/PAT, DNS, NTP
- **Security:** ACLs, firewall zones and rules, port security, DHCP snooping, BPDU guard, SSH-only management, hardening
- **Operations:** verification with `show` commands, structured troubleshooting, change control (dry run, verify, record)
- **Automation:** Python, Netmiko, YAML, Git, GitHub Actions CI

## How each lab is organized

- `README.md`: the goal, topology, addressing, build steps, test plan and break/fix tickets
- `configs/` or `scripts/`: everything needed to rebuild it
- `verification.md` / `test-results.md`: real output proving it works
- `troubleshooting.md`: problems I hit or caused on purpose, and how I fixed them

## Interview prep

[INTERVIEW.md](INTERVIEW.md) has how I explain each lab and answers to the questions interviewers usually ask.

## Related project

[Harbor Point Night Shift](https://github.com/tymackallDS/ccna-trouble-ticket): a free CCNA study game I built, with a simulated Cisco IOS CLI, hosted on AWS.

