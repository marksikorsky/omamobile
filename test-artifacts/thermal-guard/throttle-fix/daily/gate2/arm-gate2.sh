#!/bin/bash
# test-only: after the Allow, in a normal tfp #2 boot. Checks, stages gate2-boot, masks modem+fingerprint, clean reboot.
# The masked boot then runs gate2-boot.sh once (K1b kexec -> rv459 450b rerun -> rollback to tfp #2).
set -u; S=/var/lib/k-gate
say(){ echo "ARM: $*"; echo "k-gate2-arm: $*" > /dev/kmsg; }
fail(){ say "$*: nothing done"; exit 1; }
[ "$(readlink /lib)" = usr/lib ] && [ "$(readlink /bin)" = usr/bin ] && [ "$(readlink /sbin)" = usr/bin ] || fail "rootfs links"
uname -r | grep -q -- -tfp$ || fail "not tfp"
[ "$(head -c 67108864 /dev/sda23 | sha256sum | cut -c1-16)" = 82cad59b64f30444 ] || fail "boot_b not tfp2"
[ "$(head -c 67108864 /dev/sda26 | sha256sum | cut -c1-16)" = 018b9d08124d468f ] || fail "vkb_b not tfp2"
journalctl -b --no-pager | grep -q "CP ONLINE" || fail "modem never reached ONLINE this boot"
for f in gate2-boot.sh runmain.sh r450b2.sh k-rbguard k-rbguard.service k-rvrun k-rvrun.service k-gate2-boot.service; do [ -s $S/$f ] || fail "missing $f"; done
bash -n $S/gate2-boot.sh || fail "gate2-boot syntax"
install -m644 $S/k-gate2-boot.service /etc/systemd/system/k-gate2-boot.service
systemctl daemon-reload; systemctl enable k-gate2-boot.service 2>&1 | tail -1
touch $S/armed
systemctl mask omamobile-komodo-modem-boot.service omamobile-modem-boot.target omamobile-modem.service omamobile-fp.service 2>&1 | wc -l
sync; say "armed: masked, clean reboot in 5 s"
systemd-run --on-active=5 systemctl reboot > /dev/null 2>&1
