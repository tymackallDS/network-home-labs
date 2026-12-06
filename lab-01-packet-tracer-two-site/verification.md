# Verification output

Paste the real output from your build here after running each command from the README. Keep it short: the lines that prove it works.

## SW1-HQ: show interfaces trunk

```
(paste here)
```

## R1-HQ: show ip ospf neighbor

```
(paste here)
```

## R2-BRANCH: show ip route

```
(paste here)
```

## R1-HQ: show ip nat translations

```
(paste here)
```

## R1-HQ: show access-lists

```
(paste here)
```

## Test plan results

| From | To | Expected | Result |
|---|---|---|---|
| PC-STAFF1 | 8.8.8.8 | Success | |
| PC-BRANCH1 | 8.8.8.8 | Success | |
| PC-STAFF1 | PC-BRANCH1 | Success | |
| PC-GUEST1 | 8.8.8.8 | Success | |
| PC-GUEST1 | PC-STAFF1 | Fails | |
| PC-STAFF1 | SSH to SW1 192.168.99.2 | Success | |
| PC-GUEST1 | SSH to SW1 192.168.99.2 | Fails | |
