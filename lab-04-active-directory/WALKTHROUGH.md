# Lab 4 Walkthrough: Active Directory, Step by Step

The detailed build guide for Lab 4. The [README](README.md) has the design. Each part ends with a **Checkpoint** and a **Why it matters** note for interviews.

Plan on 3 to 4 hours, most of it waiting for Windows to install.

---

## Part 0: Before you start

**You need:**

- Lab 2's OPNsense VM (`fw01`) running. It's the gateway and internet for this lab.
- About 8 GB of free RAM for two Windows VMs (DC01: 2-4 GB, CLIENT01: 4 GB) plus 50 GB of disk each.
- **Windows Server 2022** evaluation ISO (free for 180 days): Microsoft Evaluation Center, "Windows Server 2022", ISO download.
- **Windows 11 Enterprise** evaluation ISO (free for 90 days): Microsoft Evaluation Center, "Windows 11 Enterprise".

**One change to Lab 2's network:** the DC will hand out addresses, so turn off VirtualBox's own DHCP on the host-only network. VirtualBox, File, Tools, Network Manager, Host-only Networks, select the adapter, uncheck **DHCP Server: Enable**, Apply.

> Your PC (192.168.56.1) and the firewall (192.168.56.101) have static addresses, so nothing else changes.

**Why it matters:** Two DHCP servers on one network is a classic outage. Clients get random settings depending on which answers first. In a real office there's exactly one authoritative DHCP server per subnet.

---

## Part 1: Create DC01

