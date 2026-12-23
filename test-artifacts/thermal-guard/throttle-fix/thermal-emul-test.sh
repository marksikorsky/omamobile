#!/bin/bash
# Check komodo's throttling with emulated temperatures. No load, nothing gets
# hot: only emul_temp is written, below the 105 C critical trip, and it is
# always cleared at the end. Run as root, with no k-guard test running
# (k-guard would take the emulated values for heat and stop that test).
#   thermal-emul-test.sh [soc|battery|all]
set -u
T=${SYS:-/sys}/class/thermal; CPU=${SYS:-/sys}/devices/system/cpu/cpufreq
GPU=${SYS:-/sys}/class/devfreq/1f000000.gpu
WAIT=${WAIT:-1.5}; fail=0
find_type() { local d; for d in "$T"/$1*; do [[ $(<"$d/type") == "$2" ]] && { echo "$d"; return; }; done; return 1; }
declare -A Z C
for z in big mid little gpu; do Z[$z]=$(find_type thermal_zone $z-thermal) || { echo "FAIL no $z-thermal zone"; exit 1; }; done
Z[battery]=$(find_type thermal_zone battery-thermal) || Z[battery]=
C[big]=$(find_type cooling_device cpufreq-cpu7); C[mid]=$(find_type cooling_device cpufreq-cpu4)
C[little]=$(find_type cooling_device cpufreq-cpu0); C[gpu]=$(find_type cooling_device devfreq-1f000000.gpu)
for c in big mid little gpu; do [[ -n ${C[$c]} ]] || { echo "FAIL no cooling device for $c"; exit 1; }; done
clear_all() { local z; for z in "${Z[@]}"; do [[ -n $z ]] && echo 0 > "$z/emul_temp"; done; }
trap clear_all EXIT; trap 'exit 1' INT TERM HUP
emul() { (( $2 < 100000 )) || { echo "refusing $2"; exit 1; }; echo "$2" > "${Z[$1]}/emul_temp"; }
max() { case $1 in big) cat "$CPU/policy7/scaling_max_freq";; mid) cat "$CPU/policy4/scaling_max_freq";;
  little) cat "$CPU/policy0/scaling_max_freq";; gpu) echo $(( $(<"$GPU/max_freq") / 1000 ));; esac; }
want() { # what device state khz
  local s m; s=$(<"${C[$2]}/cur_state"); m=$(max "$2")
  if [[ $s == "$3" && $m == "$4" ]]; then echo "ok   $1: $2 state $s, max $m kHz"
  else echo "FAIL $1: $2 state $s, max $m kHz, want state $3, $4 kHz"; fail=1; fi; }
step() { # zone milliC state khz : from 45 C straight to the temperature and hold
  emul "$1" 45000; sleep "$WAIT"; emul "$1" "$2"; sleep "$WAIT"; want "$1 at $(($2 / 1000)) C" "$1" "$3" "$4"; }
soc() {
  step big 74000 0 2687000; step big 76000 3 2294000; step big 81000 5 1999000; step big 86000 8 1557000
  step big 91000 10 1164000; step big 96000 11 700000; emul big 45000; sleep "$WAIT"; want "big back at 45 C" big 0 2687000; emul big 0
  step mid 74000 0 2367000; step mid 76000 2 2130000; step mid 81000 4 1795000; step mid 86000 7 1328000
  step mid 91000 11 787000; step mid 96000 14 357000; emul mid 45000; sleep "$WAIT"; want "mid back at 45 C" mid 0 2367000; emul mid 0
  step little 74000 0 1950000; step little 76000 1 1849000; step little 81000 2 1696000; step little 86000 5 1328000
  step little 91000 8 955000; step little 96000 11 324000; emul little 45000; sleep "$WAIT"; want "little back at 45 C" little 0 1950000; emul little 0
  step gpu 74000 0 723000; step gpu 76000 2 580000; step gpu 81000 3 521000; step gpu 86000 5 419000
  step gpu 91000 8 302000; step gpu 96000 9 150000; emul gpu 45000; sleep "$WAIT"; want "gpu back at 45 C" gpu 0 723000; emul gpu 0
}
row() { want "$1" big "$2" "$3"; want "$1" mid "$4" "$5"; want "$1" little "$6" "$7"; want "$1" gpu "$8" "$9"; }
battery() {
  [[ -n ${Z[battery]} ]] || { echo "FAIL no battery-thermal zone (old max77779_battery module?)"; fail=1; return; }
  emul battery 35000; sleep "$WAIT"; row "battery 35 C" 0 2687000 0 2367000 0 1950000 0 723000
  emul battery 40500; sleep "$WAIT"; row "battery 40.5 C" 5 1999000 4 1795000 2 1696000 3 521000
  emul battery 43500; sleep "$WAIT"; row "battery 43.5 C" 8 1557000 7 1328000 5 1328000 5 419000
  emul battery 46500; sleep "$WAIT"; row "battery 46.5 C" 10 1164000 11 787000 8 955000 8 302000
  emul battery 40500; sleep "$WAIT"; row "battery back to 40.5 C" 5 1999000 4 1795000 2 1696000 3 521000
  emul battery 37500; sleep "$WAIT"; row "battery back to 37.5 C" 0 2687000 0 2367000 0 1950000 0 723000
}
case ${1:-all} in soc) soc;; battery) battery;; all) soc; battery;; *) echo "usage: $0 [soc|battery|all]"; exit 64;; esac
clear_all
(( fail )) && { echo "RESULT: FAIL"; exit 1; }; echo "RESULT: PASS"
