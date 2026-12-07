# Test results

Firewall: OPNsense 26.7, hostname fw01.lab.local. Fill in after running each test from the README and add a screenshot for anything blocked.

## Configuration check

| Item | Result |
|---|---|
| Interfaces | WAN em0 10.0.2.15/24 (DHCP), LAN em1 192.168.56.101/24, GUEST em2 10.10.20.1/24, DMZ em3 10.10.30.1/24, all up |
| GUEST DHCP | Dnsmasq range 10.10.20.100 to 10.10.20.199 |
| Alias | RFC1918 = 10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16 |
| GUEST rules | 4 rules, in the order shown in the README |
| DMZ rules | 5 rules, in the order shown in the README |
| Destination NAT | WAN TCP 8080 to 10.10.30.10:80, with linked WAN pass rule |

## Traffic tests

| # | From | Test | Expected | Result | Screenshot |
|---|---|---|---|---|---|
| 1 | Windows PC (LAN) | GUI at http://192.168.56.101 | Loads | Pass | |
| 2 | Windows PC (LAN) | http://localhost:8080 | DMZ page loads | | |
| 3 | GUEST client | DHCP address | 10.10.20.1xx | | |
| 4 | GUEST client | Internet | Works | | |
| 5 | GUEST client | Ping 10.10.20.1 | Works | | |
| 6 | GUEST client | http://10.10.30.10 | Blocked, logged | | |
| 7 | GUEST client | http://192.168.56.101 | Blocked | | |
| 8 | DMZ server | apk update | Works | | |
| 9 | DMZ server | Ping 10.10.20.100 | Blocked, logged | | |
| 10 | DMZ server | Ping 1.1.1.1 | Blocked | | |
