#!/bin/sh
# Builds the boot-time config ISOs for the two Alpine test VMs.
# Each ISO holds an Alpine "apkovl" (a tarball of /etc changes). The Alpine
# live ISO finds it on any attached disc at boot, applies it, and the VM
# configures its network and runs its test script with no typing needed.
# Needs: tar, xorriso (Linux or WSL).
set -e
cd "$(dirname "$0")"
build() { # name, interfaces-stanza, start-script
  d=$(mktemp -d)
  mkdir -p $d/etc/apk $d/etc/network $d/etc/local.d $d/etc/runlevels/boot $d/etc/runlevels/default $d/root
  echo "$1" > $d/etc/hostname
  echo alpine-base > $d/etc/apk/world
  touch $d/etc/.default_boot_services          # keep Alpine's normal boot services
  ln -s /etc/init.d/networking $d/etc/runlevels/boot/networking
  ln -s /etc/init.d/local      $d/etc/runlevels/default/local
  printf 'auto lo\niface lo inet loopback\n\n%s\n' "$2" > $d/etc/network/interfaces
  cp common.sh $d/root/common.sh
  install -m 755 "$3" $d/etc/local.d/lab.start
  mkdir -p seed-$1
  (cd $d && tar --owner=0 --group=0 -czf "$OLDPWD/seed-$1/$1.apkovl.tar.gz" .)
  xorriso -as mkisofs -quiet -J -R -o $1-config.iso seed-$1
  rm -rf $d seed-$1
}
build dmz-web "auto eth0
iface eth0 inet static
	address 10.10.30.10/24
	gateway 10.10.30.1" dmz-web.start
build guest-client "auto eth0
iface eth0 inet dhcp" guest-client.start
ls -l *-config.iso
