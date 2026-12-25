#!/bin/bash
# test-only gate 2, boot part (runs once in the masked tfp boot after arm-gate2.sh): K1b (main camera, kexec campr3) then the rv459 slot-B boot for the #450b rerun, with rollback.
# Checks everything first; any failed check stops before anything is written.
set -u
S=/var/lib/k-gate; K=7.3.0-rc6-omamobile-komodo-campr3; C=/var/lib/k-campr; R=/var/lib/k-rv; I=/var/lib/k-combo
say(){ echo "GATE: $*"; echo "k-gate: $*" > /dev/kmsg; }
fail(){ say "$*: stopped, closing the window"; if [ "$(head -c 67108864 /dev/sda23 | sha256sum | cut -c1-16)" != 82cad59b64f30444 ] || [ "$(head -c 67108864 /dev/sda26 | sha256sum | cut -c1-16)" != 018b9d08124d468f ]; then dd if=/var/lib/k-combo/boot_b-tfp2.img of=/dev/sda23 bs=1M conv=fsync status=none; dd if=/var/lib/k-combo/vkb_b-tfp2.img of=/dev/sda26 bs=1M conv=fsync status=none; sync; say "tfp2 written back: $(sha256sum /dev/sda23 | cut -c1-16) $(sha256sum /dev/sda26 | cut -c1-16)"; fi; systemctl unmask omamobile-komodo-modem-boot.service omamobile-modem-boot.target omamobile-modem.service omamobile-fp.service; systemctl disable k-autorun.service k-rbguard.service k-rvrun.service k-gate2-boot.service 2>/dev/null; rm -f /var/lib/k-campr/autorun.conf; sync; systemctl reboot; exit 1; }
sha(){ sha256sum "$1" | cut -c1-16; }
links(){ [ "$(readlink /lib)" = usr/lib ] && [ "$(readlink /bin)" = usr/bin ] && [ "$(readlink /sbin)" = usr/bin ]; }
ls -ld /lib /bin /sbin
links || fail "rootfs links wrong before"
# window
rm -f /var/lib/k-gate/armed; systemctl disable k-gate2-boot.service 2>/dev/null; touch /run/k-window-open; systemd-run --unit=k-window-timer --on-active=60min /usr/local/bin/k-window-close > /dev/null 2>&1; sleep 30
for u in omamobile-komodo-modem-boot.service omamobile-modem-boot.target omamobile-modem.service omamobile-fp.service; do
  [ "$(systemctl is-enabled $u 2>/dev/null)" = masked ] || fail "$u not masked"; done
