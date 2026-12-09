# Lab 2: Segmented Network with an OPNsense Firewall (VirtualBox)

A virtual firewall protecting three internal zones: a trusted admin LAN, an untrusted guest network and a DMZ with a published web server.

Built with **OPNsense 26.7**, the open-source firewall that forked from pfSense. The concepts (zones, stateful rules, aliases, NAT) are the same on pfSense, Palo Alto or a Cisco ASA; only the menus differ. (The folder name says pfSense because that was the original plan.)

**Skills shown:** firewall zones and segmentation, stateful rules, aliases, rule order, outbound NAT, port forwarding (destination NAT), DHCP and DNS services, logging, firewall hardening, test-driven validation.

**Step-by-step build guide:** [WALKTHROUGH.md](WALKTHROUGH.md)

## Topology

```mermaid
flowchart TB
    NET(("Internet<br/>via VirtualBox NAT"))
    PC["Windows PC<br/>192.168.56.1"]
    FW["OPNsense fw01<br/>WAN em0: DHCP 10.0.2.15"]
    GUEST["GUEST 10.10.20.0/24<br/>guest client (DHCP .100-.199)"]
    DMZ["DMZ 10.10.30.0/24<br/>web server .10"]
    NET --- FW
    PC ---|"LAN em1<br/>192.168.56.101"| FW
    FW ---|"em2 .1"| GUEST
    FW ---|"em3 .1"| DMZ
```

| Zone | Interface | VirtualBox adapter | Subnet | Firewall IP | Trust | Allowed to |
|---|---|---|---|---|---|---|
| WAN | em0 | NAT | 10.0.2.0/24 (DHCP) | 10.0.2.15 | Untrusted | Only the port forward to the web server |
| LAN | em1 | Host-only (`192.168.56.0/24`) | 192.168.56.0/24 | 192.168.56.101 | Trusted (admin) | Everything, including firewall management |
| GUEST | em2 | Internal network `lab-guest` | 10.10.20.0/24 | 10.10.20.1 | Untrusted | Internet and DNS only |
| DMZ | em3 | Internal network `lab-dmz` | 10.10.30.0/24 | 10.10.30.1 | Semi-trusted | Web updates out; can never start connections to LAN or GUEST |

**Design choice:** LAN is a VirtualBox *host-only* network, so my Windows PC itself is the admin workstation on the LAN. That saves running a separate desktop VM just to reach the web GUI.

## What you need

- A Windows PC with 8 GB+ RAM and virtualization turned on in the BIOS.
- **VirtualBox** (virtualbox.org).
- **OPNsense** DVD image (`OPNsense-<version>-dvd-amd64.iso.bz2`) from opnsense.org/download or a mirror. Extract the `.bz2` with 7-Zip.
- **Alpine Linux "virtual"** ISO (about 60 MB) for the small guest client and DMZ web server VMs (256 MB RAM each).

## Build it

### 1. Create the OPNsense VM

- Type: BSD, FreeBSD (64-bit). 2 GB RAM, 1 CPU, 20 GB disk. Attach the OPNsense ISO.
- Network adapters (VM Settings, Network):

| Adapter | Attached to | Name | Becomes |
|---|---|---|---|
| 1 | NAT | | em0 (WAN) |
| 2 | Host-only Adapter | VirtualBox Host-Only Ethernet Adapter | em1 (LAN) |
| 3 | Internal Network | `lab-guest` | em2 (OPT1, renamed GUEST) |
| 4 | Internal Network | `lab-dmz` | em3 (OPT2, renamed DMZ) |

- Boot, log in as `installer` / `opnsense`, install to the disk (UFS is fine), set a root password, then **remove the ISO** before rebooting. If you forget, the VM boots the installer again and your new password won't work.
- At the console menu, **option 1 (Assign interfaces):** WAN = em0, LAN = em1, OPT1 = em2, OPT2 = em3.
- **Option 2 (Set interface IP):** put LAN in 192.168.56.0/24 so the host can reach it (mine is 192.168.56.101/24).

### 2. Run the setup wizard from the Windows PC

- Browse to `http://192.168.56.101` and log in as `root`.
- Wizard: hostname `fw01`, domain `lab.local`, DNS `1.1.1.1` and `8.8.8.8`, time zone America/New_York.
- **WAN:** leave "Block RFC1918 private networks" **off**. VirtualBox's NAT network (10.0.2.0/24) is itself private, and the port-forwarded traffic arrives from 10.0.2.2, so the block would break the port-forward test. On a real internet connection you'd leave it on.

