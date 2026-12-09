# Lab 2 Walkthrough: OPNsense Firewall, Step by Step

This is the detailed build guide for Lab 2. The [README](README.md) has the design and the test plan; this file walks through every click, shows what you should see at each step, and lists what to check when something doesn't work.

Each part ends with a **Checkpoint** (prove it works before moving on) and a **Why it matters** note (how to explain it in an interview).

Plan on about 2 to 3 hours the first time.

---

## Part 0: Before you start

**You need:**

- Windows PC with virtualization enabled in the BIOS (Task Manager, Performance, CPU shows "Virtualization: Enabled").
- VirtualBox installed.
- `OPNsense-<version>-dvd-amd64.iso.bz2` from opnsense.org/download (pick a mirror close to you). Right-click it, 7-Zip, Extract Here to get the `.iso`.
- `alpine-virt-<version>-x86_64.iso` from alpinelinux.org/downloads ("Virtual" edition).

**Addressing plan.** Write this down; you'll type these numbers a lot.

| Zone | Subnet | Gateway (firewall) | Hosts |
|---|---|---|---|
| WAN | 10.0.2.0/24 (VirtualBox NAT) | n/a | Firewall gets 10.0.2.15 by DHCP |
| LAN | 192.168.56.0/24 (host-only) | 192.168.56.101 | Your Windows PC is 192.168.56.1 |
| GUEST | 10.10.20.0/24 | 10.10.20.1 | DHCP .100 to .199 |
| DMZ | 10.10.30.0/24 | 10.10.30.1 | Web server 10.10.30.10 (static) |

**Why it matters:** Every network project starts with an addressing plan. Non-overlapping subnets per zone are what make zone-based rules possible.

---

## Part 1: Create the firewall VM

1. VirtualBox, **New**.
   - Name `fw01`, ISO Image: the OPNsense `.iso`, Type **BSD**, Version **FreeBSD (64-bit)**.
   - Memory **2048 MB**, CPUs **1**, disk **20 GB**.
   - Finish, but **don't start it yet**.
2. Select `fw01`, **Settings, Network**:

   | Adapter | Enable | Attached to | Name |
   |---|---|---|---|
   | 1 | ✔ | NAT | |
   | 2 | ✔ | Host-only Adapter | VirtualBox Host-Only Ethernet Adapter |
   | 3 | ✔ | Internal Network | type `lab-guest` |
   | 4 | ✔ | Internal Network | type `lab-dmz` |

3. Still on Adapter 1, expand **Advanced, Port Forwarding**, add a rule: Protocol TCP, Host Port `8080`, Guest Port `8080`. (Used in Part 7.)
4. Click OK.

**Checkpoint:** In Windows, run `ipconfig`. You should see an adapter (often "Ethernet 2") with **192.168.56.1**. That's your PC's leg on the LAN.

**If it doesn't work:** No 192.168.56.1 adapter? In VirtualBox, File, Tools, Network Manager, Host-only Networks: make sure one exists with 192.168.56.1/24.

**Why it matters:** Each VirtualBox adapter is a "cable" into a different network. Internal networks are isolated switches that only VMs can see, which is how the zones stay separated.

---

## Part 2: Install OPNsense

1. Start `fw01`. Let it boot the live system (takes a minute or two).
2. At the login prompt type `installer`, password `opnsense`.
3. Keyboard: default. Choose **Install (UFS)**, select the 20 GB disk, confirm.
4. When asked, **set a root password** you'll remember. This replaces the default.
5. Choose **Complete Install**. When it says to reboot: **first remove the ISO.** Machine menu, Settings, Storage, click the ISO under the controller, click the disc icon, **Remove Disk from Virtual Drive**.
6. Reboot.

**Checkpoint:** It boots to a console menu ending in `Enter an option:`, not to the installer again.

**If it doesn't work:** "Incorrect password" with the password you just set almost always means it booted the installer ISO again. Power off, remove the ISO, start again.

---