for u in omamobile-komodo-modem omamobile-fp omamobile-modem; do systemctl is-active -q $u && fail "$u running"; done
pgrep -x storageproxyd >/dev/null && fail "storageproxyd running"
[ -e /var/lib/omamobile/modem-bringup-started ] && fail "modem-bringup-started present"
# inputs
[ "$(sha $C/Image3)" = bfa9f621e6a076d6 ] || fail "Image3 sha"
[ "$(sha $C/X-sec3.dtb)" = db36d6c3affc5e31 ] || fail "X-sec3 sha"
[ -x $C/run8160.sh ] || fail "run8160"
[ "$(sha $R/max77779_charger_testonly.ko)" = 8736600048224a2e ] || fail "testonly ko sha"
[ -s /usr/lib/modules/$K/modules.dep.bin ] && [ -d /usr/lib/modules/$K/kernel ] || fail "campr3 modules"
[ "$(sha $R/boot_b-rv.img)" = 68206b3bdd210cc3 ] || fail "boot_b-rv sha"
[ "$(sha $R/vkb_b-rv.img)" = 898561efa6d43146 ] || fail "vkb_b-rv sha"
[ "$(sha $I/boot_b-tfp2.img)" = 82cad59b64f30444 ] || fail "rollback boot sha"
[ "$(sha $I/vkb_b-tfp2.img)" = 018b9d08124d468f ] || fail "rollback vkb sha"
[ -s /usr/lib/modules/7.3.0-rc6-omamobile-komodo-rv459+/modules.dep.bin ] || fail "rv459 modules"
[ "$(grep PARTNAME /sys/class/block/sda23/uevent)" = PARTNAME=boot_b ] || fail "sda23 not boot_b"
[ "$(grep PARTNAME /sys/class/block/sda26/uevent)" = PARTNAME=vendor_kernel_boot_b ] || fail "sda26 not vkb_b"
for p in sda23 sda26; do [ "$(blockdev --getsize64 /dev/$p)" = 67108864 ] || fail "$p size"; done
for f in boot_b-rv.img vkb_b-rv.img; do [ "$(stat -c %s $R/$f)" = 67108864 ] || fail "$f size"; done
[ "$(head -c 67108864 /dev/sda23 | sha256sum | cut -c1-16)" = 82cad59b64f30444 ] || fail "boot_b now is not tfp2"
[ "$(head -c 67108864 /dev/sda26 | sha256sum | cut -c1-16)" = 018b9d08124d468f ] || fail "vkb_b now is not tfp2"
say "checks ok"
# (a) K1 kit
install -m755 $S/runmain.sh $C/runmain.sh; install -m755 $S/r450b2.sh $R/r450b2.sh
install -m755 $C/guard/k-autorun /usr/local/bin/k-autorun; install -m644 $C/guard/k-autorun.service /etc/systemd/system/k-autorun.service
# (b) D kit
install -m755 $S/k-rbguard /usr/local/bin/k-rbguard; install -m755 $S/k-rvrun /usr/local/bin/k-rvrun
install -m644 $S/k-rbguard.service /etc/systemd/system/k-rbguard.service; install -m644 $S/k-rvrun.service /etc/systemd/system/k-rvrun.service
[ -d $R/results ] && mv $R/results $R/results-rv1-$(date +%H%M%S); [ -f $R/guard.log ] && mv $R/guard.log $R/guard-rv1-$(date +%H%M%S).log
systemctl daemon-reload
systemctl enable k-autorun.service k-rbguard.service k-rvrun.service 2>&1 | tail -3
links || fail "rootfs links wrong after install"
# slot B write
dd if=$R/boot_b-rv.img of=/dev/sda23 bs=1M conv=fsync status=none
dd if=$R/vkb_b-rv.img of=/dev/sda26 bs=1M conv=fsync status=none
sync; echo 3 > /proc/sys/vm/drop_caches
b=$(sha256sum /dev/sda23 | cut -c1-16); v=$(sha256sum /dev/sda26 | cut -c1-16); say "slot B now boot_b $b vkb_b $v"
if [ "$b" != 68206b3bdd210cc3 ] || [ "$v" != 898561efa6d43146 ]; then
  dd if=$I/boot_b-tfp2.img of=/dev/sda23 bs=1M conv=fsync status=none; dd if=$I/vkb_b-tfp2.img of=/dev/sda26 bs=1M conv=fsync status=none; sync
  echo 3 > /proc/sys/vm/drop_caches
  fail "slot B verify failed, tfp2 written back: boot_b $(sha256sum /dev/sda23 | cut -c1-16) vkb_b $(sha256sum /dev/sda26 | cut -c1-16)"
fi
# K1 start
cd $C || fail "cd"
printf 'TAG=campr3main\nMODE=\nRUNS=1\nSCRIPT=%s/runmain.sh\n' $C > $C/autorun.conf
rm -rf $C/results/campr3main
python3 mkinitrd.py vr initrd.img > /dev/null || fail "initrd"
kexec -c -l $C/Image3 --initrd=$C/initrd.img --dtb=$C/X-sec3.dtb --reuse-cmdline \
  --append='systemd.mask=omamobile-modem-boot.target systemd.mask=omamobile-modem.service systemd.mask=omamobile-komodo-modem.service systemd.mask=omamobile-fp.service systemd.mask=omamobile-aoc.service systemd.mask=omamobile-komodo-idle-power.service gs_decon.stage=1' || fail "kexec load"
links || fail "rootfs links wrong at the end"
sync
say "ok: kexec into campr3 (K1b) in 5 s"
systemd-run --on-active=5 systemctl kexec > /dev/null 2>&1
