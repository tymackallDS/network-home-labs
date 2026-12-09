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

## Baseline `show` output (9 Dec 2026)

Captured on the working network before the break/fix tickets in [troubleshooting.md](troubleshooting.md).

```
R1-HQ# show ip ospf neighbor
Neighbor ID     Pri   State           Dead Time   Address         Interface
2.2.2.2           1   FULL/DR         00:00:32    10.0.0.2        GigabitEthernet0/1

R1-HQ# show access-lists
Standard IP access list 1
    10 permit 192.168.0.0 0.0.255.255
Extended IP access list GUEST-IN
    10 permit udp any eq bootpc any eq bootps (2 match(es))
    20 permit icmp 192.168.20.0 0.0.0.255 host 192.168.20.1
    30 deny ip 192.168.20.0 0.0.0.255 192.168.0.0 0.0.255.255
    40 deny ip 192.168.20.0 0.0.0.255 10.0.0.0 0.255.255.255
    50 permit ip 192.168.20.0 0.0.0.255 any
Standard IP access list VTY-ADMIN
    10 permit 192.168.99.0 0.0.0.255
    20 permit 192.168.199.0 0.0.0.255
    30 permit 192.168.10.0 0.0.0.255

SW2-BRANCH> show interfaces trunk
Port        Mode         Encapsulation  Status        Native vlan
Gig0/1      on           802.1q         trunking      999

Port        Vlans allowed on trunk
Gig0/1      30,99,999

Port        Vlans allowed and active in management domain
Gig0/1      30,99,999

Port        Vlans in spanning tree forwarding state and not pruned
Gig0/1      30,99,999

R2-BRANCH# show ip route
Gateway of last resort is 10.0.0.1 to network 0.0.0.0

     10.0.0.0/8 is variably subnetted, 2 subnets, 2 masks
C       10.0.0.0/30 is directly connected, GigabitEthernet0/1
L       10.0.0.2/32 is directly connected, GigabitEthernet0/1
O    192.168.10.0/24 [110/2] via 10.0.0.1, 00:09:03, GigabitEthernet0/1
O    192.168.20.0/24 [110/2] via 10.0.0.1, 00:09:03, GigabitEthernet0/1
     192.168.30.0/24 is variably subnetted, 2 subnets, 2 masks
C       192.168.30.0/24 is directly connected, GigabitEthernet0/0.30
L       192.168.30.1/32 is directly connected, GigabitEthernet0/0.30
O    192.168.99.0/24 [110/2] via 10.0.0.1, 00:09:03, GigabitEthernet0/1
     192.168.199.0/24 is variably subnetted, 2 subnets, 2 masks
C       192.168.199.0/24 is directly connected, GigabitEthernet0/0.99
L       192.168.199.1/32 is directly connected, GigabitEthernet0/0.99
O*E2 0.0.0.0/0 [110/1] via 10.0.0.1, 00:09:03, GigabitEthernet0/1

SW1-HQ> show interfaces trunk
Port        Mode         Encapsulation  Status        Native vlan
Gig0/1      on           802.1q         trunking      999

Port        Vlans allowed on trunk
Gig0/1      10,20,99,999

Port        Vlans allowed and active in management domain
Gig0/1      10,20,99,999

Port        Vlans in spanning tree forwarding state and not pruned
Gig0/1      10,20,99,999

R1-HQ# show ip nat translations   (after PC1 pinged 8.8.8.8)
Pro  Inside global     Inside local       Outside local      Outside global
icmp 203.0.113.1:1     192.168.20.11:1    8.8.8.8:1          8.8.8.8:1
icmp 203.0.113.1:2     192.168.20.11:2    8.8.8.8:2          8.8.8.8:2
icmp 203.0.113.1:3     192.168.20.11:3    8.8.8.8:3          8.8.8.8:3
icmp 203.0.113.1:4     192.168.20.11:4    8.8.8.8:4          8.8.8.8:4
```

What it confirms: OSPF is FULL across the WAN link, R2 learns HQ's subnets and the default route from R1 (O*E2), both trunks carry only their site's VLANs with native VLAN 999, the guest ACL denies private networks before permitting the internet, and PAT translates inside hosts to the public address 203.0.113.1.