## Part 3: Assign interfaces and the LAN IP (console)

1. Log in as `root` with your new password.
2. Option **1) Assign interfaces**.
   - LAGGs: `n`. VLANs: `n`.
   - WAN: `em0`. LAN: `em1`. Optional 1: `em2`. Optional 2: `em3`. Press Enter at the next optional prompt to finish, then `y` to confirm.
3. Option **2) Set interface IP address**, choose LAN.
   - Configure IPv4 via DHCP? `n`.
   - Address: `192.168.56.101`, subnet bit count `24`, upstream gateway: press Enter (none).
   - IPv6: `n`, none.
   - Enable DHCP server on LAN? `n` (VirtualBox already runs DHCP on this network).
   - Revert to HTTP? Your choice. HTTP avoids certificate warnings in a lab; switch to HTTPS during hardening.

**Checkpoint:** The console summary shows `LAN (em1) -> v4: 192.168.56.101/24` and WAN with a `10.0.2.15` address. From Windows: `ping 192.168.56.101`.

**If it doesn't work:**
- Ping fails but option 7 (Ping host) from the firewall to `192.168.56.1` works: the network is fine, and the firewall's own filter is dropping your traffic. Option 8 (Shell), run `pfctl -d` to turn off the filter temporarily, finish the wizard in Part 4, and applying the wizard turns it back on with correct rules.
- Both directions fail: check Adapter 2 is Host-only and connected (cable icon), and that `em1` really is adapter 2.

**Why it matters:** One-way connectivity is a classic clue. If A reaches B but B can't reach A, routing and cabling are probably fine and you should look at a filter.

---

## Part 4: Setup wizard (web GUI)

1. On Windows, browse to `http://192.168.56.101` (or `https://` if you kept HTTPS). Log in as `root`.
2. The wizard starts. Use:
   - Hostname `fw01`, Domain `lab.local`.
   - DNS servers `1.1.1.1` and `8.8.8.8`. Leave "Override DNS" unchecked.
   - Time zone `America/New_York`.
   - WAN: type **DHCP**. **Uncheck "Block RFC1918 Private Networks"** and "Block bogon networks".
   - LAN: keep 192.168.56.101/24.
   - Root password: leave blank to keep the current one.
3. **Reload/Apply** at the end.

**Checkpoint:** Lobby, Dashboard loads. Interfaces, Overview shows WAN and LAN up with green arrows.

**Why it matters (the RFC1918 question):** Private addresses should never arrive from the internet, so on a real WAN you keep that block on. Here the WAN is VirtualBox's NAT network, which is private, and forwarded traffic arrives from 10.0.2.2. Leaving the block on would break the port-forward test. Knowing *why* you changed a default is the point.

---

## Part 5: Bring up GUEST and DMZ

### GUEST

1. **Interfaces, [OPT1]**.
2. Check **Enable Interface**. Description: `GUEST`.
3. Leave "Block private networks" and "Block bogon networks" unchecked (those are for WAN-type interfaces).
4. IPv4 Configuration Type: **Static IPv4**.
5. Scroll to **Static IPv4 configuration**: IPv4 address `10.10.20.1`, and in the dropdown next to it pick **24**. IPv4 gateway rules: leave Disabled (an internal interface has no upstream gateway).
6. **Save**, then **Apply changes** at the top.

### DMZ

Repeat on **Interfaces, [OPT2]**: Description `DMZ`, Static IPv4, `10.10.30.1` / **24**, Save, Apply changes.

**Checkpoint:** **Interfaces, Overview** lists four interfaces, all up:

| Interface | Device | IPv4 |
|---|---|---|
| WAN | em0 | 10.0.2.15/24 |
| LAN | em1 | 192.168.56.101/24 |
| GUEST | em2 | 10.10.20.1/24 |
| DMZ | em3 | 10.10.30.1/24 |

Take a screenshot for `screenshots/`.

**If it doesn't work:** Most common mistake is leaving the subnet dropdown on `32`. A /32 is a single host, so nothing else can live on that network.

