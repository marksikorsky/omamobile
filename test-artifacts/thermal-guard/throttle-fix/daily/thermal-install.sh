#!/bin/bash
# THERMAL-DAILY (test-only install with rollback): battery-thermal DTB in vendor_kernel_boot_b + patched
# max77779_battery in updates/ on the daily tfp #2 kernel. Normal boot with modem afterwards.
# k-thermal-guard (next boot only): unless /run/k-guard-ext is touched within 360 s, or at once if a zone
# big/mid/little/gpu is missing, it writes vkb_b 018b9d08 back, removes the new module, depmod, reboots.
set -u; S=/var/lib/k-thermal; K=7.3.0-rc6-omamobile-komodo-tfp; MD=/usr/lib/modules/$K
say(){ echo "THERMAL: $*"; echo "k-thermal: $*" > /dev/kmsg; }
fail(){ say "$*: stopped"; exit 1; }
sha(){ sha256sum "$1" | cut -c1-16; }
links(){ [ "$(readlink /lib)" = usr/lib ] && [ "$(readlink /bin)" = usr/bin ] && [ "$(readlink /sbin)" = usr/bin ]; }
ls -ld /lib /bin /sbin; links || fail "rootfs links before"
[ "$(uname -r)" = $K ] || fail "not tfp"
for u in omamobile-komodo-modem-boot.service omamobile-fp.service; do [ "$(systemctl is-enabled $u 2>/dev/null)" = masked ] && fail "$u masked (window open)"; done
[ "$(grep PARTNAME /sys/class/block/sda26/uevent)" = PARTNAME=vendor_kernel_boot_b ] || fail "sda26 not vkb_b"
[ "$(blockdev --getsize64 /dev/sda26)" = 67108864 ] || fail "sda26 size"
[ "$(head -c 67108864 /dev/sda26 | sha256sum | cut -c1-16)" = 018b9d08124d468f ] || fail "vkb_b now is not 018b9d08"
[ "$(head -c 67108864 /dev/sda23 | sha256sum | cut -c1-16)" = 82cad59b64f30444 ] || fail "boot_b now is not 82cad59b"
[ "$(sha /var/lib/k-combo/vkb_b-tfp2.img)" = 018b9d08124d468f ] || fail "rollback vkb sha"
[ "$(sha $S/vkb_b-thermal.img)" = bacb37e747129fdb ] || fail "new vkb sha"
[ "$(stat -c %s $S/vkb_b-thermal.img)" = 67108864 ] || fail "new vkb size"
[ "$(sha $S/max77779_battery.ko)" = 39519bcc438f7f5e ] || fail "module sha"
modinfo $S/max77779_battery.ko | grep -q "vermagic: *$K SMP" || fail "module vermagic"
[ -e $MD/updates/max77779_battery.ko ] && fail "updates/max77779_battery.ko already there"
say "checks ok"
# rollback copies
mkdir -p $S/rollback; cp $MD/kernel/drivers/power/supply/max77779_battery.ko* $S/rollback/; sha256sum $S/rollback/* | cut -c1-16
modinfo -n max77779_battery
# module
install -m644 $S/max77779_battery.ko $MD/updates/max77779_battery.ko; depmod -a $K
[ "$(modinfo -n max77779_battery)" = $MD/updates/max77779_battery.ko ] || { rm -f $MD/updates/max77779_battery.ko; depmod -a $K; fail "depmod does not pick updates/"; }
# guard
install -m755 $S/k-thermal-guard /usr/local/bin/k-thermal-guard; install -m644 $S/k-thermal-guard.service /etc/systemd/system/k-thermal-guard.service
systemctl daemon-reload; systemctl enable k-thermal-guard.service 2>&1 | tail -1; touch $S/pending
links || fail "rootfs links after install"
# vkb_b
dd if=$S/vkb_b-thermal.img of=/dev/sda26 bs=1M conv=fsync status=none; sync; echo 3 > /proc/sys/vm/drop_caches
v=$(sha256sum /dev/sda26 | cut -c1-16); say "vkb_b now $v"
if [ "$v" != bacb37e747129fdb ]; then dd if=/var/lib/k-combo/vkb_b-tfp2.img of=/dev/sda26 bs=1M conv=fsync status=none; sync; echo 3 > /proc/sys/vm/drop_caches
  rm -f $MD/updates/max77779_battery.ko; depmod -a $K; rm -f $S/pending; systemctl disable k-thermal-guard.service
  fail "vkb verify failed; 018b9d08 back: $(sha256sum /dev/sda26 | cut -c1-16)"; fi
say "ok: clean reboot in 5 s"; sync
systemd-run --on-active=5 systemctl reboot > /dev/null 2>&1
