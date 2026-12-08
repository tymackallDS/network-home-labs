# Lab 4: Active Directory Behind the Firewall

A small company domain (`corp.mackall.lab`) built the way a help desk or junior sysadmin would run it: a Windows Server domain controller providing AD, DNS and DHCP, 150 users across five departments, department file shares, Group Policy, and delegated help desk rights. It sits on the LAN behind the OPNsense firewall from [Lab 2](../lab-02-pfsense-firewall/), so the two labs form one environment.

**Status: in progress.** DC01 passes all 35 server checks, and CLIENT01 is joined and passes all 16 user-side checks as a Finance user ([test-results.md](test-results.md)). Next: IT user, lockout, help desk delegation and onboarding/offboarding tests.

**Skills shown:** Active Directory (OUs, users, groups, delegation), DNS, DHCP, Group Policy, NTFS and share permissions, the AGDLP group model, password and lockout policy (including fine-grained policy), PowerShell automation, onboarding/offboarding, and help desk troubleshooting.

## What makes this more than the usual AD lab

| Typical tutorial | This lab |
|---|---|
| A flat list of users in a few OUs | Users, Workstations, Groups and Disabled Users OUs, a manager set on every user, and new PCs placed in Workstations automatically (`redircmp`) |
| Permissions given straight to users | AGDLP: users → `GG-` global groups → `DL-` domain local groups → NTFS permissions |
| Everyone is a Domain Admin | Help desk gets **only** password reset and unlock on user accounts (`dsacls` delegation) |
| One password policy | Domain policy plus a stricter fine-grained policy (PSO) for IT staff |
| Users created once | Onboarding and offboarding scripts with ticket numbers, safe disable (no deletes) |
| "It works" | A test script on the server and one on the client, each printing PASS/FAIL, plus 8 help desk break/fix tickets |
| Standalone VM network | Behind a real firewall: the guest zone from Lab 2 is tested to prove it can't reach the domain controller |

## Topology

```mermaid
flowchart TB
    NET(("Internet"))
    FW["OPNsense fw01 (Lab 2)<br/>LAN 192.168.56.101"]
    DC["DC01 - Windows Server 2022<br/>192.168.56.10<br/>AD DS, DNS, DHCP, file shares"]
    CL["CLIENT01 - Windows 11<br/>DHCP .150-.199"]
    PC["Windows host PC<br/>192.168.56.1"]
    GUEST["GUEST zone 10.10.20.0/24<br/>(blocked from the domain)"]
    NET --- FW
    FW ---|"LAN (host-only network)"| DC
    FW --- CL
    FW --- PC
    FW --- GUEST
```

| Item | Value |
|---|---|
| Domain / NetBIOS | `corp.mackall.lab` / `CORP` |
| Domain controller | DC01, 192.168.56.10/24, gateway 192.168.56.101 (firewall) |
| DNS | DC01, forwarding to 1.1.1.1 and 8.8.8.8; reverse zone for 192.168.56.0/24 |
| DHCP | DC01, scope 192.168.56.150-199, router .101, DNS .10 |
| Client | CLIENT01, Windows 11, joined to the domain |

The DC replaces VirtualBox's built-in DHCP on the host-only network, so clients get their gateway and DNS from the domain, like a real office.

## Directory design

```
corp.mackall.lab
└── CORP
    ├── Users
    │   ├── IT           (20)   GG-IT
    │   ├── HR           (20)   GG-HR
    │   ├── Finance      (30)   GG-Finance
    │   ├── Sales        (45)   GG-Sales
    │   └── Operations   (35)   GG-Operations
    ├── Workstations           new computers land here
    ├── Groups                 GG-* (global), DL-Share-*-Modify (domain local), GG-HelpDesk
    └── Disabled Users         offboarded accounts, kept for 30 days
```

**Users** come from [`users.csv`](users.csv): 150 made-up employees with a name, department and title. The first person in each department is its manager.

**Access (AGDLP).** A Finance user is in `GG-Finance`, `GG-Finance` is in `DL-Share-Finance-Modify`, and only that DL group has Modify on `\\DC01\Finance`. Adding a new hire to one group gives them everything their department needs.

