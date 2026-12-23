#!/bin/bash
# k-guard --burst-cap proof with emul_temp on big-thermal; empty sleep tests, no load
Z=/sys/class/thermal/thermal_zone0/emul_temp; LOG=/var/log/omamobile/k-guard.log
trap 'echo 0 > $Z' EXIT
waitline(){ local n=$(wc -l < $LOG) i l; for i in $(seq 1 50); do l=$(tail -n +$((n+1)) $LOG | grep -a "$1" | head -1); [ -n "$l" ] && { echo "  guard: $l"; return 0; }; sleep 0.2; done; echo "  (no line with $1)"; }
st(){ echo "  $(date +%T) test=$(systemctl is-active k-test-$1)"; }
echo "### (h) --burst-cap 85, limit 70 hold 2: one reading at 80 -> test survives"
k-guard run bc-h --soc 70 --soc-hold 2 --burst-cap 85 --bat 41 -- /usr/bin/sleep 600; sleep 5; st bc-h
echo 80000 > $Z; waitline "soc=80000"; echo 0 > $Z; waitline "over=0"; sleep 4; st bc-h; systemctl stop k-test-bc-h; sleep 2
echo "### (i) --burst-cap 85: two readings in a row at 71 -> killed"
k-guard run bc-i --soc 70 --soc-hold 2 --burst-cap 85 --bat 41 -- /usr/bin/sleep 600; sleep 5; st bc-i
echo 71000 > $Z; waitline "over=1"; waitline "over=2"; echo 0 > $Z; sleep 7; st bc-i; grep -a KILL $LOG | tail -1; sleep 3
echo "### (j) --burst-cap 85: one reading at 85 -> killed at once"
k-guard run bc-j --soc 70 --soc-hold 2 --burst-cap 85 --bat 41 -- /usr/bin/sleep 600; sleep 5; st bc-j
echo 85000 > $Z; waitline "soc=85000"; echo 0 > $Z; sleep 7; st bc-j; grep -a KILL $LOG | tail -1; sleep 3
echo "### (k) no flag (cap 75), limit 70 hold 2: one reading at 75 -> killed at once"
k-guard run bc-k --soc 70 --soc-hold 2 --bat 41 -- /usr/bin/sleep 600; sleep 5; st bc-k
echo 75000 > $Z; waitline "soc=75000"; echo 0 > $Z; sleep 7; st bc-k; grep -a KILL $LOG | tail -1
echo "### (l) refused: --burst-cap 90, and --burst-cap 85 without hold"
k-guard run bc-l --soc 70 --soc-hold 2 --burst-cap 90 -- /usr/bin/sleep 1; echo "  rc=$?"
k-guard run bc-l --soc 70 --burst-cap 85 -- /usr/bin/sleep 1; echo "  rc=$?"
echo "### after: big=$(cat /sys/class/thermal/thermal_zone0/temp) cdev=$(cat /sys/class/thermal/cooling_device*/cur_state | tr -d '\n')"