> **Troubleshooting I hit:** the PC could ping nothing on the firewall, but the firewall could ping the PC. That pointed at the firewall's own rules, not the network. Temporarily disabling the packet filter from the console shell (`pfctl -d`) let me finish the wizard, and applying the wizard re-enabled it with the correct LAN rules.

### 3. Set up GUEST and DMZ (Interfaces)

- **[OPT1]:** enable, description `GUEST`, static IPv4 10.10.20.1/24.
- **[OPT2]:** enable, description `DMZ`, static IPv4 10.10.30.1/24.
- **Services, Dnsmasq DNS & DHCP:**
  - General: add GUEST and DMZ to the listening interfaces. Leave "DHCP register firewall rules" on, so DHCP is allowed automatically.
  - DHCP ranges: GUEST, 10.10.20.100 to 10.10.20.199.
  - DMZ gets no range. Servers use static addresses.

### 4. Create an alias (Firewall, Aliases)

| Name | Type | Contents | Why |
|---|---|---|---|
| `RFC1918` | Network(s) | 10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16 | Every private network in one object, so one rule blocks all internal zones |

### 5. Firewall rules (Firewall, Rules)

Rules are checked **top to bottom, and the first match wins.** Order matters.

**GUEST**

| # | Action | Protocol | Source | Destination | Port | Why |
|---|---|---|---|---|---|---|
| 1 | Pass | TCP/UDP | GUEST net | GUEST address | 53 | DNS from the firewall |
| 2 | Pass | ICMP | GUEST net | GUEST address | any | Ping the gateway for troubleshooting |
| 3 | Block, log | any | GUEST net | `RFC1918` | any | No access to LAN, DMZ or the firewall's admin pages |
| 4 | Pass | any | GUEST net | any | any | Everything else is the internet |

**DMZ**

| # | Action | Protocol | Source | Destination | Port | Why |
|---|---|---|---|---|---|---|
| 1 | Pass | TCP/UDP | DMZ net | DMZ address | 53 | DNS |
| 2 | Pass | UDP | DMZ net | DMZ address | 123 | Time sync |
| 3 | Block, log | any | DMZ net | `RFC1918` | any | A hacked server can't reach inward |
| 4 | Pass | TCP | DMZ net | any | 80 | Software updates |
| 5 | Pass | TCP | DMZ net | any | 443 | Software updates |

Anything not passed is dropped by the default deny.

**LAN:** keep the default "allow LAN to any" rules and the anti-lockout rule.

> The firewall is **stateful**: replies to allowed traffic are let back in automatically. That's why LAN can browse the DMZ web server even though DMZ can't start connections to LAN.

### 6. Publish the web server (Firewall, NAT, Destination NAT)

- Interface WAN, TCP, destination "WAN address" port 8080, redirect target 10.10.30.10 port 80, log on. Firewall rule: "Register rule" so the matching WAN pass rule is created and linked.
- In VirtualBox, OPNsense VM, Settings, Network, Adapter 1, Advanced, Port Forwarding: host port 8080 to guest port 8080.
- From Windows, browse to `http://localhost:8080`. The DMZ page loads through two NATs: VirtualBox, then the firewall.

### 7. Build the test VMs (Alpine)

Two options: set them up by hand as below, or use the self-configuring VMs in [`test-vms/`](test-vms/), which boot, configure themselves and run the whole test plan automatically.

**DMZ web server** (adapter on Internal Network `lab-dmz`):

```sh
# after logging in as root on the Alpine live ISO
setup-interfaces            # eth0: 10.10.30.10/24, gateway 10.10.30.1
rc-service networking restart
echo "nameserver 10.10.30.1" > /etc/resolv.conf
mkdir -p /www && echo "<h1>DMZ web server - fw01 lab</h1>" > /www/index.html
httpd -p 80 -h /www         # BusyBox web server
```

**Guest client** (adapter on Internal Network `lab-guest`): run `setup-interfaces`, choose `dhcp`, then `rc-service networking restart`. It should get a 10.10.20.1xx address.

### 8. Harden the firewall

