# Troubleshooting log

Real problems hit while building Lab 4, and how they were worked out.

## 1. VirtualBox unattended install failed on the Windows Server trial ISO

**Symptom.** With VirtualBox's "unattended installation" turned on, Windows Setup stopped with *"Windows cannot find the Microsoft Software License Terms. Make sure the installation sources are valid and restart the installation."* Before that, VirtualBox also reported *"Invalid hostname 'DC01.corp.mackall.' - trailing dot not permitted"* because I had put the AD domain name in its "Domain Name" box.

**Cause.** The evaluation ISO has no product key, and the answer file VirtualBox generated for it doesn't work with the trial editions. The domain box wants a normal DNS suffix, not the future AD domain.

**Fix.** Powered off, removed the unattended helper disc, attached the Server ISO directly and did a normal install. The AD domain gets created later by `02-Promote-DC.ps1` anyway. CLIENT01 was created with unattended install turned off from the start.

**Takeaway.** When an automation layer fails, drop back to the plain manual process and confirm that works before debugging the automation.

## 2. The build didn't continue after the first restart

**Symptom.** After signing in, no PowerShell window appeared and Server Manager showed no AD role. `hostname` returned `WIN-6Q74I7KBGKQ` and `ipconfig` showed a temporary 192.168.56.102.

**Cause.** Step 1 had never actually run, so the automatic "run the next step after restart" entry was never created. The restart I'd seen was Windows Setup finishing, not the script.

**Fix.** Ran `D:\START-HERE.cmd` by hand. It set 192.168.56.10, renamed to DC01 and restarted, and the next steps then chained on their own as designed.

**Takeaway.** Verify the state (`hostname`, `ipconfig`) before assuming which step you're on.

## 3. Test script crashed: "Variable reference is not valid"

**Symptom.** Every build step succeeded, but `Test-DC.ps1` stopped at line 65:
`Variable reference is not valid. ':' was not followed by a valid variable name character.`
([screenshot](screenshots/troubleshooting-test-dc-parse-error.png))

**Cause.** Inside a double-quoted string, PowerShell reads `$d:` as a *drive-qualified* variable (like `$env:PATH`), so `"\\DC01\$d: only..."` is a syntax error.

**Fix.** Wrote it as `${d}:`. Searched every script for the same pattern; only that line had it (`$env:` ones are intended).

**Result.** 34 of 35 checks passed; the 35th was the drive-mapping GPO, which didn't exist yet. After `08-Drive-Mappings.ps1`: **35 of 35**.

## 4. DC clock on the wrong time zone

**Symptom.** DC01 showed 6:37 PM at 9:37 PM Eastern: Windows defaulted to Pacific time.

**Why it matters.** Kerberos (domain sign-in) rejects tickets if clocks differ by more than 5 minutes. Time zone alone doesn't break that (Kerberos uses UTC), but a wrong zone makes logs confusing and is a common source of "clock is wrong" tickets.

**Fix.** `Set-TimeZone -Id 'Eastern Standard Time'` on DC01; `Join-Domain.ps1` sets the same on clients.

## 5. CLIENT01 showed a black screen at boot

**Symptom.** The new Windows 11 VM opened to a solid black window: no "Press any key to boot from CD" prompt, no Setup.

**Cause.** The VM was created with the VBoxSVGA graphics controller. With EFI firmware, that combination showed nothing on screen in this VirtualBox version.

**Fix.** Powered off, changed **Settings > Display > Graphics Controller** to **VMSVGA**, and started again. The boot prompt appeared and Setup ran normally.

**Takeaway.** "Black screen" is usually display or firmware, not a broken install. Change one setting at a time and retest.

## 6. Windows 11 setup gave the PC a random name

**Symptom.** After setup the client was `DESKTOP-0QMLK8T`, not CLIENT01. "Limited setup" (no internet) never asks for a computer name.

