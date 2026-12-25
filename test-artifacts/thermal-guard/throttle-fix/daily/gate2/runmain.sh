#!/bin/bash
# K1b (kexec campr3, no network): main camera @3d only. cam at 2024x1536 and 4072x3072, v4l2 8160x6144, AF during stream
O=$(ls -td /var/lib/k-campr/results/*/ | head -1); S=$O/samples.txt
temps(){ echo "$(date +%T) $(for z in /sys/class/thermal/thermal_zone*; do echo -n "$(cat $z/type)=$(cat $z/temp 2>/dev/null) "; done)"; }
maxt(){ m=0; for z in /sys/class/thermal/thermal_zone*/temp; do t=$(cat $z 2>/dev/null || echo 0); [ $t -gt $m ] && m=$t; done; echo $m; }
( while :; do temps >> $S; sync $S; sleep 2; done ) & SP=$!; trap 'kill $SP' EXIT
cool(){ for i in $(seq 60); do t=$(maxt); [ $t -le 50000 ] && return 0; sleep 5; done; echo "too hot: $t, stop"; exit 3; }
hot(){ t=$(maxt); [ $t -ge 70000 ] && { echo "HOT $t after $1, stop"; exit 4; }; }
csis(){ dmesg | tail -n +$((M+1)) | grep -E "csis.*(stopped|LoCH 0 at stop|INT0)" | cut -c1-220; M=$(dmesg | wc -l); }
M=$(dmesg | wc -l); temps; cam -l 2>&1 | grep -vE "INFO|WARN"
for sz in 2024x1536:60 4072x3072:30; do w=${sz%x*}; r=${sz#*x}; h=${r%:*}; n=${sz#*:}
  for k in 1 2 3; do cool; echo "== cam 1 ${w}x${h} start $k $(temps)"
    timeout 15 cam -c 1 -s role=viewfinder,width=$w,height=$h --capture=$n 2>&1 | grep -E "^[0-9.]+ \(|fps|ERROR|rror|bytesused" | tail -3; echo " rc=${PIPESTATUS[0]}"; csis; hot "cam ${w}x${h}/$k"; sync; done; done
for k in 1 2 3; do cool; echo "== v4l2 8160x6144 start $k $(temps)"; /var/lib/k-campr/run8160.sh 2>&1 | tail -1; csis; hot "v4l2/$k"; sync; done
cool; echo "== AF 4-000c while cam 1 streams 2024x1536 $(temps)"
L=$(for d in /sys/class/video4linux/v4l-subdev*; do grep -q "ak7375 4-000c" $d/name && echo ${d##*/}; done | head -1)
timeout 15 cam -c 1 -s role=viewfinder,width=2024,height=1536 --capture=300 > /tmp/afcam.txt 2>&1 & CP=$!; sleep 3
for p in 0 2048 4095; do w=$(v4l2-ctl -d /dev/$L -c focus_absolute=$p 2>&1); sleep 0.5; echo "$L set $p ${w:+($w) }read $(v4l2-ctl -d /dev/$L -C focus_absolute 2>&1 | awk '{print $NF}')"; done
wait $CP; echo " cam rc=$? $(grep -cE '^[0-9.]+ \(' /tmp/afcam.txt) frames, last: $(grep -E '^[0-9.]+ \(' /tmp/afcam.txt | tail -1 | cut -c1-60)"; csis; hot AF; sync
echo "== dmesg errors (all)"; dmesg | grep -iE "csis|dcphy|s5kgn|ak73|gs201|camera|lens|dma|cma" | grep -iE "error|fail|timeout|refus|wedge|bad|warn|oops|bug" | grep -v "link errors" | cut -c1-200 | sort | uniq -c | sort -rn | head -20
temps
