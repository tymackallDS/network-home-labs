# Automated test VMs

Two throwaway Alpine Linux VMs that configure themselves at boot and run the Lab 2 test plan, so the firewall can be re-tested in a couple of minutes after any rule change.

| VM | Network | Address | Script |
|---|---|---|---|
| `dmz-web` | Internal network `lab-dmz` | 10.10.30.10/24 (static) | [`dmz-web.start`](dmz-web.start): installs a web server, then runs the DMZ tests |
| `guest-client` | Internal network `lab-guest` | DHCP from the firewall | [`guest-client.start`](guest-client.start): runs the GUEST tests |

## How it works

Alpine's live ISO looks on every attached disc for an **apkovl** file (a tarball of `/etc` changes, normally used to save settings on a diskless system). `build-config-iso.sh` packs one per VM with:

- `/etc/network/interfaces`: the VM's address;
- `/etc/local.d/lab.start`: the test script, run once at boot;
- runlevel links so networking and `local` start automatically.

Each test is a real connection attempt that's expected to be either ALLOWED or BLOCKED. The script prints PASS or FAIL for each one and copies the summary to `/etc/issue`, so the results sit right above the login prompt.

## Use it

1. Run `sh build-config-iso.sh` (Linux or WSL with `xorriso`) to build `dmz-web-config.iso` and `guest-client-config.iso`.
2. In VirtualBox, create each VM with the Alpine "virt" ISO, Linux 2.6/3.x/4.x/5.x (64-bit), 512 MB RAM and **no hard disk**.
3. Settings, Network, Adapter 1: Internal Network, `lab-dmz` or `lab-guest`.
4. Settings, Storage, SATA controller: add an optical drive with the matching `-config.iso`.
5. Start `dmz-web` first (the guest tests try to reach it), then `guest-client`. Results appear in about a minute.

To re-test after a change, reset the VM (Machine, Reset). It boots clean and runs the tests again.
