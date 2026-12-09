# Lab 1: Two-Site Enterprise Network (Cisco Packet Tracer)

A small company with a headquarters and a branch office, connected over a WAN link and sharing one internet connection at HQ.

**Skills shown:** VLANs, 802.1Q trunking, router-on-a-stick inter-VLAN routing, OSPF, DHCP, NAT/PAT, extended ACLs, SSH-only management, switch port hardening (port security, BPDU guard, DHCP snooping), verification and troubleshooting.

## Topology

```mermaid
flowchart LR
    ISP["ISP<br/>203.0.113.2<br/>Lo0 8.8.8.8"]
    R1["R1-HQ<br/>2911"]
    R2["R2-BRANCH<br/>2911"]
    SW1["SW1-HQ<br/>2960"]
    SW2["SW2-BRANCH<br/>2960"]
    PCS["PC-STAFF1<br/>VLAN 10"]
    PCG["PC-GUEST1<br/>VLAN 20"]
    PCB["PC-BRANCH1<br/>VLAN 30"]
    ISP ---|"Gi0/0 - Gi0/2<br/>203.0.113.0/30"| R1
    R1 ---|"Gi0/1 - Gi0/1<br/>10.0.0.0/30 OSPF"| R2
    R1 ---|"Gi0/0 - Gi0/1<br/>trunk"| SW1
    R2 ---|"Gi0/0 - Gi0/1<br/>trunk"| SW2
    SW1 ---|Fa0/1| PCS
    SW1 ---|Fa0/2| PCG
    SW2 ---|Fa0/1| PCB
```

## Addressing plan

| Network | VLAN | Subnet | Gateway | Notes |
|---|---|---|---|---|
| HQ Staff | 10 | 192.168.10.0/24 | 192.168.10.1 | DHCP from R1 (.11 and up) |
| HQ Guest | 20 | 192.168.20.0/24 | 192.168.20.1 | DHCP from R1, internet only |
| HQ Management | 99 | 192.168.99.0/24 | 192.168.99.1 | SW1 = .2 |
| Branch Staff | 30 | 192.168.30.0/24 | 192.168.30.1 | DHCP from R2 |
| Branch Management | 99 | 192.168.199.0/24 | 192.168.199.1 | SW2 = .2 |
| Native (unused) | 999 | none | none | Trunk native VLAN, no hosts |
| Parking lot | 998 | none | none | Unused ports, shut down |
| HQ to Branch WAN | none | 10.0.0.0/30 | none | R1 .1, R2 .2 |
| HQ to ISP | none | 203.0.113.0/30 | none | R1 .1, ISP .2 |

## Build it

1. **Get Packet Tracer.** Enroll in the free "Getting Started with Cisco Packet Tracer" course at netacad.com and download it.
2. **Place devices:** three 2911 routers (R1-HQ, R2-BRANCH, ISP), two 2960-24TT switches (SW1-HQ, SW2-BRANCH) and three PCs.
3. **Cable it** with copper straight-through cables, using the exact ports in the topology above.
4. **Configure each device** from the `configs/` folder. Click the device, open the CLI tab, then type `enable` and `configure terminal` and paste the file. Do it in this order: ISP, R1-HQ, R2-BRANCH, SW1-HQ, SW2-BRANCH.
   - Better for learning: type it yourself section by section and read the comments. Paste only to check your work.
5. **Set every PC to DHCP** (Desktop tab, IP Configuration, DHCP). Each one should get an address within a few seconds.
6. **Run the checks below.** The finished build is saved here as `two-site-network.pkt`; open it in Packet Tracer to compare with yours.

> Packet Tracer quirks: if `crypto key generate rsa general-keys modulus 2048` is rejected, type `crypto key generate rsa` and answer `2048` when it asks. If a PC won't get an address after you turn on DHCP snooping, run `no ip dhcp snooping information option` on that switch again and renew the PC.

## Verify it

Run these and save the output in `verification.md`. It shows you know how to prove a network works, not just build it.

| Command | Where | What good looks like |
|---|---|---|
| `show vlan brief` | SW1, SW2 | Correct VLANs exist; Fa0/1 and Fa0/2 are in the right VLANs |
| `show interfaces trunk` | SW1, SW2 | Gi0/1 trunking, native VLAN 999, only the allowed VLANs |
| `show ip interface brief` | R1, R2 | All used interfaces and subinterfaces up/up |
| `show ip ospf neighbor` | R1, R2 | One FULL neighbor (2.2.2.2 or 1.1.1.1) |
| `show ip route` | R2 | `O` routes to 192.168.10/20/99 and an `O*E2` default route |
| `show ip dhcp binding` | R1, R2 | One lease per PC |
| `show ip nat translations` | R1 | Entries after a PC pings 8.8.8.8 |
| `show access-lists` | R1 | Match counters going up on GUEST-IN |
| `show port-security` | SW1, SW2 | Secured ports, no violations |