**Fix.** Updated `Join-Domain.ps1` to pass `-NewName CLIENT01` to `Add-Computer` when the name is wrong, so the rename and the domain join happen in one restart.

## 7. Two DHCP servers on one network (rogue DHCP)

**Symptom.** `Join-Domain.ps1` stopped at its pre-check: *"DNS isn't the DC (192.168.56.10)."* `ipconfig /all` showed address 192.168.56.103, **no default gateway**, and **DHCP Server 192.168.56.100**. DC01's scope hands out .150-.199 with gateway .101 and DNS .10, so this lease wasn't from DC01.

**Cause.** VirtualBox runs its own DHCP server on the host-only network (192.168.56.100, range .101-.254). It answered faster than DC01, so the client took its offer.

**Fix.**
1. VirtualBox **Network Manager > Host-only Networks > DHCP Server**: unchecked **Enable Server**.
2. The client *still* got .103. The disabled server's process (`VBoxNetDHCP.exe`) keeps running while any VM uses the network, so I ended it in Task Manager.
3. `ipconfig /release` and `ipconfig /renew`: address .150, gateway .101, DNS .10, DHCP server .10. The join then worked.

**Takeaway.** This is the rogue-DHCP problem from real networks (a home router plugged into an office jack). `ipconfig /all` shows **which** server gave the lease, and that line found it in one step. On switches, DHCP snooping prevents it.

## 8. Fixing DHCP broke the firewall

**Symptom.** After the join, `Test-Client.ps1` passed 15 of 16. C6 (internet) failed with *"The remote name could not be resolved."*

**Troubleshooting, bottom up from CLIENT01:**

| Test | Result | Meaning |
|---|---|---|
| `ping 1.1.1.1` | *Destination host unreachable* from 192.168.56.150 | Can't even reach the gateway on the LAN |
| `nslookup example.com 1.1.1.1` | Timed out | Not a DC01 DNS problem |
| `nslookup example.com` (DC01) | Timed out | DC01 can't get out either |
| fw01 console | **LAN (em1) 192.168.56.151** | The firewall's own LAN address had changed |
| fw01: `ping -c 3 1.1.1.1` | 100% loss | The firewall itself was offline |
| fw01: `netstat -rn -f inet` | `default 192.168.56.101 em1` | Default route pointed back into the LAN |

**Cause.** fw01's LAN interface had been left on DHCP since Lab 2 and had always received .101 from VirtualBox's DHCP. Once that was off, it asked DC01, got .151 **and** DC01's router option (.101) as its default gateway. Everything pointed at a gateway address nobody owned, and the firewall sent its own internet traffic back into the LAN.

**Fix.**
1. Console option 2: LAN set to static `192.168.56.101/24`, no upstream gateway, DHCP server on LAN **off**.
2. `route delete default` and `route add default 10.0.2.2` (VirtualBox NAT on the WAN side): fw01 got replies from 1.1.1.1.
3. After a restart, CLIENT01 pinged 1.1.1.1 and `Test-Client.ps1` passed **16 of 16**.

**Takeaway.** A gateway, firewall or server should never get its own address from DHCP. Two smaller lessons: old text left on a console screen sent me after a problem that wasn't there (a `pf disabled` line from an earlier session), so read the newest output; and splitting the path in half (test from the firewall itself) found the cause faster than guessing.

## 9. Lockout test: 10 wrong passwords, no lockout

**Symptom.** Testing the 5-attempt lockout, 10 wrong passwords on CLIENT01 only gave *"Invalid credentials, delaying next attempt..."* and the account never locked.

**Check.** On DC01, `Get-ADUser eadams -Properties LockedOut,badPwdCount,LastBadPasswordAttempt` showed **badPwdCount 0** with no last bad attempt: the domain had never seen the tries.

**Cause.** The user name was typed as `eadams` instead of `CORP\eadams`, so Windows checked a local account on CLIENT01 that doesn't exist. The screen under the password box says which domain you're signing in to ("Sign in to: CORP").

