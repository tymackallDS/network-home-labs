# Verification output

Results from the build in `two-site-network.pkt` (Packet Tracer 9.0.1).

## DHCP leases

| PC | VLAN | Address from DHCP | Gateway |
|---|---|---|---|
| PC0 (staff) | 10 | 192.168.10.11 | 192.168.10.1 |
| PC1 (guest) | 20 | 192.168.20.11 | 192.168.20.1 |
| PC2 (branch) | 30 | 192.168.30.11 | 192.168.30.1 |

Each PC got the first address after the excluded range (.1 to .10), from the router for its own VLAN. That proves the access ports, trunks, DHCP snooping (trust on the uplink) and router subinterfaces all work.

## Test plan results

| From | To | Expected | Result |
|---|---|---|---|
| PC1 (guest) | 8.8.8.8 | Success | Success (first ping timed out during ARP, then replies, TTL 254) |
| PC1 (guest) | 192.168.20.1 (gateway) | Success | Success, 2/2 |
| PC1 (guest) | 192.168.10.11 (staff PC) | Fails | Blocked: "Destination host unreachable" from 192.168.20.1 (GUEST-IN ACL) |
| PC2 (branch) | 8.8.8.8 | Success | Success, 3/3, TTL 253 (crossed R2, R1, then NAT to the ISP) |
| PC2 (branch) | 192.168.10.11 (staff PC) | Success | Success across the OSPF WAN link (first ping timed out during ARP) |

## Still to capture

Paste the output of these the next time the lab is open:

- `show ip ospf neighbor` on R1-HQ
- `show ip route` on R2-BRANCH
- `show ip nat translations` on R1-HQ (right after a ping to 8.8.8.8)
- `show access-lists` on R1-HQ
- `show interfaces trunk` on SW1-HQ
