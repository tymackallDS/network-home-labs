# Lab 2: Segmented Network with a pfSense Firewall (VirtualBox)

A virtual firewall protecting three internal zones: a trusted LAN, an untrusted guest network and a DMZ with a public-facing web server.

**Skills shown:** firewall zones and segmentation, stateful rules, aliases, rule order, outbound NAT, port forwarding (destination NAT), DNS and NTP services, logging, firewall hardening, test-driven validation.

## Topology

```mermaid
flowchart TB
    NET(("Internet<br/>via VirtualBox NAT"))
    FW["pfSense<br/>WAN: DHCP (10.0.2.15)"]
    LAN["LAN 10.10.10.0/24<br/>admin client .100"]
    GUEST["GUEST 10.10.20.0/24<br/>guest client .100"]
    DMZ["DMZ 10.10.30.0/24<br/>web server .10"]
    NET --- FW
    FW ---|"em1 .1"| LAN
    FW ---|"em2 .1"| GUEST
    FW ---|"em3 .1"| DMZ
```

| Zone | Interface | Subnet | Firewall IP | Trust | Allowed to |
|---|---|---|---|---|---|
| WAN | em0 | VirtualBox NAT (DHCP) | 10.0.2.15 | Untrusted | Only the port forward to the web server |
| LAN | em1 | 10.10.10.0/24 | 10.10.10.1 | Trusted | Everything, including firewall management |
| GUEST | em2 | 10.10.20.0/24 | 10.10.20.1 | Untrusted | Internet and DNS only |
| DMZ | em3 | 10.10.30.0/24 | 10.10.30.1 | Semi-trusted | Internet only; can never start connections to LAN or GUEST |

## What you need

- A Windows PC with 8 GB+ RAM and virtualization turned on in the BIOS.
- **VirtualBox** (free, virtualbox.org).
- **pfSense CE.** pfsense.org/download sends you to the Netgate store, where the "Netgate Installer" is free with an account. The installer downloads pfSense during setup, so the VM's WAN needs internet (VirtualBox NAT gives it that). If it offers pfSense Plus, open Advanced Options and choose CE.
- **Two small Linux VMs:**
  - an admin/test client with a web browser, such as Linux Mint or Ubuntu Desktop (2 GB RAM);
  - a web server, such as Ubuntu Server or Alpine (512 MB RAM is enough).
  - To save RAM, use one client VM and move its network adapter between LAN and GUEST for testing.

## Build it

### 1. Create the pfSense VM

- Type: BSD, FreeBSD (64-bit). 1 GB RAM, 1 CPU, 16 GB disk.
- Network adapters (VM Settings, Network):

| Adapter | Attached to | Name | Becomes |
|---|---|---|---|
| 1 | NAT | none | em0 (WAN) |
| 2 | Internal Network | `lab-lan` | em1 (LAN) |
| 3 | Internal Network | `lab-guest` | em2 (OPT1, rename to GUEST) |
| 4 | Internal Network | `lab-dmz` | em3 (OPT2, rename to DMZ) |

- Install pfSense, then at the console menu use **option 1 (Assign Interfaces)**: WAN = em0, LAN = em1, OPT1 = em2, OPT2 = em3.
- Use **option 2 (Set interface IP)** to give LAN 10.10.10.1/24 and turn on its DHCP server (range .100 to .199).

### 2. Connect the admin client and run the setup wizard

- Put the client VM's adapter on Internal Network `lab-lan`. It should get a 10.10.10.x address.
- Browse to `https://10.10.10.1` (default login `admin` / `pfsense`) and finish the wizard:
  - set the hostname to `fw01` and the domain to `lab.local`;
  - set DNS to `1.1.1.1` and `8.8.8.8`, and the time zone to America/New_York;
  - **WAN: uncheck "Block private networks and loopback addresses."** VirtualBox's NAT network is itself a private range, so leaving it on would block the port-forward test. On a real internet connection you'd leave it checked; note this in your write-up.
  - **change the admin password.**

### 3. Set up GUEST and DMZ

- **Interfaces, OPT1:** enable, rename to `GUEST`, static IPv4 10.10.20.1/24.
- **Interfaces, OPT2:** enable, rename to `DMZ`, static IPv4 10.10.30.1/24.
- **Services, DHCP Server:**
  - GUEST: range 10.10.20.100 to .199.
  - DMZ: leave DHCP off. Servers get static addresses.
- On the web server VM, attach the adapter to `lab-dmz` and set a static IP of 10.10.30.10/24 with gateway and DNS 10.10.30.1. Install a web server (`sudo apt install nginx` or `apk add nginx`) and confirm it serves a page.

### 4. Create aliases (Firewall, Aliases)

