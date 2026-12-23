#!/bin/bash
# k-guard --soc-hold proof with emul_temp on big-thermal; no load (sleep tests)
Z=/sys/class/thermal/thermal_zone0/emul_temp; LOG=/var/log/omamobile/k-guard.log
trap 'echo 0 > $Z' EXIT
waitline(){ # wait until the guard logs a line containing $1, max 10 s; print it
  local n=$(wc -l < $LOG) i; for i in $(seq 1 50); do l=$(tail -n +$((n+1)) $LOG | grep -a "$1" | head -1); [ -n "$l" ] && { echo "  guard: $l"; return 0; }; sleep 0.2; done; echo "  (no line with $1)"; }
st(){ echo "  $(date +%T) test=$(systemctl is-active k-test-$1)"; }
echo "### (e) one reading at 71 C, limit 70, hold 2 -> test survives"
k-guard run hold-e --soc 70 --soc-hold 2 --bat 41 -- /usr/bin/sleep 600; sleep 5; st hold-e
echo 71000 > $Z; waitline "soc=71000"; echo 0 > $Z; waitline "over=0"; sleep 4; st hold-e
grep -a "KILL" $LOG | tail -1; systemctl stop k-test-hold-e; sleep 2
echo "### (f) two readings in a row at 71 C, limit 70, hold 2 -> test killed"
k-guard run hold-f --soc 70 --soc-hold 2 --bat 41 -- /usr/bin/sleep 600; sleep 5; st hold-f
echo 71000 > $Z; waitline "over=1"; waitline "over=2"; echo 0 > $Z; sleep 7; st hold-f; grep -a "KILL" $LOG | tail -2
sleep 3
echo "### (g) one reading at 75 C (cap), limit 70, hold 2 -> test killed at once"
k-guard run hold-g --soc 70 --soc-hold 2 --bat 41 -- /usr/bin/sleep 600; sleep 5; st hold-g
echo 75000 > $Z; waitline "soc=75000"; echo 0 > $Z; sleep 7; st hold-g; grep -a "KILL" $LOG | tail -2
echo "### after: big=$(cat /sys/class/thermal/thermal_zone0/temp) cdev=$(cat /sys/class/thermal/cooling_device*/cur_state | tr -d '\n')"