**Delegation.** `GG-HelpDesk` (the Help Desk Technicians) can reset passwords, force a change at next logon and unlock accounts on users under `OU=Users`. They can't create users, change groups or touch admin accounts.

## Policies

| Policy | Applies to | Settings |
|---|---|---|
| Default domain password policy | Everyone | 12+ characters, complexity, 90-day max age, history 12, lockout after 5 bad attempts for 15 minutes |
| `PSO-IT-Staff` (fine-grained) | `GG-IT` | 15+ characters, 60-day max age, history 24, lockout after 3 bad attempts for 30 minutes |
| `CORP - Workstation Security` | OU=Workstations | Screen lock after 15 minutes idle; "authorized use only" logon banner |
| `CORP - Restrict Control Panel` | HR, Finance, Sales, Operations OUs (not IT) | No Control Panel or Settings |
| `CORP - Drive Mappings` (`08-Drive-Mappings.ps1`, or by hand) | OU=Users | S: drive to the user's department share, targeted by group |

## Scripts

Run on DC01 in order, in an elevated PowerShell window. Steps 1-2 chain across restarts automatically, and `Build-All.ps1` runs the rest. All settings live in [`scripts/Lab-Config.ps1`](scripts/Lab-Config.ps1). The scripts never contain passwords: they ask for them with hidden prompts.

| Script | Does |
|---|---|
| `01-Prepare-Server.ps1` | Static IP, temporary DNS, rename to DC01, reboot |
| `02-Promote-DC.ps1` | Install AD DS and DNS, create the forest (asks for the DSRM password) |
| `03-Configure-DNS-DHCP.ps1` | DNS forwarders, reverse zone, DHCP authorization and scope options |
| `04-Build-Directory.ps1` | OUs, groups (AGDLP), 150 users, managers, help desk delegation |
| `05-Password-Policies.ps1` | Domain policy and the IT fine-grained policy |
| `06-File-Shares.ps1` | Department shares with NTFS permissions on DL groups only |
| `07-Group-Policy.ps1` | Workstation security and Control Panel GPOs, linked to the right OUs |
| `08-Drive-Mappings.ps1` | S: drive to each department share (Group Policy Preferences with item-level targeting by group) |
| `Build-All.ps1` | Runs steps 3-8 and Test-DC in one go, logging to `C:\Lab4\build-log.txt` |
| `Join-Domain.ps1` | On CLIENT01: checks DHCP/DNS came from the DC, sets the time zone, joins the domain |
| `New-CorpUser.ps1` | Onboard one user (right OU, group, manager, one-time temporary password) |
| `Disable-CorpUser.ps1` | Offboard: disable, scramble password, record and remove groups, move to Disabled Users |
| `Test-DC.ps1` | PASS/FAIL checks of the whole server build |
| `Test-Client.ps1` | PASS/FAIL checks on CLIENT01 as a domain user (GPOs, S: drive, share access) |

Step-by-step build instructions: [WALKTHROUGH.md](WALKTHROUGH.md). Break/fix practice: [tickets.md](tickets.md).

## Test plan

| Area | Test | Expected |
|---|---|---|
| Server | `Test-DC.ps1` | All checks PASS |
| Client | CLIENT01 joins the domain and lands in OU=Workstations | Yes |
| Client | `Test-Client.ps1` as a **Finance** user | Gets 192.168.56.15x, S: = `\\DC01\Finance`, Control Panel blocked, other departments' shares blocked |
| Client | `Test-Client.ps1` as an **IT** user | S: = `\\DC01\IT`, Control Panel allowed |
| Lockout | 5 wrong passwords for a Sales user; 3 for an IT user | Sales locks on the 5th; IT locks on the 3rd (the PSO) |
| Delegation | Help desk tech resets a password and unlocks an account | Works |
| Delegation | Help desk tech tries to add a user to a group or create a user | Access denied |
| Onboard/offboard | Run both scripts | New user can log in and reach their share; disabled user can't log in and is in Disabled Users |
| Firewall | From Lab 2's `guest-client`: reach DC01 (DNS, LDAP, SMB) | Blocked, logged by `GUEST: block all private networks` |

Results go in [test-results.md](test-results.md).