1. VirtualBox, **New**: Name `DC01`, ISO = Windows Server 2022, Type Microsoft Windows, Version **Windows 2022 (64-bit)**. Check **Skip Unattended Installation** so you do the install yourself.
2. Memory **4096 MB** (2048 works but is slow), CPUs **2**, disk **50 GB**.
3. Settings, Network, Adapter 1: **Host-only Adapter** (the same one `fw01`'s LAN uses).
4. Start it and install: **Windows Server 2022 Standard Evaluation (Desktop Experience)**, Custom install, the 50 GB disk.
5. Set the local Administrator password when asked. Log in (Input, Keyboard, Insert Ctrl-Alt-Del in the VM window).
6. Optional but nice: Devices, Insert Guest Additions CD, run it, reboot. This gives you resizing and clipboard sharing.

**Checkpoint:** You're at the desktop and Server Manager opens.

---

## Part 2: Copy the scripts to DC01

Copy the `lab-04-active-directory` folder to `C:\Lab4` on DC01 (shared clipboard, a shared folder, or a USB/ISO). Then open **PowerShell as Administrator**:

```powershell
Set-ExecutionPolicy -Scope Process Bypass
cd C:\Lab4\scripts
```

Open `Lab-Config.ps1` and read it. Every address and name in this lab comes from there.

---

## Part 3: Static IP, name, and promote to a domain controller

```powershell
.\01-Prepare-Server.ps1      # static IP 192.168.56.10, gateway .101, renames to DC01, reboots
```

After the reboot, log in and run:

```powershell
cd C:\Lab4\scripts
.\02-Promote-DC.ps1          # installs AD DS + DNS, creates corp.mackall.lab, reboots
```

It asks for a **DSRM password**. That's for recovering Active Directory if it breaks; write it down somewhere safe.

After this reboot, log in as **CORP\Administrator** (same password as the local Administrator).

**Checkpoint:**

```powershell
Get-ADDomain | Select-Object DNSRoot, NetBIOSName      # corp.mackall.lab, CORP
Get-Service NTDS, DNS, Netlogon | Select-Object Name, Status   # all Running
```

**Why it matters:** A domain controller needs a static IP and must use *itself* for DNS. Clients find the DC by asking DNS for SRV records like `_ldap._tcp.corp.mackall.lab`. If DNS is wrong, domain joins and logons fail. That's the cause of most "can't find the domain" tickets.

---

## Part 4: DNS and DHCP

```powershell
.\03-Configure-DNS-DHCP.ps1
```

**Checkpoint:**

```powershell
Resolve-DnsName www.microsoft.com             # works: the DC forwards internet names
Get-DhcpServerv4Scope                         # 192.168.56.0, Active
Get-DhcpServerv4OptionValue -ScopeId 192.168.56.0   # 3 = 192.168.56.101, 6 = 192.168.56.10
```

**Why it matters:** DHCP option 3 (router) sends clients to the firewall, and option 6 (DNS) sends them to the DC. Get option 6 wrong (say 8.8.8.8) and the internet works but the domain doesn't, which is Ticket 4.

---

## Part 5: OUs, groups, users and delegation

```powershell
.\04-Build-Directory.ps1
```

It asks for an **initial password** for all 150 users (12+ characters with upper, lower, number and symbol). Every user must change it at first logon.

**Checkpoint:** Open **Active Directory Users and Computers** (View, Advanced Features on):

- `CORP` with `Users` (five department OUs), `Workstations`, `Groups`, `Disabled Users`.
- Open a Finance user: Organization tab shows title, department and manager; Member Of shows `GG-Finance`.
- Open `DL-Share-Finance-Modify`, Members: `GG-Finance`.
- Right-click `OU=Users`, Properties, Security, Advanced: `GG-HelpDesk` has "Reset password" and write access to `pwdLastSet` and `lockoutTime` on descendant user objects.

**Why it matters (AGDLP):** Permissions go on Domain Local groups, people go in Global groups, and the Global group is nested in the Domain Local one. When someone changes departments, you change one group membership instead of editing permissions on every folder. Interviewers love asking about this.

---

## Part 6: Password policies and shares

```powershell
.\05-Password-Policies.ps1
.\06-File-Shares.ps1
```

**Checkpoint:**

```powershell
Get-ADUserResultantPasswordPolicy <an IT username>     # PSO-IT-Staff
Get-ADUserResultantPasswordPolicy <a Sales username>   # (nothing): the domain policy applies
Get-SmbShare | Where-Object Name -in 'IT','HR','Finance','Sales','Operations'
icacls C:\Shares\Finance          # SYSTEM, Administrators, CORP\DL-Share-Finance-Modify only
```

**Why it matters:** Fine-grained password policies let you hold admins to a higher standard without annoying everyone else. And share-level "Authenticated Users: Change" plus tight NTFS is the standard pattern: one place (NTFS) decides access, so there's only one place to troubleshoot.

---

## Part 7: Group Policy

```powershell
.\07-Group-Policy.ps1
```

Then build the drive mapping by hand, because Group Policy Preferences can't be created from PowerShell, and it's good practice in the editor:

1. **Group Policy Management**, right-click `CORP > Users`, **Create a GPO in this domain, and Link it here**, name it `CORP - Drive Mappings`.
2. Edit it: **User Configuration > Preferences > Windows Settings > Drive Maps**, right-click, New, Mapped Drive.
3. Action **Update**, Location `\\DC01\Finance`, Reconnect checked, Label `Finance`, Drive Letter **S:**.
4. **Common** tab: check **Item-level targeting**, Targeting, New Item, **Security Group**, `CORP\GG-Finance`.
5. Repeat steps 2-4 for IT, HR, Sales and Operations (copy and paste the item, then change the path, label and group).

**Checkpoint:**

```powershell
.\Test-DC.ps1     # every line should say PASS
```

Screenshot the output for `screenshots/`.

**Why it matters:** Item-level targeting means one GPO serves every department instead of five. And GPOs apply by OU (where the object *is*), which is exactly why Ticket 3 happens.

---

## Part 8: CLIENT01

1. VirtualBox, New: `CLIENT01`, Windows 11 Enterprise ISO, 4096 MB, 2 CPUs, 64 GB, **Skip Unattended Installation**. Network: **Host-only Adapter**.
   - Windows 11 needs TPM and Secure Boot; VirtualBox 7 creates them by default for the Windows 11 type.
2. Install with a local account (on the "Let's connect you to a network" screen, Shift+F10 and `OOBE\BYPASSNRO` if it insists on a Microsoft account).
3. In PowerShell, check the network came from the DC:

   ```powershell
   ipconfig /all     # 192.168.56.15x, gateway .101, DNS .10, suffix corp.mackall.lab
   ```

4. Join the domain (as the local admin):

   ```powershell
   Add-Computer -DomainName corp.mackall.lab -Credential CORP\Administrator -Restart
   ```

**Checkpoint:** In ADUC, `CLIENT01` appears in **CORP > Workstations** (thanks to `redircmp`), not the default Computers container. The logon screen shows the "CORP - Authorized use only" banner.

---

## Part 9: Test as real users

1. Copy `Test-Client.ps1` to `C:\Lab4` on CLIENT01 (it doesn't need the other files).
2. Log in as a **Finance** user (`CORP\<username>` from `users.csv`), set a new password when prompted, then:

   ```powershell
   powershell -ExecutionPolicy Bypass -File C:\Lab4\Test-Client.ps1
   ```

3. Log out, log in as an **IT** user, run it again. The difference: IT keeps Control Panel and gets S: = `\\DC01\IT`.
4. **Lockout:** log in with a wrong password 5 times as a Sales user, then 3 times as an IT user. On DC01:

   ```powershell
   Search-ADAccount -LockedOut | Select-Object SamAccountName
   ```

5. **Delegation:** add your own test help desk account (or use one of the Help Desk Technicians), open ADUC on DC01 as that user (`runas /user:CORP\<tech> mmc`), reset a password and unlock an account (works), then try to add someone to `GG-IT` (access denied).
6. **Onboard/offboard:**

   ```powershell
   .\New-CorpUser.ps1 -FirstName Dana -LastName Price -Department Finance -Title Accountant -Ticket REQ-1001
   .\Disable-CorpUser.ps1 -SamAccountName dprice -Ticket REQ-1002
   ```

7. **Firewall:** start Lab 2's `guest-client` and run `nc -zv -w 3 192.168.56.10 389` and `wget -T 5 http://192.168.56.10`. Both should fail, with blocks in OPNsense's live log.

Record everything in `test-results.md` with screenshots.

---

## Part 10: Break/fix

Work through [tickets.md](tickets.md). For each one, break it, find it with the tools listed, fix it, and write two lines on what you saw. These become your interview stories.

---

## Part 11: Evidence to commit

`screenshots/`: ADUC tree, a user's Organization tab, GPMC links, `Test-DC.ps1` output, `Test-Client.ps1` as Finance and as IT, the lockout, the delegation "access denied", and the firewall blocking the guest.

Never commit exported passwords or the DSRM password.
