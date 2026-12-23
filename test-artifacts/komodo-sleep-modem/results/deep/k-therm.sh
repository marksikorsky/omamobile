#!/bin/bash
# all thermal zones + battery + LN8411 die every 3 s; over a limit: stop the test units, log STOP
O=/var/log/omamobile/k-therm.log; B=/sys/class/power_supply/max77779-battery
while :; do
  line="$(date +%T) bat=$(cat $B/temp) i=$(cat $B/current_now) cap=$(cat $B/capacity)"
  soc=0; for z in /sys/class/thermal/thermal_zone*; do t=$(cat $z/temp 2>/dev/null) || continue; n=$(cat $z/type); line="$line $n=$((t/100))"; case $n in big*|mid*|little*|gpu*) [ $t -gt $soc ] && soc=$t;; esac; done
  echo "$line" >> $O
  bt=$(cat $B/temp); die=$(cat /sys/class/thermal/thermal_zone*/type | paste - <(cat /sys/class/thermal/thermal_zone*/temp) | awk '$1=="ln8411-charger"{print $2}')
  if [ "$bt" -ge 400 ] || [ "$soc" -ge 55000 ] || [ "${die:-0}" -ge 80000 ]; then
    echo "$(date +%T) STOP bat=$bt soc=$soc die=$die" >> $O
    systemctl stop k-deep pps-mon 2>/dev/null; echo inhibit-charge > /sys/class/power_supply/ln8411-charger/charge_behaviour 2>/dev/null
  fi
  sleep 3
done