### Test plan

| From | To | Expected | Why |
|---|---|---|---|
| PC-STAFF1 | 8.8.8.8 | Success | NAT/PAT at R1 |
| PC-BRANCH1 | 8.8.8.8 | Success | OSPF default route to R1, then NAT |
| PC-STAFF1 | PC-BRANCH1 | Success | OSPF between sites |
| PC-GUEST1 | 8.8.8.8 | Success | Guests get internet |
| PC-GUEST1 | 192.168.20.1 | Success | Guests may ping their gateway |
| PC-GUEST1 | PC-STAFF1 | **Fails** | GUEST-IN blocks private networks |
| PC-GUEST1 | PC-BRANCH1 | **Fails** | Same ACL |
| PC-STAFF1 | PC-GUEST1 | **Fails** | Request gets there, but the guest's reply is blocked by GUEST-IN |
| PC-STAFF1 | `ssh -l admin 192.168.99.2` | Success | Staff VLAN is an admin network |
| PC-GUEST1 | `ssh -l admin 192.168.99.2` | **Fails** | Blocked by GUEST-IN and VTY-ADMIN |

## Break/fix tickets

Practice troubleshooting like a real network job. Break one thing at a time, then find and fix it using only `show` commands. All six are done and written up in [troubleshooting.md](troubleshooting.md) with the real output: symptom, commands used, root cause, fix and how I confirmed it.

1. **Branch is down.** On R2, change the WAN `network` statement to area 1. *Hint: `show ip ospf neighbor`, `show ip ospf interface`.*
2. **Branch PCs get no address.** On SW2, run `switchport trunk allowed vlan remove 30` on Gi0/1. *Hint: `show interfaces trunk` and compare the allowed VLAN list.*
3. **Guests lost the internet.** On R1, remove the last line of GUEST-IN (`no permit ip 192.168.20.0 0.0.0.255 any` inside the ACL). *Hint: `show access-lists`; every ACL ends with an invisible "deny everything."*
4. **No internet anywhere.** On R1, remove `ip nat outside` from Gi0/2. *Hint: `show ip nat translations` stays empty.*
5. **Port is dead.** Plug a second switch into SW2 Fa0/1 in place of the PC. *Hint: BPDU guard puts the port in err-disabled; `show interfaces status`.*
6. **Guests can reach staff PCs.** Rebuild GUEST-IN with the `permit ip 192.168.20.0 0.0.0.255 any` line first. *Hint: ACLs stop at the first match, so the order of lines matters.*

## What I learned

- **The first ping often "fails" and that's normal.** Several first pings timed out, then the rest replied. The router had to ARP for the next hop before it could forward anything. Knowing that saved me from chasing a problem that wasn't there.
- **TTL tells you the path.** Pings from the branch PC to 8.8.8.8 came back with TTL 253, one lower than from HQ (254), because they crossed R2, the WAN link and R1 before NAT. A quick way to confirm traffic took the route I expected.
- **A blocked ping is a result, not a failure.** The guest PC getting "Destination host unreachable" from its own gateway when it tried the staff PC was the GUEST-IN ACL doing its job. Writing the test plan first, with the expected result for each line, made that obvious.
- **DHCP proved the whole Layer 2 path.** Each PC got the first address after the excluded range from the right VLAN's pool. That one result confirmed the access ports, trunks, DHCP snooping trust on the uplink and the router subinterfaces all at once.
- **Read the log first.** In the OSPF ticket the router named the problem outright: `mismatch area ID`. In the BPDU guard ticket it said exactly which port and why. Half the troubleshooting was reading what the device already said.
- **"Up" isn't the same as "working."** The branch trunk stayed up and trunking while VLAN 30 was missing from its allowed list, so the PC got no address. `show interfaces trunk` shows the allowed list; the link lights don't.
- **ACL order and the implicit deny cause opposite problems.** Deleting the last permit broke guest internet (everything fell to the hidden deny). Moving that permit to the top broke security silently: guests could reach staff, and only the match counters showed it.
- **The kind of failure is a clue.** "Destination host unreachable" from the gateway meant the router refused the traffic (ACL). Plain timeouts meant packets left but nothing came back (NAT missing on the outside interface).
- **Protection features working look like outages.** BPDU guard err-disabled the port the moment a switch appeared. The fix was removing the switch and resetting the port, not turning the protection off.
- **Next time:** capture `show` output during the build instead of coming back for it; I filled the gaps in [verification.md](verification.md) before running the tickets.
