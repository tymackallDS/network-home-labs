# Talking About These Labs in an Interview

How to explain each lab, the questions interviewers tend to ask, and strong answers. Practice saying these out loud. Use your own words and your own build, especially what broke and how you fixed it.

## The 30-second overview

> "I'm studying for my CCNA, and rather than only reading, I built four labs that mirror real enterprise work. The first is a two-site Cisco network with VLANs, OSPF, NAT and ACLs. The second is an OPNsense firewall separating a trusted LAN, a guest network and a DMZ. The third is a set of Python scripts that back up configs, push changes safely and check interface health over SSH. Each one has a test plan and break/fix scenarios, and the automation runs tests in GitHub Actions on every push. The fourth is a Windows Active Directory domain behind that firewall: 150 users, Group Policy, delegated help desk rights and onboarding/offboarding scripts, with a Windows 11 client joined and tested."

---

## Lab 1: Two-site network (Packet Tracer)

**Explain it:** "HQ and a branch connected over a point-to-point WAN link running OSPF. HQ has staff, guest and management VLANs on one switch, routed with router-on-a-stick. Everyone gets addresses from DHCP on the routers, and both sites reach the internet through PAT at HQ. Guests get internet only: an ACL blocks them from every private network. Devices are managed over SSH only, from admin networks only."

**Questions you'll likely get:**

- **Why router-on-a-stick and not a Layer 3 switch?**
  It's the cheapest way to route between VLANs with one router port. In a bigger network I'd use a Layer 3 switch with SVIs for speed. Router-on-a-stick sends all inter-VLAN traffic over one link, which can become a bottleneck.

- **Why a native VLAN of 999 with no hosts?**
  Untagged traffic lands in the native VLAN. Using an unused VLAN instead of VLAN 1 helps prevent VLAN hopping (double tagging) and keeps stray untagged traffic away from real users.

- **What makes two OSPF routers fail to become neighbors?**
  Mismatched area, hello/dead timers, subnet or mask, MTU, authentication, or a duplicate router ID. Also a passive interface on the link. I check with `show ip ospf neighbor` and `show ip ospf interface`.

- **Why does staff fail to ping a guest, if the ACL only filters guest traffic?**
  The request reaches the guest, but the guest's reply comes in on the guest subinterface and hits the ACL's deny. ACLs aren't stateful, so return traffic is filtered like any other packet.

- **Where do you place an extended ACL, and why?**
  As close to the source as possible, so unwanted traffic is dropped before it crosses the network. I applied GUEST-IN inbound on the guest subinterface.

- **What's the difference between NAT and PAT?**
  Static NAT maps one private address to one public address. PAT (NAT overload) maps many private addresses to one public address using different source ports. That's what home routers and this lab use.

- **What does DHCP snooping protect against?**
  Rogue DHCP servers. Only trusted ports (here, the uplink) may send DHCP offers. It also builds a binding table that other features like Dynamic ARP Inspection use.

## Lab 2: OPNsense firewall (VirtualBox)

**Explain it:** "A virtual firewall with three internal zones. LAN is trusted. Guest gets internet only. The DMZ hosts a web server that's published to the outside with a port forward, but it can never start connections into the LAN, so a compromised server can't move inward. Blocks are logged, and the firewall itself is hardened."

**Questions you'll likely get:**

- **What does stateful mean?**
  The firewall tracks connections. If LAN starts a connection to the DMZ, the replies are allowed back automatically, even though DMZ has no rule allowing traffic to LAN. That's why LAN can browse the DMZ web server but the server can't start a connection to LAN.

- **Why does rule order matter?**
  Rules are checked top to bottom and the first match wins. If "allow guest to anything" sits above "block guest to private networks," the block never gets hit. I tested this on purpose in a break/fix ticket.

- **What's a DMZ for?**
  It holds servers that the internet must reach. Isolating them means that if one is compromised, the attacker still can't reach internal systems.

- **Why did you turn off "Block private networks" on the WAN?**
  In VirtualBox, the WAN side is itself a private network, so the firewall would block my port-forward test. On a real internet connection I'd leave it on, because private addresses shouldn't arrive from the internet.

