# Troubleshooting log

Six break/fix tickets run on the working network in Packet Tracer (9 Dec 2026). Each one: break one thing, find it using `show` commands and the device logs, fix it, and prove the fix. All output below is copied from the devices.

| # | Ticket | Device | Found with |
|---|---|---|---|
| 1 | Branch is down | R2-BRANCH | Log: `mismatch area ID`; `show ip ospf interface` |
| 2 | Branch PCs get no address | SW2-BRANCH | `show interfaces trunk` (allowed VLANs) |
| 3 | Guests lost the internet | R1-HQ | `show access-lists` (implicit deny) |
| 4 | No internet anywhere | R1-HQ | `show ip nat statistics` (no outside interface) |
| 5 | Port is dead | SW2-BRANCH | Log: BPDU guard; `show interfaces status` |
| 6 | Guests can reach staff PCs | R1-HQ | `show access-lists` (match counts) |

## Ticket 1: Branch is down

- **Break:** on R2, moved the WAN link into the wrong OSPF area:
  `no network 10.0.0.0 0.0.0.3 area 0`, then `network 10.0.0.0 0.0.0.3 area 1`.
- **Symptom:** the branch lost its only path to HQ. Within two seconds R2 logged:
  ```
  %OSPF-5-ADJCHG: Process 1, Nbr 1.1.1.1 on GigabitEthernet0/1 from FULL to DOWN, Neighbor Down: Interface down or detached
  %OSPF-4-ERRRCV: Received invalid packet: mismatch area ID, from backbone area must be virtual-link but not found from 10.0.0.2, GigabitEthernet0/1
  ```
- **Commands used:**
  - `show ip ospf neighbor` on R2: empty, where R1 (1.1.1.1) was FULL before.
  - `show ip ospf interface g0/1` on R2:
    ```
    Internet address is 10.0.0.2/30, Area 1
    Neighbor Count is 0, Adjacent neighbor count is 0
    ```
- **Root cause:** both ends of a link must agree on the OSPF area. R1's side of the 10.0.0.0/30 link is in area 0, R2's was now in area 1, so each router rejected the other's hellos ("mismatch area ID") and the adjacency never formed. The log message names the problem directly.
- **Fix:** on R2, `no network 10.0.0.0 0.0.0.3 area 1`, then `network 10.0.0.0 0.0.0.3 area 0`.
- **How I confirmed it:** about 10 seconds later R2 logged `Nbr 1.1.1.1 ... from LOADING to FULL`, and `show ip ospf neighbor` showed:
  ```
  Neighbor ID     Pri   State      Dead Time   Address    Interface
  1.1.1.1           1   FULL/BDR   00:00:39    10.0.0.1   GigabitEthernet0/1
  ```
- **Seen from R1's side** at the same moment:
  ```
  %OSPF-5-ADJCHG: Process 1, Nbr 2.2.2.2 on GigabitEthernet0/1 from FULL to DOWN, Neighbor Down: Dead timer expired
  %OSPF-5-ADJCHG: Process 1, Nbr 2.2.2.2 on GigabitEthernet0/1 from LOADING to FULL, Loading Done
  ```

## Ticket 2: Branch PCs get no address

- **Break:** on SW2-BRANCH, removed the branch VLAN from the trunk to R2: `interface g0/1`, then `switchport trunk allowed vlan remove 30`.
  (The README originally planned this on SW1 with VLAN 10; I ran it on the branch switch, where the same fault takes out VLAN 30.)
- **Symptom:** on PC2 (branch), `ipconfig /renew` returned `DHCP request failed.` and `ipconfig` showed `IPv4 Address: 0.0.0.0`, no gateway.
- **Commands used:** `show interfaces trunk` on SW2:
  ```
  Port        Mode   Encapsulation  Status     Native vlan
  Gig0/1      on     802.1q         trunking   999

  Port        Vlans allowed on trunk
  Gig0/1      99,999
  ```
  The trunk is up, but VLAN 30 is missing from the allowed list. The baseline showed `30,99,999`.
- **Root cause:** the PC's port is in VLAN 30, and the DHCP server (R2's Gi0/0.30 subinterface) is on the other side of the trunk. With VLAN 30 not allowed on the trunk, the DHCP discover never reached R2. The link looked healthy, which is why the allowed-VLAN list is the thing to check.
- **Fix:** `interface g0/1`, then `switchport trunk allowed vlan add 30`. The `add` keyword matters: `switchport trunk allowed vlan 30` on its own would replace the list and drop VLANs 99 and 999.
- **How I confirmed it:** `show interfaces trunk` listed `30,99,999` again, and `ipconfig /renew` on PC2 got 192.168.30.11, mask 255.255.255.0, gateway 192.168.30.1.

## Ticket 3: Guests lost the internet

- **Break:** on R1, deleted the last line of the guest ACL: `ip access-list extended GUEST-IN`, then `no 50`.
- **Symptom:** from PC1 (guest VLAN 20), `ping 8.8.8.8` went from working to:
  ```
  Reply from 192.168.20.1: Destination host unreachable.
  Packets: Sent = 4, Received = 0, Lost = 4 (100% loss)
  ```
  The reply came from the guest gateway itself, which points at R1 refusing the traffic, not a link or routing problem.
- **Commands used:** `show access-lists` on R1:
  ```
  Extended IP access list GUEST-IN
      10 permit udp any eq bootpc any eq bootps (2 match(es))
      20 permit icmp 192.168.20.0 0.0.0.255 host 192.168.20.1
      30 deny ip 192.168.20.0 0.0.0.255 192.168.0.0 0.0.255.255
      40 deny ip 192.168.20.0 0.0.0.255 10.0.0.0 0.255.255.255
  ```
  There is no longer a line that permits guest traffic to the internet.
