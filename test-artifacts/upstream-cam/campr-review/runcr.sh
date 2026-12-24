#!/bin/bash
# campr review test set (kexec boot, no network): 4 cameras x 3 starts, AF on the main and UW lens, smoke
O=$(ls -td /var/lib/k-campr/results/*/ | head -1); S=$O/samples.txt
temps(){ echo "$(date +%T) $(for z in /sys/class/thermal/thermal_zone*; do echo -n "$(cat $z/type)=$(cat $z/temp 2>/dev/null) "; done) bat=$(cat /sys/class/power_supply/*battery*/temp 2>/dev/null | head -1)"; }
maxt(){ m=0; for z in /sys/class/thermal/thermal_zone*/temp; do t=$(cat $z 2>/dev/null || echo 0); [ $t -gt $m ] && m=$t; done; echo $m; }
( while :; do temps >> $S; sync $S; sleep 2; done ) & SP=$!; trap 'kill $SP' EXIT
cool(){ for i in $(seq 60); do t=$(maxt); [ $t -le 50000 ] && return 0; sleep 5; done; echo "too hot: $t, stop"; exit 3; }
hot(){ t=$(maxt); [ $t -ge 70000 ] && { echo "HOT $t after $1, stop"; exit 4; }; }
echo "== zones: $(ls /sys/class/thermal | tr '\n' ' ')"; temps
echo "== cameras"; cam -l 2>&1 | grep -vE "INFO|WARN"
for c in 1 2 3 4; do for r in 1 2 3; do cool; echo "== cam $c start $r"
  timeout 10 cam -c $c -s role=viewfinder --capture=60 2>&1 | grep -E "^[0-9.]+ \(|fps|ERROR|rror" | tail -2; echo " rc=${PIPESTATUS[0]}"; hot "cam $c/$r"; sync; done; done
echo "== lenses"; for d in /sys/class/video4linux/v4l-subdev*; do n=$(cat $d/name); case "$n" in *ak73*|*lens*|*vcm*|*dw97*) echo "${d##*/} $n";; esac; done | tee /tmp/lenses
for c in 1 2; do cool; echo "== AF while camera $c streams"; timeout 12 cam -c $c -s role=viewfinder --capture=240 >/dev/null 2>&1 & CP=$!; sleep 2.5
  while read l n; do for p in 0 1023 2048 3071 4095 2048; do w=$(v4l2-ctl -d /dev/$l -c focus_absolute=$p 2>&1); sleep 0.4; echo "$l $n set $p ${w:+($w) }read $(v4l2-ctl -d /dev/$l -C focus_absolute 2>&1 | awk '{print $NF}')"; done; done < /tmp/lenses
  wait $CP; echo " cam rc=$?"; hot "AF $c"; sync; done
cool; echo "== phone-smoke"; timeout 120 /var/lib/k-tele/phone-smoke-fork --here > $O/phone-smoke.txt 2>&1; echo "smoke rc=$?"; tail -15 $O/phone-smoke.txt
echo "== dmesg errors"; dmesg | grep -iE "csis|dcphy|s5kgn|imx|ak73|gs201|camera|lens" | grep -iE "error|fail|timeout|refus|wedge|bad|warn" | cut -c1-200 | sort | uniq -c | sort -rn | head -30
temps
