# Test results

**Result: all 11 tests passed.** Built 7-8 Dec 2026 on Windows Server 2022 (DC01) in VirtualBox. Problems hit along the way: [troubleshooting.md](troubleshooting.md).

| # | Test | Expected | Result | Screenshot |
|---|---|---|---|---|
| 1 | `Test-DC.ps1` on DC01 | All PASS | **PASS: 35 of 35** | [02-test-dc-35-of-35](screenshots/02-test-dc-35-of-35.png) |
| 2 | CLIENT01 joins the domain | Lands in OU=Workstations, banner shows at logon | **PASS**: banner shown at logon; `Get-ADComputer CLIENT01` shows `OU=Workstations,OU=CORP` (redircmp working) | [03](screenshots/03-client01-logon-banner.png), [12](screenshots/12-client01-in-workstations-ou.png) |
| 3 | `Test-Client.ps1` as a Finance user | All PASS (S: = Finance, Control Panel blocked, other shares blocked) | **PASS: 16 of 16** (15/16 first run, see [troubleshooting #8](troubleshooting.md)) | [05-test-client-finance-16-of-16](screenshots/05-test-client-finance-16-of-16.png) |
| 4 | `Test-Client.ps1` as an IT user | All PASS (S: = IT, Control Panel allowed) | **PASS: 16 of 16** | [06-test-client-it-16-of-16](screenshots/06-test-client-it-16-of-16.png) |
| 5 | 5 bad passwords as a Sales user | Locked on the 5th | **PASS**: `CORP\eadams` showed badPwdCount 2, then LockedOut True at badPwdCount 5 | [07](screenshots/07-lockout-sales-badpwdcount-2.png), [08](screenshots/08-lockout-sales-locked-at-5.png) |
| 6 | 3 bad passwords as an IT user | Locked on the 3rd (PSO-IT-Staff) | **PASS**: `CORP\alewis` LockedOut True at badPwdCount 3; Windows showed "account is currently locked out" | [09](screenshots/09-lockout-it-message.png), [10](screenshots/10-lockout-it-locked-at-3.png) |
| 7 | Help desk tech resets a password and unlocks an account | Works | **PASS**: `Test-HelpDesk.ps1` as `CORP\crogers`: unlocked eadams (was locked) and alewis, reset eadams's password, forced change at next logon | [11](screenshots/11-helpdesk-delegation-5-of-5.png) |
| 8 | Help desk tech adds a user to GG-IT | Access denied | **PASS**: "Insufficient access rights to perform the operation" | [11](screenshots/11-helpdesk-delegation-5-of-5.png) |
| 9 | `New-CorpUser.ps1`, then log in as the new user | Forced password change, S: drive works | **PASS**: Dana Price created as `dprice2` (dprice was taken), forced password change at first logon, `Test-Client.ps1` **16 of 16** (14/16 first run, see [troubleshooting #11](troubleshooting.md)) | [13](screenshots/13-onboarding-dprice2-16-of-16.png) |
| 10 | `Disable-CorpUser.ps1`, then try to log in | Account disabled; object in Disabled Users with groups recorded | **PASS**: dprice2 Enabled False, moved to OU=Disabled Users, removed from GG-Finance, description "Disabled 2026-12-08, ticket REQ-1043. Was in: GG-Finance"; new sign-in refused with "Your account has been disabled" | [14](screenshots/14-offboarding-dprice2.png), [15](screenshots/15-offboarding-account-disabled.png) |
| 11 | Lab 2 guest-client to DC01 (DNS 53, LDAP 389, SMB 445) | Blocked by the firewall | **PASS**: guest-client 13 of 13, including T8a-T8c blocked; T8 (guest to internet TCP 443) allowed, so the test tool works | [16](screenshots/16-guest-blocked-from-dc01.png) |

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

## Test-HelpDesk.ps1 output

Run on DC01, with every change made using the help desk technician's credentials (`CORP\crogers`, member of GG-HelpDesk), not the administrator's:

```
H1 Help desk unlocks alewis                          PASS   locked before: False, after: False
H2 Help desk unlocks eadams                          PASS   locked before: True, after: False
H3 Help desk resets eadams's password                PASS
H4 Help desk forces a password change at next logon  PASS
H5 Help desk is denied adding eadams to GG-IT        PASS   Insufficient access rights to perform the operation

5 of 5 checks passed
```

alewis's 30-minute lockout had already expired before the test ran, so H1 shows the unlock call succeeding on an unlocked account; H2 shows a real unlock.

## Guest network to DC01 (Lab 2 guest-client, run 8 Dec 2026)

The Lab 2 guest VM got four extra checks for this lab ([guest-client.start](../lab-02-opnsense-firewall/test-vms/guest-client.start)). It sits on the firewall's GUEST zone (10.10.20.0/24); DC01 is on the LAN.

```
T8   GUEST -> internet TCP 443 (nc tool works)   expect ALLOWED  got ALLOWED  PASS
T8a  GUEST -> DC01 DNS 192.168.56.10:53          expect BLOCKED  got BLOCKED  PASS
T8b  GUEST -> DC01 LDAP 192.168.56.10:389        expect BLOCKED  got BLOCKED  PASS
T8c  GUEST -> DC01 SMB 192.168.56.10:445         expect BLOCKED  got BLOCKED  PASS
===== done: 13 pass, 0 fail =====
```

T8 is a control: it proves the connection test works, so the BLOCKED results come from the firewall and not a broken tool. The original nine Lab 2 guest checks also still pass.