- **Root cause:** every ACL ends with an invisible "deny everything." With line 50 gone, internet traffic from VLAN 20 matched nothing and fell through to that implicit deny.
- **Fix:** put the permit back at the end, below the denies:
  `ip access-list extended GUEST-IN`, then `50 permit ip 192.168.20.0 0.0.0.255 any`.
- **How I confirmed it:** `show access-lists` listed line 50 again, and the same ping from PC1 got 4 of 4 replies (TTL 254).

## Ticket 4: No internet anywhere

- **Break:** on R1, `interface g0/2`, then `no ip nat outside`, and cleared the old entries with `clear ip nat translation *`.
- **Symptom:** from PC0 (staff VLAN 10), `ping 8.8.8.8` timed out 4 of 4: `Request timed out.` Unlike Ticket 3 there was no "unreachable" reply: the packets left HQ, but the ISP had no route back to a private 192.168.x.x address.
- **Commands used:** on R1, `show ip nat translations` was empty, and `show ip nat statistics` showed the cause:
  ```
  Total translations: 0 (0 static, 0 dynamic, 0 extended)
  Outside Interfaces:
  Inside Interfaces: GigabitEthernet0/1 , GigabitEthernet0/0.10 , GigabitEthernet0/0.20
  ```
  Inside interfaces are listed, but **no outside interface**.
- **Root cause:** PAT only translates traffic going from an `ip nat inside` interface out an `ip nat outside` interface. With Gi0/2 (the ISP link) no longer marked outside, nothing matched, so packets left with their private source addresses.
- **Fix:** `interface g0/2`, then `ip nat outside`.
- **How I confirmed it:** the same ping from PC0 got 4 of 4 replies (TTL 254). Before the break, the baseline NAT table showed exactly what working PAT looks like: guest PC 192.168.20.11 translated to the router's public address 203.0.113.1.

## Ticket 5: Port is dead

- **Break:** unplugged PC2 from SW2-BRANCH Fa0/1 and plugged a second 2960 switch into that port, the way someone might add a small switch under their desk.
  (The README originally planned this on SW1; I ran it on SW2, whose Fa0/1 has the same PortFast and BPDU guard settings.)
- **Symptom:** the link came up and was shut down within seconds. SW2 logged:
  ```
  %SPANTREE-2-BLOCK_BPDUGUARD: Received BPDU on port FastEthernet0/1 with BPDU Guard enabled. Disabling port.
  %PM-4-ERR_DISABLE: bpduguard error detected on 0/1, putting 0/1 in err-disable state
  %LINK-5-CHANGED: Interface FastEthernet0/1, changed state to administratively down
  ```
  CDP also flagged `Native VLAN mismatch discovered on FastEthernet0/1 (30), with Switch FastEthernet0/1 (1)`, a second sign that a switch, not a PC, was on the port.
- **Commands used:** `show interfaces status` on SW2:
  ```
  Port      Name          Status        Vlan   Duplex  Speed  Type
  Fa0/1     PC-BRANCH1    err-disabled  30     auto    auto   10/100BaseTX
  ```
- **Root cause:** Fa0/1 is an access port with PortFast and BPDU guard, because only an end device belongs there. A switch sends spanning-tree BPDUs; BPDU guard treats that as a possible loop and err-disables the port. The feature worked as designed, so the fix is to remove the cause, not the protection.
- **Fix:** removed the extra switch and reconnected PC2. An err-disabled port stays down until it's reset, so on SW2: `interface f0/1`, `shutdown`, then `no shutdown`.
- **How I confirmed it:** `show interfaces f0/1 status` showed `connected  30  a-full  a-100`, and PC2's `ping 8.8.8.8` got 4 of 4 replies (TTL 253, through R2 and R1).

## Ticket 6: Guests can reach staff PCs

- **Break:** on R1, moved the guest "permit anything" line to the top of GUEST-IN: `no 50`, then `5 permit ip 192.168.20.0 0.0.0.255 any`.
- **Symptom:** nothing looked broken to users, which is what makes this one dangerous. Guests still had internet, but PC1 (guest, 192.168.20.11) could now reach a staff PC:
  ```
  C:\>ping 192.168.10.11
  Reply from 192.168.10.11: bytes=32 time<1ms TTL=127
  Packets: Sent = 4, Received = 4, Lost = 0 (0% loss)
  ```
- **Commands used:** `show access-lists` on R1:
  ```
  Extended IP access list GUEST-IN
      5 permit ip 192.168.20.0 0.0.0.255 any (4 match(es))
      10 permit udp any eq bootpc any eq bootps (2 match(es))
      20 permit icmp 192.168.20.0 0.0.0.255 host 192.168.20.1
      30 deny ip 192.168.20.0 0.0.0.255 192.168.0.0 0.0.255.255
      40 deny ip 192.168.20.0 0.0.0.255 10.0.0.0 0.255.255.255
  ```
  Line 5 has 4 matches: exactly the 4 pings to the staff PC. The deny lines below it never get a chance.
- **Root cause:** ACLs are read top to bottom and stop at the first match. A broad permit above the specific denies matches everything first, so the denies are dead code.
- **Fix:** `no 5`, then `50 permit ip 192.168.20.0 0.0.0.255 any`, so the order is again: allow DHCP and gateway ping, deny private networks, then allow the rest.
- **How I confirmed it:** from PC1, `ping 192.168.10.11` got `Destination host unreachable` from 192.168.20.1 (4 of 4 blocked), and `ping 8.8.8.8` still got 4 of 4 replies. Both halves of the policy work again.