**Why it matters:** The firewall is the default gateway for each zone. Every packet leaving a zone has to pass through it, which is what lets it enforce policy.

---

## Part 6: DHCP for guests

1. **Services, Dnsmasq DNS & DHCP, General**.
2. **Interface**: open the dropdown and add **GUEST** and **DMZ** (LAN may already be listed). Click outside to close.
3. Leave **DHCP register firewall rules** checked. It automatically allows DHCP traffic on interfaces that have a range.
4. **Apply** at the bottom.
5. **DHCP ranges** tab, click **+**:
   - Interface `GUEST`, Start `10.10.20.100`, End `10.10.20.199`, Description `Guest clients`.
   - **Save**, then **Apply**.

Don't add a range for the DMZ. Servers get static addresses so their address never changes and rules and port forwards keep pointing at the right box.

**Checkpoint:** The DHCP ranges tab shows one GUEST row, .100 to .199.

**Why it matters:** DHCP hands out address, mask, gateway and DNS in one go. The leases page (Dnsmasq, Leases) is the first place to look when a user says "I'm connected but nothing works."

---

## Part 7: The RFC1918 alias

1. **Firewall, Aliases**, click **+**.
2. Name `RFC1918`, Type **Network(s)**.
3. In **Content**, type `10.0.0.0/8` and press **Enter**. Repeat for `172.16.0.0/12` and `192.168.0.0/16`. Each becomes a tag.
4. Description `All private IPv4 ranges`. **Save**, then **Apply**.

**Checkpoint:** The alias list shows `RFC1918` with type Network(s).

**Why it matters:** One object that means "anything internal." Rules stay short and readable, and if you add a new internal zone later the existing block rules already cover it.

---

## Part 8: Firewall rules

Rules apply to traffic **entering** an interface, are checked **top to bottom**, and the **first match wins**. Anything that matches nothing is dropped by the default deny.

To add a rule: **Firewall, Rules**, click **+** (bottom right of the table). In the dialog set the fields below, leave the rest default (Direction **in**, Version **IPv4**, Quick checked), and **Save**. After adding a batch, click **Apply**.

Create them **in this order** so they land in the right order. To fix the order later: tick the checkbox of the rule you want to move, then click the left-arrow button on the rule it should sit above.

### GUEST rules (Interface: GUEST)

| # | Action | Protocol | Source | Destination | Dest. port | Log | Description |
|---|---|---|---|---|---|---|---|
| 1 | Pass | TCP/UDP | GUEST net | GUEST address | 53 (DNS) | | GUEST: allow DNS to firewall |
| 2 | Pass | ICMP | GUEST net | GUEST address | | | GUEST: allow ping to gateway |
| 3 | Block | any | GUEST net | RFC1918 | | ✔ | GUEST: block all private networks |
| 4 | Pass | any | GUEST net | any | | | GUEST: allow internet |

### DMZ rules (Interface: DMZ)

| # | Action | Protocol | Source | Destination | Dest. port | Log | Description |
|---|---|---|---|---|---|---|---|
| 1 | Pass | TCP/UDP | DMZ net | DMZ address | 53 (DNS) | | DMZ: allow DNS to firewall |
| 2 | Pass | UDP | DMZ net | DMZ address | 123 (NTP) | | DMZ: allow NTP to firewall |
| 3 | Block | any | DMZ net | RFC1918 | | ✔ | DMZ: block all private networks |
| 4 | Pass | TCP | DMZ net | any | 80 (HTTP) | | DMZ: allow HTTP out |
| 5 | Pass | TCP | DMZ net | any | 443 (HTTPS) | | DMZ: allow HTTPS out |

**Checkpoint:** Filter the rules list to GUEST, then DMZ, and confirm the order matches the tables. Screenshot each.

