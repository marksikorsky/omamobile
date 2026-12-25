#!/bin/bash
# #450 second fix, steps 1-4 (review-2026-12-23/450/TEST.md), rerun with the TESTONLY module's own name; nothing heated
P=/sys/class/power_supply; C=$P/max77779-charger; B=$P/max77779-battery; T1=max77779_charger_testonly; PAR=/sys/module/$T1/parameters/test_temp_offset
st(){ echo "[$(date +%T)] $1: status=$(cat $C/status 2>/dev/null) cv=$(cat $C/constant_charge_voltage 2>/dev/null) cvmax=$(cat $C/constant_charge_voltage_max 2>/dev/null) T=$(cat $B/temp 2>/dev/null || echo NA) off=$(cat $PAR 2>/dev/null)"; sync; }
setT(){ T=$(cat $B/temp); echo $(( $1 - T )) > $PAR; echo "target $1 (T=$T, offset $(cat $PAR))"; }
M0=$(dmesg | wc -l); lsmod | grep -E "^max77779"; st before
rmmod max77779_charger; insmod /var/lib/k-rv/max77779_charger_testonly.ko test_temp_offset=0; sleep 20; lsmod | grep -E "^max77779"; st "1 offset0 (expect Charging, CV 4480000)"
setT 485; sleep 20; st "2a 48.5 (expect charging stopped)"
setT 455; sleep 20; st "2b 45.5 (expect 4200000 THEN allowed)"
echo 0 > $PAR; sleep 20; st "2c offset 0 (expect 4480000)"
G=$(basename $(readlink -f /sys/bus/i2c/drivers/max77779-battery/*-0036)); echo "$G" > /sys/bus/i2c/drivers/max77779-battery/unbind; echo "gauge $G unbound"
rmmod $T1; insmod /var/lib/k-rv/max77779_charger_testonly.ko test_temp_offset=0; sleep 25; lsmod | grep -E "^max77779"; st "3a probe at 4.48 without gauge (expect one 'no battery temperature', Not charging)"
echo "$G" > /sys/bus/i2c/drivers/max77779-battery/bind; sleep 20; st "3b gauge back (expect back, allowed)"
rmmod $T1; modprobe max77779_charger; sleep 20; lsmod | grep -E "^max77779"; st "4 normal module back"
echo "== kernel log"; dmesg | tail -n +$((M0+1)) | grep -iE "max77779|power_supply|WARNING|cut here" | cut -c1-200
