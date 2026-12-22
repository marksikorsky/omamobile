#!/bin/bash
# D0, read-only: what the deep-sleep module needs from this phone and kernel.
# Run as root on the phone. Writes nothing outside the output file.
out=${1:-/var/tmp/deep-probe-$(date +%H%M%S).txt}
{
echo "== kernel"; uname -a; cat /proc/cmdline | tr ' ' '\n' | grep -v -i "serial\|androidboot.\(serialno\|imei\)"
modinfo -F vermagic cpif 2>/dev/null || modinfo -F vermagic pcie_gs201_cp
zcat /proc/config.gz 2>/dev/null | grep -E "^CONFIG_(MODVERSIONS|MODULE_SIG|LOCALVERSION|PM_DEBUG|PM_SLEEP_DEBUG|SUSPEND|ARM_PSCI_FW|DEBUG_FS)=" 
echo "== sleep"; cat /sys/power/mem_sleep /sys/power/state; cat /sys/power/pm_test 2>/dev/null
dmesg | grep -i -m5 "psci"
echo "== display"
for d in /sys/bus/platform/devices/19470000.*; do echo "$d -> $(basename "$(readlink -f "$d/driver")")"; done
ls /sys/module | grep -E "decon|km4|panel|komodo_scan|drm" | tr '\n' ' '; echo
cat /sys/module/gs_decon/parameters/* 2>/dev/null | head -20
echo "== wifi / bt"
ls /sys/bus/platform/drivers/gs201-pcie/ 2>/dev/null
ls -d /sys/bus/platform/devices/13120000.pcie 2>/dev/null; readlink -f /sys/bus/platform/devices/13120000.pcie/driver
rfkill -n -o TYPE,SOFT,HARD
ls /usr/lib/systemd/system-sleep/ /etc/systemd/system-sleep/ 2>/dev/null
echo "== modem"
cat /sys/devices/platform/cpif/modem_state
for p in elbi_order keep_in_suspend; do echo "$p=$(cat /sys/module/pcie_gs201_cp/parameters/$p 2>/dev/null)"; done
echo "keep_link_up=$(cat /sys/module/cpif/parameters/keep_link_up 2>/dev/null)"
cat /sys/kernel/debug/gs201-pcie-cp/status 2>/dev/null
grep -E "cp2ap|cpif|pcie" /proc/interrupts | cut -c1-120
cat /sys/class/net/rmnet*/operstate 2>/dev/null | head -3
echo "== other"
ls /var/lib/k1214 2>/dev/null | head; lsmod | grep -E "zuma_sleep|komodo_" 
cat /sys/class/udc/*/state; cat /sys/class/power_supply/*/online 2>/dev/null | tr '\n' ' '; echo
systemctl is-active omamobile-sleepd omamobile-komodo-modem-nosleep 2>/dev/null
} >"$out" 2>&1
echo "$out"