- [x] Root password changed from the default during install.
- [x] WAN has no management access; the GUI is reachable only from LAN.
- [x] **System, Settings, Administration:** "Password protect the console menu" on, SSH off.
- [ ] Switch the GUI to HTTPS.
- [ ] **System, Access, Users:** create a personal admin account and stop using `root` for daily work.
- [x] **Firewall, Settings, Advanced:** log packets matched by the default block rule, so dropped traffic is visible.
- [ ] **System, Configuration, Backups:** download a backup. **Don't commit it:** it contains password hashes. The repo's `.gitignore` blocks `config-*.xml`.

## Test it

**Result: 17 of 17 passed.** Full results, the firewall log and screenshots are in [test-results.md](test-results.md).

| # | From | Test | Expected |
|---|---|---|---|
| 1 | Windows PC (LAN) | `http://192.168.56.101` | GUI loads |
| 2 | Windows PC (LAN) | `http://localhost:8080` | DMZ page loads via the port forward |
| 3 | GUEST client | `ip addr` | 10.10.20.1xx from DHCP |
| 4 | GUEST client | `ping 1.1.1.1`, `wget -qO- http://example.com` | Works |
| 5 | GUEST client | `ping 10.10.20.1` | Works (rule 2) |
| 6 | GUEST client | `wget -qO- http://10.10.30.10` | **Blocked**, logged |
| 7 | GUEST client | `wget -qO- http://192.168.56.101` | **Blocked** (no GUI from guest) |
| 8 | DMZ server | `apk update` | Works (80/443 out) |
| 9 | DMZ server | `ping 10.10.20.100` | **Blocked**, logged |
| 10 | DMZ server | `ping 1.1.1.1` | **Blocked** (ICMP not allowed out of the DMZ) |

## Break/fix tickets

1. **Guests can reach the DMZ.** Move GUEST rule 4 above rule 3. Test 6 now passes, which is wrong. Explain why, then put it back.
2. **The website is down.** Change the port forward target to 10.10.30.11. Find the cause with Firewall, Diagnostics, States and the live log.
3. **Guests get an address but no websites load.** Disable GUEST rule 1. `ping 1.1.1.1` still works but `wget http://example.com` fails. Explain why (DNS).

## Evidence

| Screenshot | Shows |
|---|---|
| [01-interfaces-overview](screenshots/01-interfaces-overview.jpg) | All four zones up with their addresses |
| [02-rules-guest](screenshots/02-rules-guest.jpg) | GUEST rules in order |
| [03-rules-dmz](screenshots/03-rules-dmz.jpg) | DMZ rules in order |
| [04-destination-nat](screenshots/04-destination-nat.jpg) | Port forward WAN :8080 to 10.10.30.10:80 |
| [05-live-log-blocks](screenshots/05-live-log-blocks.jpg) | Guest's attempts on DMZ, LAN and the GUI being blocked |
| [06-dmz-page-via-port-forward](screenshots/06-dmz-page-via-port-forward.jpg) | DMZ web page loaded from the Windows PC |
| [07-dmz-web-test-results](screenshots/07-dmz-web-test-results.jpg) | DMZ server's test run: 6 of 6 pass |
| [08-guest-client-test-results](screenshots/08-guest-client-test-results.jpg) | Guest client's test run: 9 of 9 pass |

## What I learned

- **Rule order is everything.** Rules match top to bottom and the first match wins. Allowing DNS and ping to the guest gateway had to sit above the block to private networks, or guests would lose DNS completely.
- **One alias, one rule.** Putting every private range in a single `RFC1918` alias let one block rule keep guests away from the LAN, the DMZ and the firewall's own admin page. Test 7b showed that last part matters: the firewall's guest address is private too.
- **Lab networks bend real-world defaults.** "Block private networks" on the WAN is right on a real internet link, but VirtualBox's NAT network is itself private, so it broke the port-forward test. I left it off here and documented why.
- **Read the direction of a failure.** When the PC couldn't ping the firewall but the firewall could ping the PC, the network was fine and the firewall's own rules were the problem.
- **Test the test.** Test 9 first aimed at an address no VM had (the guest leased .138, not .100). The log still showed the drop, but I changed the test to target the gateway, which always exists.
- **Later lesson (from Lab 4):** this firewall's LAN interface was left on DHCP. It worked until the DHCP server changed, then the firewall picked up a new address and a bad default route. A firewall should always have a static address.
