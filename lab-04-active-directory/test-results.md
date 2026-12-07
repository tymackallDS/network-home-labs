# Test results

Fill in as you build. Paste the output of `Test-DC.ps1` and `Test-Client.ps1`, and add a screenshot for each blocked or denied result.

| # | Test | Expected | Result | Screenshot |
|---|---|---|---|---|
| 1 | `Test-DC.ps1` on DC01 | All PASS | | |
| 2 | CLIENT01 joins the domain | Lands in OU=Workstations, banner shows at logon | | |
| 3 | `Test-Client.ps1` as a Finance user | All PASS (S: = Finance, Control Panel blocked, other shares blocked) | | |
| 4 | `Test-Client.ps1` as an IT user | All PASS (S: = IT, Control Panel allowed) | | |
| 5 | 5 bad passwords as a Sales user | Locked on the 5th | | |
| 6 | 3 bad passwords as an IT user | Locked on the 3rd (PSO-IT-Staff) | | |
| 7 | Help desk tech resets a password and unlocks an account | Works | | |
| 8 | Help desk tech adds a user to GG-IT | Access denied | | |
| 9 | `New-CorpUser.ps1`, then log in as the new user | Forced password change, S: drive works | | |
| 10 | `Disable-CorpUser.ps1`, then try to log in | Account disabled; object in Disabled Users with groups recorded | | |
| 11 | Lab 2 guest-client to DC01 (LDAP 389, HTTP 80) | Blocked and logged by the firewall | | |

## Test-DC.ps1 output

```
(paste here)
```

## Test-Client.ps1 output (Finance user)

```
(paste here)
```

## Test-Client.ps1 output (IT user)

```
(paste here)
```
