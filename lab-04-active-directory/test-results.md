# Test results

Built 7 Dec 2026 on Windows Server 2022 (DC01) in VirtualBox. Problems hit along the way: [troubleshooting.md](troubleshooting.md).

| # | Test | Expected | Result | Screenshot |
|---|---|---|---|---|
| 1 | `Test-DC.ps1` on DC01 | All PASS | **PASS: 35 of 35** | [02-test-dc-35-of-35](screenshots/02-test-dc-35-of-35.png) |
| 2 | CLIENT01 joins the domain | Lands in OU=Workstations, banner shows at logon | Joined, banner shown. OU check in ADUC still to do | [03-client01-logon-banner](screenshots/03-client01-logon-banner.png) |
| 3 | `Test-Client.ps1` as a Finance user | All PASS (S: = Finance, Control Panel blocked, other shares blocked) | **PASS: 16 of 16** (15/16 first run, see [troubleshooting #8](troubleshooting.md)) | [05-test-client-finance-16-of-16](screenshots/05-test-client-finance-16-of-16.png) |
| 4 | `Test-Client.ps1` as an IT user | All PASS (S: = IT, Control Panel allowed) | **PASS: 16 of 16** | [06-test-client-it-16-of-16](screenshots/06-test-client-it-16-of-16.png) |
| 5 | 5 bad passwords as a Sales user | Locked on the 5th | **PASS**: `CORP\eadams` showed badPwdCount 2, then LockedOut True at badPwdCount 5 | [07](screenshots/07-lockout-sales-badpwdcount-2.png), [08](screenshots/08-lockout-sales-locked-at-5.png) |
| 6 | 3 bad passwords as an IT user | Locked on the 3rd (PSO-IT-Staff) | **PASS**: `CORP\alewis` LockedOut True at badPwdCount 3; Windows showed "account is currently locked out" | [09](screenshots/09-lockout-it-message.png), [10](screenshots/10-lockout-it-locked-at-3.png) |
| 7 | Help desk tech resets a password and unlocks an account | Works | | |
| 8 | Help desk tech adds a user to GG-IT | Access denied | | |
| 9 | `New-CorpUser.ps1`, then log in as the new user | Forced password change, S: drive works | | |
| 10 | `Disable-CorpUser.ps1`, then try to log in | Account disabled; object in Disabled Users with groups recorded | | |
| 11 | Lab 2 guest-client to DC01 (LDAP 389, HTTP 80) | Blocked and logged by the firewall | | |

## Test-DC.ps1 output

35 of 35 checks passed: domain and DC, DNS forwarders and reverse zone, DHCP scope and options, all OUs, 150 users in the right OUs and groups, AGDLP nesting, computer redirect to Workstations, help desk delegation, domain password and lockout policy, IT fine-grained policy, GPO links, the drive-mapping GPO, and NTFS permissions on all five shares.

![Test-DC 35 of 35](screenshots/02-test-dc-35-of-35.png)

## Test-Client.ps1 output (Finance user)

Run as `CORP\ajones` (Financial Analyst) on CLIENT01:

```
C1  Computer is joined to corp.mackall.lab                PASS
C2  Address came from the DC (192.168.56.150-199)         PASS
C3  Default gateway is the firewall (192.168.56.101)      PASS
C4  DNS server is the DC (192.168.56.10)                  PASS
C5  DC01.corp.mackall.lab resolves                        PASS
C6  Internet works through the firewall                   PASS
C7  Logged on with a domain account                       PASS
G1  Screen lock after 15 min (Workstation Security GPO)   PASS
G2  Logon banner set (Workstation Security GPO)           PASS
G3  Control Panel blocked for Finance                     PASS
G4  S: is mapped to \\DC01\Finance                        PASS
F-IT          Blocked from \\DC01\IT                      PASS
F-HR          Blocked from \\DC01\HR                      PASS
F-Finance     Can open and write to \\DC01\Finance        PASS
F-Sales       Blocked from \\DC01\Sales                   PASS
F-Operations  Blocked from \\DC01\Operations              PASS

16 of 16 checks passed
```

The first run was 15 of 16 (C6 failed): [screenshot](screenshots/04-test-client-finance-15-of-16.png). Cause and fix: [troubleshooting #8](troubleshooting.md).

## Test-Client.ps1 output (IT user)

Run as `CORP\crogers` (Help Desk Technician). The differences from the Finance run are the point: Control Panel is allowed because IT is excluded from that GPO, S: maps to the IT share, and Finance is now one of the blocked shares.

```
G3  Control Panel allowed (IT is excluded from the restriction)  PASS
G4  S: is mapped to \\DC01\IT                                     PASS
F-IT          Can open and write to \\DC01\IT                     PASS
F-HR          Blocked from \\DC01\HR                              PASS
F-Finance     Blocked from \\DC01\Finance                         PASS
F-Sales       Blocked from \\DC01\Sales                           PASS
F-Operations  Blocked from \\DC01\Operations                      PASS
(C1-C7, G1-G2 also PASS: all 16 checks passed)
```