**Why it matters (the questions you'll get):**

- *Why are rules 1 and 2 above the block?* The firewall's own GUEST address (10.10.20.1) is inside RFC1918. If the block came first, guests couldn't even use DNS.
- *Why log only the blocks?* Logging every allowed packet buries the interesting events. Blocks are what you investigate.
- *Why does LAN still reach the DMZ server if DMZ can't reach LAN?* The firewall is **stateful**. LAN starts the connection, and the replies are allowed back as part of that tracked session. DMZ can never *start* one inward.
- *Why does the DMZ only get 80/443 out?* Least privilege. The server needs updates, nothing else. If it's compromised, the attacker can't use it to scan or attack on other ports.

---

## Part 9: Publish the web server (port forward)

1. **Firewall, NAT, Destination NAT**, click **+**.
2. Interface **WAN**, Version **IPv4**, Protocol **TCP**.
3. Source: any. Destination: **WAN address**, port `8080`.
4. Redirect target IP `10.10.30.10`, target port `80`.
5. Check **Log**. Description `Publish DMZ web server`.
6. Set the firewall-rule option so it **creates a linked WAN rule** for you.
7. **Save**, **Apply**.

**Checkpoint:** **Firewall, Rules**, filter to WAN: a pass rule for TCP to 10.10.30.10 port 80 now exists, linked to the NAT entry.

How the traffic flows: browser on Windows `localhost:8080` → VirtualBox forwards to the firewall's WAN `10.0.2.15:8080` → the firewall rewrites the destination to `10.10.30.10:80` → the WAN rule allows it → DMZ server answers.

**Why it matters:** This is how a company publishes a web server without exposing anything else. Two pieces must agree: the NAT entry (where to send it) and the rule (whether it's allowed). A port forward without the rule does nothing, and that's a common ticket.

---

## Part 10: Build the test VMs (Alpine)

> **Shortcut:** once you've done this by hand once, the [`test-vms/`](test-vms/) folder has self-configuring versions that set themselves up and run every test in Part 11 at boot. Great for re-testing after a rule change.

Both run straight from the Alpine ISO with no disk. Log in as `root` with no password. Anything you configure is lost on reboot, so leave them running until testing is done.

### DMZ web server

1. VirtualBox, New: Name `dmz-web`, ISO = Alpine virt ISO, Type Linux, Version **Other Linux (64-bit)**, **256 MB** RAM, **no disk** ("Do not add a virtual hard disk").
2. Settings, Network, Adapter 1: **Internal Network**, name `lab-dmz`.
3. Start it, log in as `root`.
4. Configure the network:

   ```sh
   setup-interfaces
   ```
   - Which interface: press Enter (`eth0`).
   - IP address: `10.10.30.10/24`
   - Gateway: `10.10.30.1`
   - Manual configuration: press Enter (`n`).

   ```sh
   rc-service networking restart
   echo "nameserver 10.10.30.1" > /etc/resolv.conf
   ip addr show eth0         # should show 10.10.30.10/24
   ping -c 3 10.10.30.1      # expect: blocked (ICMP isn't allowed on DMZ), that's correct
   ```

5. Install a tiny web server and give it a page. This step is also test 8 (DMZ can reach the web for updates):

   ```sh
   echo "https://dl-cdn.alpinelinux.org/alpine/v3.25/main" > /etc/apk/repositories
   apk update
   apk add busybox-extras
   mkdir -p /www
   echo "<h1>DMZ web server - fw01 lab</h1>" > /www/index.html
   busybox-extras httpd -p 80 -h /www
   ```
   Change `v3.25` to match your Alpine ISO version.

**Checkpoint:** On Windows, browse to **`http://localhost:8080`**. You should see "DMZ web server - fw01 lab". That's test 2.

### Guest client

1. New VM `guest-client`, same settings (Alpine ISO, 256 MB, no disk). Adapter 1: **Internal Network** `lab-guest`.
2. Start, log in as `root`:

   ```sh
   setup-interfaces          # eth0, accept "dhcp", no manual config
   rc-service networking restart
   ip addr show eth0         # expect 10.10.20.1xx/24
   ```

**If it doesn't work:**
- No address on the guest: check Dnsmasq has GUEST selected and a range, then look at Services, Dnsmasq, Leases.
- `apk update` fails on the DMZ server: check `/etc/resolv.conf`, DMZ rules 1, 4 and 5, and that WAN has internet (Interfaces, Overview shows a WAN address).
- `localhost:8080` doesn't load: is `httpd` running (`ps | grep httpd`)? Is the VirtualBox port-forward set on Adapter 1 of `fw01`? Check the live log for the WAN rule.

---

## Part 11: Run the tests

Open **Firewall, Log Files, Live View** in a second browser tab and keep it visible while you test. Blocked attempts should appear in real time.

| # | Where | Command | Expected |
|---|---|---|---|
| 1 | Windows | browse `http://192.168.56.101` | GUI loads |
| 2 | Windows | browse `http://localhost:8080` | DMZ page loads |
| 3 | guest-client | `ip addr show eth0` | 10.10.20.1xx |
| 4 | guest-client | `ping -c 3 1.1.1.1` and `wget -qO- http://example.com` | Both work |
| 5 | guest-client | `ping -c 3 10.10.20.1` | Works |
| 6 | guest-client | `wget -T 5 -qO- http://10.10.30.10` | Times out, block shows in the log |
| 7 | guest-client | `wget -T 5 -qO- http://192.168.56.101` | Times out |
| 8 | dmz-web | `apk update` | Works |
| 9 | dmz-web | `ping -c 3 10.10.20.100` (use the guest's real IP) | Fails, block shows in the log |
| 10 | dmz-web | `ping -c 3 1.1.1.1` | Fails (ICMP not allowed out of the DMZ) |

Record each result in `test-results.md` and screenshot the live log showing the blocks from tests 6 and 9.

**Why it matters:** "I tested it" means nothing without a test plan that includes what should **fail**. Proving the blocks work is the security half of the job.

---

## Part 12: Hardening

1. **System, Settings, Administration:**
   - Protocol **HTTPS** (accept the self-signed certificate warning once).
   - Check **password protect the console menu**.
   - Secure Shell: leave **disabled**.
2. **System, Access, Users**, **+**: create your own admin account, add it to the `admins` group, log in with it, and use that instead of `root` from now on.
3. **Firewall, Settings, Advanced:** in the logging options, turn on logging for the **default block** rule so silently dropped traffic shows in the log.
4. **System, Configuration, Backups:** **Download configuration**. Keep it somewhere safe and **never commit it to GitHub**. It contains password hashes. (The repo's `.gitignore` blocks `config-*.xml`.)

**Why it matters:** A firewall's management plane is a target. Least access (LAN only, no SSH), named accounts instead of a shared root login (accountability in the logs), encrypted management traffic and a known-good backup are the basics an auditor checks first.

---

## Part 13: Break/fix practice

Do each one, write down what you saw and how you found it, then undo it.

1. **Guests can reach the DMZ.** Move GUEST rule 4 above rule 3. Re-run test 6: it now succeeds. *Root cause: first match wins.* Put it back.
2. **The website is down.** Change the Destination NAT target to `10.10.30.11`. Test 2 fails. Find it using **Firewall, Diagnostics, States** (look for the 8080 session and where it's going) and the live log.
3. **"I'm connected but no websites load."** Disable GUEST rule 1. On the guest, `ping 1.1.1.1` still works but `wget http://example.com` fails. *Root cause: DNS is blocked, so names don't resolve. IP traffic still works.*

These make good interview stories: what the symptom was, how you narrowed it down, what fixed it.

---

## Part 14: Commit your evidence

Add to `screenshots/`:

- `01-interfaces-overview`
- `02-rules-guest`, `03-rules-dmz`
- `04-destination-nat`
- `05-live-log-blocks`
- `06-dmz-page-via-port-forward`
- `07`/`08`: console output of each test VM

Fill in `test-results.md`, add a few lines to "What I learned" in the README, then commit and push.
