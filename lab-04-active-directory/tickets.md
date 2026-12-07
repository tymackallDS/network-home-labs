# Help Desk Tickets (Break/Fix)

Real tier 1 and tier 2 problems to practice on. For each: break it (the **Setup** line), work it from the **Symptom** only, then compare with the **Diagnosis** and **Fix**. Write what you actually saw under **My notes**.

---

## Ticket 1: "I'm locked out"

- **Setup:** On CLIENT01, enter the wrong password 5 times for a Sales user.
- **Symptom:** "The referenced account is currently locked out and may not be logged on to."
- **Diagnosis:**
  ```powershell
  Search-ADAccount -LockedOut | Select-Object Name, SamAccountName
  Get-ADUser <user> -Properties LockedOut, BadLogonCount, LastBadPasswordAttempt
  ```
  Find *where* the bad attempts came from in the DC's Security log, event ID **4740** (account locked out). The "Caller Computer Name" is the culprit, often an old phone or a mapped drive with a saved password.
- **Fix:** `Unlock-ADAccount <user>`. Verify the identity first. If it keeps happening, fix the device sending the old password.
- **Bonus:** Do it as a Help Desk Technician to prove the delegation works.
- **My notes:**

## Ticket 2: "I forgot my password"

- **Setup:** None.
- **Symptom:** User can't remember their password.
- **Fix:** Verify identity (per company procedure), then:
  ```powershell
  Set-ADAccountPassword <user> -Reset -NewPassword (Read-Host -AsSecureString 'Temp password')
  Set-ADUser <user> -ChangePasswordAtLogon $true
  ```
- **Watch for:** A temp password shorter than 12 characters fails the domain policy. An IT user needs 15 (their PSO). The error message tells you which rule failed.
- **My notes:**

## Ticket 3: "I moved to HR but I still don't have HR's drive"

- **Setup:** Move a Finance user's account to `OU=HR` in ADUC, but leave their groups alone.
- **Symptom:** User logs in, S: still points to Finance (or nothing), and `\\DC01\HR` says access denied. Control Panel restriction still applies.
- **Diagnosis:** On CLIENT01 as the user: `gpresult /r /scope:user` shows which GPOs applied and which groups the user is in. The OU is right, but the S: mapping targets *groups* and the share permissions follow *groups*.
- **Fix:** Remove from `GG-Finance`, add to `GG-HR`. The user logs off and on (group membership is in the Kerberos ticket, built at logon). `klist purge` plus a re-logon if needed.
- **Takeaway:** GPOs follow the OU, permissions follow groups. A department move needs both.
- **My notes:**

## Ticket 4: "The internet works but I can't log in to the domain"

- **Setup:** On CLIENT01 (as local admin), set the DNS server manually to `8.8.8.8`.
- **Symptom:** Web browsing works. Domain logon says "The trust relationship..." or "no logon servers available"; `gpupdate` fails.
- **Diagnosis:**
  ```powershell
  ipconfig /all                                   # DNS is 8.8.8.8, not 192.168.56.10
  nslookup -type=SRV _ldap._tcp.corp.mackall.lab  # fails: public DNS doesn't know the domain
  nltest /dsgetdc:corp.mackall.lab                # can't find a DC
  ```
- **Fix:** Set DNS back to automatic (DHCP), `ipconfig /flushdns`, `ipconfig /registerdns`.
- **Takeaway:** Domain members must use the DC for DNS. This is one of the most common real tickets.
- **My notes:**

## Ticket 5: "The trust relationship between this workstation and the primary domain failed"

- **Setup:** In VirtualBox, take a snapshot of CLIENT01. Wait, or on DC01 reset the computer account (ADUC, right-click CLIENT01, Reset Account). Then restore the snapshot.
- **Symptom:** Domain users can't log in to CLIENT01; local admin can.
- **Diagnosis:** Log in as local admin: `Test-ComputerSecureChannel` returns False. The computer's machine password no longer matches what AD has.
- **Fix:** `Test-ComputerSecureChannel -Repair -Credential CORP\Administrator`, then reboot. (The old fix was to leave and rejoin the domain, which also works but loses the computer's group memberships.)
- **My notes:**

## Ticket 6: "I can't open the Sales share"

- **Setup:** Add a new Sales hire with `New-CorpUser.ps1`, but then remove them from `GG-Sales`.
- **Symptom:** S: doesn't appear, and `\\DC01\Sales` says access denied. Other Sales staff are fine.
- **Diagnosis:** `Get-ADPrincipalGroupMembership <user>` shows no `GG-Sales`. Compare with a working coworker. Check the folder's Effective Access tab (Properties, Security, Advanced).
- **Fix:** Add them back to `GG-Sales`; log off and on.
- **Takeaway:** Compare a broken user with a working one: it finds group problems fast.
- **My notes:**

## Ticket 7: "New laptops aren't getting the screen lock policy"

- **Setup:** Undo the redirect so new computers go to the default container: `redircmp "CN=Computers,DC=corp,DC=mackall,DC=lab"`. Join a new VM (or remove and rejoin CLIENT01).
- **Symptom:** No logon banner, no 15-minute screen lock.
- **Diagnosis:** In ADUC, the computer is in `CN=Computers`, which is a container, not an OU, so GPOs can't be linked to it. `gpresult /r /scope:computer` (as admin) shows the Workstation Security GPO isn't applied.
- **Fix:** Move the computer to `OU=Workstations`, run `gpupdate /force`, and put the redirect back: `redircmp "OU=Workstations,OU=CORP,DC=corp,DC=mackall,DC=lab"`.
- **My notes:**

## Ticket 8: "PCs are getting 169.254 addresses"

- **Setup:** On DC01: `Stop-Service DHCPServer`. Then on CLIENT01: `ipconfig /release` and `ipconfig /renew`.
- **Symptom:** No network; `ipconfig` shows 169.254.x.x (APIPA: Windows made up an address because no DHCP server answered).
- **Diagnosis:** 169.254 always means DHCP failed. Check the DHCP service on DC01, the scope (active? out of addresses?), and that the client is on the right network (VirtualBox adapter).
- **Fix:** `Start-Service DHCPServer`, then `ipconfig /renew` on the client.
- **My notes:**