**Fix and result.** Retried as `CORP\eadams`: badPwdCount went to 2, then **LockedOut True at 5**. On that attempt Windows 11 still showed "Invalid credentials"; the "account is currently locked out" message appeared in the IT test. Either way, the DC is the place to confirm a lockout.

**Takeaway.** "Locked out" and "wrong password" tickets both start with the same question: what does the DC show for badPwdCount and LockedOut?

## 10. New hire couldn't log in: the username was already taken

**Symptom.** After onboarding Dana Price with `New-CorpUser.ps1`, logging in as `CORP\dprice` with her temporary password failed: *"The user name or password is incorrect."*

**Check.** `Get-ADUser dprice` returned **Danielle Price, OU=Sales**, created the night before by the bulk import, with badPwdCount 2.

**Cause.** `dprice` already belonged to an existing employee. The script is written for this and created the new account as **dprice2**; I logged in with the name I expected instead of the one the script printed.

**Fix.** Logged in as `CORP\dprice2`. Danielle's two bad attempts expired on their own, well under her lockout threshold.

**Takeaway.** Read what the tool actually created. Name collisions are routine in real companies, which is why the script handles them, and why help desk confirms the username from AD before giving it to a new hire.

## 11. Clock problems: the DC lost a day, then the client couldn't apply Group Policy

**Symptom 1.** After the VMs sat overnight, DC01 showed **10:58 PM on Dec 7** when it was 6:40 PM on Dec 8.

**Fix 1.** Pointed the DC at an internet time source:
`w32tm /config /manualpeerlist:time.windows.com /syncfromflags:manual /reliable:yes /update`, then `Restart-Service w32time`.
`w32tm /resync /force` refused: *"the required time change was too big."* Windows limits how far it will move a DC's clock automatically, so I set it by hand with `Set-Date` and the resync then worked.

**Symptom 2.** The new hire's `Test-Client.ps1` was 14 of 16: Control Panel not blocked (G3) and no S: drive (G4). File share access passed, so her groups were right. `gpresult /r /scope user` said *"The user does not have RSoP data"*: user Group Policy had never run. `gpupdate /force` failed with *"Windows could not authenticate to the Active Directory service... (LDAP Bind function call failed)"* ([screenshot](screenshots/troubleshooting-gpupdate-ldap-bind-failed.png)).

**Cause.** CLIENT01 still had the old, day-behind time it had synced from DC01. Kerberos rejects tickets when clocks are more than 5 minutes apart, so Group Policy couldn't bind to AD even though the user could sign in.

**Fix 2.** Restarted CLIENT01; as a domain member it re-synced its clock from DC01 at startup. Signed in again as dprice2: **16 of 16**.

**Takeaway.** Fixing the time on one machine broke another. "Users can log in but policies and drives don't apply, and gpupdate says LDAP bind failed" is a classic time-skew ticket. The DC with the PDC emulator role should always sync from a reliable outside source.

## 12. A disabled user could still get to her desktop

**Symptom.** Right after `Disable-CorpUser.ps1` disabled Dana Price (dprice2), getting back into her session on CLIENT01 still worked.

**Check.** In her session, `$env:LOGONSERVER` showed `\\DC01`, but `klist` showed **Cached Tickets: (0)**. The logon server variable is set once when a session starts, so it came from her original sign-in before she was disabled. With no Kerberos tickets and none being issued, the session was cut off from domain resources.

**Cause.** Her session had never been signed out. Disabling an account stops new sign-ins and new tickets; Windows can let someone back into an already-open session using credentials it remembers locally.

**Result.** After signing her out, a fresh sign-in as `CORP\dprice2` was refused: *"Your account has been disabled. Please see your system administrator."*

**Takeaway.** Offboarding should include ending the user's sessions (sign out or restart their PC), not only disabling the account. The script also scrambles the password, so remembered credentials stop working too.