- **Why OPNsense instead of pfSense?**
  Both come from the same code base and work the same way. OPNsense was a free direct download with frequent security updates. The skills carry over to any stateful firewall: zones, rule order, aliases, NAT and logging.

- **Tell me about a problem you troubleshot.**
  My PC couldn't reach the firewall GUI, but the firewall could ping my PC. Since traffic worked in one direction, the cabling and addressing were fine and the firewall's own filter was dropping inbound traffic. I disabled the packet filter from the console long enough to finish setup, and the wizard's apply loaded the correct LAN rules.

- **How did you test it?**
  I wrote a test plan before building, with things that should work and things that should be blocked. Then I made two small Alpine Linux VMs that configure themselves at boot and run every test, printing PASS or FAIL. All 17 passed, and I checked the firewall log to confirm each block was made by the rule I intended. One test taught me something: the guest got .138 instead of .100, so my DMZ-to-guest ping hit an empty address. The log still proved the rule dropped it, but I changed the test to target an address that always exists.

- **Why test things that should fail?**
  A firewall that lets everything through passes every "does it work" test. Proving the blocks is the security half of the job.

- **How did you harden the firewall?**
  Changed the default root password, kept management reachable only from the LAN (and proved guests can't reach it), kept SSH off, and logged the block rules so dropped traffic shows up. The console menu is password-protected. Next steps are HTTPS for the GUI and a personal admin account instead of root.

## Lab 3: Network automation (Python)

**Explain it:** "Three scripts that connect to Cisco devices over SSH with Netmiko. One backs up running configs and strips out secrets. One pushes a config change: it does a dry run by default, and when applied it re-reads the config to confirm the change before saving, then prints a before/after diff. The third flags interfaces that are enabled but down. Credentials come from environment variables, never the repo, and unit tests run in GitHub Actions on every push."

**Questions you'll likely get:**

- **Tell me about something that didn't work.**
  My first run against Cisco's Catalyst 8000 sandbox failed with "TCP connection to device failed." Rather than guess, I worked up the layers. The unit tests passed, so the code was fine. The hostname resolved in DNS, so it wasn't a typo. The host didn't answer HTTPS either, so it wasn't just SSH being blocked. A second Cisco sandbox on the same network did answer, so my network was fine. That left the remote router itself being down. I switched to the Catalyst 9000 sandbox by changing one line in the inventory file, with no code changes. The script also handled the failure well: it reported which device failed and why, and carried on instead of crashing.

- **Did you find any bugs when you ran it for real?**
  Yes. When I read the first real backup, I found the TACACS+ server key was still in it. My redaction looked for words like "secret" and "password", but TACACS and RADIUS keys sit on a line that just starts with "key." A Type 7 key is reversible in seconds, so that's effectively a leaked shared secret. I fixed the redaction, added a unit test built from the exact lines on the real device, and regenerated the backup. The lesson: real data catches what made-up test data misses, and you check the output instead of assuming it worked.

- **The script said "Authentication failed" but SSH by hand worked. How did you handle that?**
  I wrote a small checker that asks the router which login methods it supports and tries each one separately. I also added a fallback to keyboard-interactive login, which is what the normal SSH client uses, and proved it with a test against a local SSH server. On the next run both methods were accepted, so I'm honest that I didn't confirm the root cause: most likely the password got mangled when pasted into a hidden prompt. I kept the checker because it answers "is it my credentials or my code?" in one step.

- **Why automate this at all?**
  Consistency and speed. Pushing the same baseline to 200 devices by hand is slow and error-prone. A script does it the same way every time, and the diff gives a record for change control.

- **How do you keep credentials safe?**
  They're read from environment variables or a prompt, never written into the code or the repo. Backups are redacted before they're saved, and `.gitignore` keeps backups and firewall configs out of Git.

- **What if a change fails halfway through?**
  The script verifies every line after pushing and only saves if all of them are there. Otherwise it reports FAILED and doesn't save, so a reload would bring back the last good config. Each device is handled on its own, so one failure doesn't stop the run.

- **How did you test it without a router?**
  With a fake connection object that behaves like Netmiko. The tests cover redaction, dry run vs. apply, a device that rejects a change, and the health report. Then I ran it against Cisco's DevNet sandbox for a real check.

- **What would you add next?**
  Config drift detection (compare today's backup with yesterday's), `show version` parsing to find devices that need patching, and trying the same tasks in Ansible.

## Lab 4: Active Directory

**Explain it:** "A small company domain behind the firewall from Lab 2. One Windows Server is the domain controller, DNS and DHCP. 150 users in five department OUs, built from a CSV with PowerShell. Access uses AGDLP: users in global groups, global groups in domain local groups, and permissions only on the domain local groups. Help desk has delegated rights to reset passwords and unlock accounts, and nothing else. There's a stricter password policy for IT staff, Group Policy for screen lock, a logon banner and mapped drives, and onboarding and offboarding scripts. Test scripts on the server and the client print PASS or FAIL. All 11 tests passed: 35 of 35 on the server, 16 of 16 on the client for both a Finance and an IT user, lockouts at 5 and 3, help desk delegation 5 of 5, onboarding and offboarding, and the guest network blocked from the DC."

**Questions you'll likely get:**

- **A user is locked out. What do you do?**
  Verify who they are, then check `Search-ADAccount -LockedOut` and unlock with `Unlock-ADAccount`. If it keeps happening, look at event 4740 on the DC to see which computer is sending the bad password. Usually it's an old phone or a saved credential.

- **What's AGDLP and why use it?**
  Accounts go in Global groups, Global groups go in Domain Local groups, and permissions go on the Domain Local groups. When someone changes departments you change one group membership instead of editing permissions on every folder, and you can see who has access by looking at groups.

- **A PC can browse the internet but can't log in to the domain. What's wrong?**
  Almost always DNS. The client is using a public DNS server, which can't find the domain's SRV records. Point it back at the DC (or DHCP), flush DNS and try again.

- **Why didn't you make the help desk Domain Admins?**
  Least privilege. Tier 1 needs to reset passwords and unlock accounts, so I delegated exactly that on the Users OU. If a help desk account is compromised, the attacker can't create admins or change Group Policy.

- **Why a separate password policy for IT?**
  IT accounts have more access, so they're a bigger target. A fine-grained policy gives them longer passwords and a tighter lockout without making all 150 users change their habits.

- **A user moved departments but still can't get to their new share. Why?**
  Group Policy follows the OU, but permissions follow groups. Moving the account changes which GPOs apply, but they also need to leave the old department group, join the new one, and log off and on so their Kerberos ticket picks up the new groups.

**What broke (have these ready):**

- **"Tell me about a time you troubleshot a network problem."**
  The domain join script stopped because the client's DNS wasn't the DC. `ipconfig /all` showed address .103, no gateway, and DHCP server 192.168.56.100: VirtualBox's own DHCP server was answering before my DC. I turned it off, and had to end its leftover process before the client got the right lease. That then broke internet for everything: the firewall's LAN had been left on DHCP since my firewall lab, so it picked up a new address from the DC and a default route pointing back into the LAN. I worked hop by hop: ping from the client, DNS straight to 1.1.1.1, then from the firewall itself, then `netstat -rn` showed the bad default route. Fix was a static LAN address and the right default route. Lesson: gateways and servers get static addresses.

- **"Users can log in but their mapped drives and policies don't apply."**
  That happened to me. `gpresult` said there was no policy data for the user, and `gpupdate /force` said LDAP bind failed. My DC's clock had jumped a day after I fixed it, and the client was still on the old time. Kerberos allows five minutes of difference, so Group Policy failed even though cached sign-in worked. Restarting the client re-synced its time from the DC and the tests went to 16 of 16.

- **"An employee was let go. What do you do?"**
  Disable the account, don't delete it. My script scrambles the password, records the groups in the description, removes them, and moves the account to a Disabled Users OU, all tied to the ticket number. I also learned in testing that a disabled user can get back into a session that's already open, so you sign them out or restart their PC too.

- **"How do you know your help desk delegation works?"**
  I tested it with the help desk account's own credentials, not the admin's. It could unlock and reset passwords, and adding someone to the IT group failed with "insufficient access rights." That failure is the pass.

