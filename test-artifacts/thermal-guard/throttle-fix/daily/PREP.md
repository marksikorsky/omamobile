# THERMAL-DAILY and GATE2 v2: prepared on the Mac, 2026-12-25 (phone not reachable)

## THERMAL-DAILY (battery-thermal on the daily tfp #2 kernel)

- Module: tfp loads the in-tree `kernel/drivers/power/supply/max77779_battery.ko.zst`
  (none in updates/). Its source is wt-tele's `max77779_battery.c`, blob cafb9a685, the same
  blob as 51e36fe00, so `max77779_battery-for-tfp-tree.patch` applies as is. Built out of tree
  against build-tfp-ext (`build.sh`; KBUILD_MODPOST_WARN=1 because that dir has no
  Module.symvers, and the config has no MODVERSIONS). vermagic
  `7.3.0-rc6-omamobile-komodo-tfp SMP preempt mod_unload aarch64`, sha256 39519bcc438f7f5e….
  New imports: devm_thermal_of_zone_register, thermal_zone_device_priv (CONFIG_THERMAL=y,
  THERMAL_OF=y). The patch only adds the thermal sensor; no charging or gauge code changed.
- DTB: taken from the vendor_kernel_boot_b image 018b9d08 (not /sys/firmware); it has
  `__symbols__`, and `fdtoverlay` with komodo-thermal.dtbo succeeded. Decompiled before/after
  (`classify.txt`, `dts.diff`): changes only under /thermal-zones (battery-thermal added;
  big/mid/little/gpu trips and cooling maps; GPU polling 1000/250 ms, gpu-alert 80 C),
  fuel-gauge@36 gains `#thermal-sensor-cells` and a phandle, `__symbols__` gains the new
  labels. Nothing else changes.
- Image: vkb_b-thermal.img = 018b9d08 with only the DTB replaced (ramdisk and header checked
  identical), AVB footer as before; sha256 bacb37e747129fdb…, thermal DTB dbe1ee84….
  Not committed (its ramdisk holds keys).
- `thermal-install.sh`, in a normal boot (window closed): checks links, slot B = 82cad59b /
  018b9d08 and all hashes; saves the old module; puts the new one in updates/ + depmod and
  checks it is the one picked; arms `k-thermal-guard`; writes vkb_b and reads it back (a
  mismatch writes 018b9d08 back at once); clean reboot. The guard in that boot rolls back on a
  missing SoC zone, or with no `/run/k-guard-ext` for 360 s; `/run/k-thermal-ok` after the
  checks ends it. Rollback = vkb_b 018b9d08, module removed, depmod, reboot.

## GATE2 v2 (K1b + 450b rerun), `gate2/`

`arm-gate2.sh` runs after the Allow in a normal boot: checks (tfp #2 hashes, links, modem
reached ONLINE), installs a one-shot `k-gate2-boot.service`, masks modem and fingerprint,
clean reboot. In that masked boot `gate2-boot.sh` arms the 60 min safety timer, runs every
check, installs K1b (`runmain.sh`) and the 450b rerun (`r450b2.sh`, module name
max77779_charger_testonly), writes slot B rv459 and kexecs campr3. Any failed check there
writes tfp #2 back if needed, unmasks and reboots. The phone stays normal until the Allow.