| Name | Type | Contents | Why |
|---|---|---|---|
| `RFC1918` | Network | 10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16 | Every private network in one object |
| `WEB_PORTS` | Port | 80, 443 | Ports the DMZ server offers |

### 5. Firewall rules (Firewall, Rules)

Rules run **top to bottom, and the first match wins.** Order matters.

**GUEST tab**

| # | Action | Protocol | Source | Destination | Port | Why |
|---|---|---|---|---|---|---|
| 1 | Pass | TCP/UDP | GUEST net | GUEST address | 53 | DNS from the firewall |
| 2 | Pass | ICMP | GUEST net | GUEST address | any | Ping the gateway for troubleshooting |
| 3 | Block, log | any | GUEST net | `RFC1918` | any | No access to LAN, DMZ or the firewall's admin pages |
| 4 | Pass | any | GUEST net | any | any | Everything else is the internet |

**DMZ tab**

| # | Action | Protocol | Source | Destination | Port | Why |
|---|---|---|---|---|---|---|
| 1 | Pass | TCP/UDP | DMZ net | DMZ address | 53 | DNS |
| 2 | Pass | UDP | DMZ net | DMZ address | 123 | Time sync |
| 3 | Block, log | any | DMZ net | `RFC1918` | any | A hacked server can't reach inward |
| 4 | Pass | TCP | DMZ net | any | 80, 443 | Software updates only |

**LAN tab:** keep the default "allow LAN to any" rules and the anti-lockout rule. LAN can reach the DMZ server and manage the firewall.

> The firewall is **stateful**: replies to allowed traffic are let back in automatically. That's why LAN can browse the DMZ web server even though DMZ can't start connections to LAN.

### 6. Publish the web server (Firewall, NAT, Port Forward)

- Interface WAN, protocol TCP, destination "WAN address", port 8080, redirect to 10.10.30.10 port 80. Let it add the matching WAN rule.
- In VirtualBox, open the pfSense VM's Settings, Network, Adapter 1, Advanced, Port Forwarding. Add host port 8080 to guest port 8080.
- From your Windows PC, browse to `http://localhost:8080`. You should see the DMZ web page, delivered through the firewall.

### 7. Harden the firewall

- [ ] Admin password changed from the default (wizard).
- [ ] **System, Advanced, Admin Access:** WebGUI on HTTPS only; set "Login Protection"; enable "Password protect the console menu."
- [ ] **SSH stays off** (System, Advanced, Admin Access). The WebGUI is reachable only from LAN.
- [ ] **System, User Manager:** create your own admin account and disable or rename the default `admin`.
- [ ] **Services, NTP:** sync time (logs need correct timestamps).
- [ ] **Status, System Logs, Settings:** log default block rules, so you can see blocked traffic.
- [ ] **Diagnostics, Backup & Restore:** download a configuration backup. **Don't commit it to GitHub:** it contains password hashes.

## Test it

Record results in `test-results.md` and take screenshots of the rules pages and the firewall log.

| # | From | Test | Expected |
|---|---|---|---|
| 1 | LAN client | `ping 1.1.1.1` and browse a website | Works |
| 2 | LAN client | `curl http://10.10.30.10` | Works |
| 3 | LAN client | `https://10.10.10.1` (WebGUI) | Works |
| 4 | GUEST client | Browse a website | Works |
| 5 | GUEST client | `ping 10.10.10.1` / `curl http://10.10.30.10` | **Blocked**, shown in the log |
| 6 | GUEST client | `https://10.10.20.1` (WebGUI) | **Blocked** |
| 7 | DMZ server | `sudo apt update` (or `apk update`) | Works |
| 8 | DMZ server | `ping 10.10.10.100` (LAN client) | **Blocked**, shown in the log |
| 9 | Windows PC | `http://localhost:8080` | DMZ web page loads via the port forward |
| 10 | Any | Status, System Logs, Firewall | Shows the blocks from tests 5, 6 and 8 |

## Break/fix tickets

1. **Guests can reach the LAN.** Drag GUEST rule 4 above rule 3. Test 5 now passes, which is wrong. Why? Put it back.
2. **The website is down.** Change the port forward to 10.10.30.11. Find it with Diagnostics, States and the firewall log.
3. **Guests have no internet but get an address.** Disable GUEST rule 1. Pages fail to load, but `ping 1.1.1.1` works. Explain why (DNS).

## Evidence to commit

- `screenshots/` with the rules for each tab, the port forward, the firewall log showing blocks, and the dashboard.
- `test-results.md` with the table above filled in.
- **Never** commit the configuration backup (`config-*.xml`). The repo's `.gitignore` already blocks it.

## What I learned

*(Fill in after you build it.)*
