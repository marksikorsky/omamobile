#!/bin/bash
# camera R4 under k-guard: M1-M3 heat measurements, then HDR 1x, HDR 2x, Night 1x waiting for the file
O=/var/lib/k-cam/cool; rm -rf $O; mkdir -p $O/photos; chown -R marcus $O; L=$O/steps.log; S=$O/samples.log
E="export XDG_RUNTIME_DIR=/run/user/1000 WAYLAND_DISPLAY=wayland-1 HYPRLAND_INSTANCE_SIGNATURE=\$(ls /run/user/1000/hypr | head -1)"
MAIN=/base/soc/usi@108c00c0/i2c@108c0000/camera@3d
BL=$(ls -d /sys/class/backlight/* | head -1); bl0=$(cat $BL/brightness)
B=/sys/class/power_supply/max77779-battery
soc(){ m=0; for z in 0 1 2 3; do t=$(cat /sys/class/thermal/thermal_zone$z/temp); [ $t -gt $m ] && m=$t; done; echo $m; }
sample(){ while :; do
  z=""; for i in 0 1 2 3; do z="$z $(cat /sys/class/thermal/thermal_zone$i/temp)"; done
  c=""; for i in 0 1 2 3; do c="$c$(cat /sys/class/thermal/cooling_device$i/cur_state)"; done
  f=""; for p in 0 4 7; do f="$f $(cat /sys/devices/system/cpu/cpufreq/policy$p/scaling_cur_freq)"; done
  echo "$(date +%T) step=$(cat $O/cur 2>/dev/null) zones(b,m,l,g)=$z bat=$(cat $B/temp) cdev(l,m,b,g)=$c cpufreq(l,m,b)=$f gpu=$(cat /sys/class/devfreq/1f000000.gpu/cur_freq) load=$(cut -d' ' -f1 /proc/loadavg)" >> $S
  sleep 2; done; }
dpms(){ su - marcus -c "$E; hyprctl dispatch 'hl.dsp.dpms({ action = \"$1\" })' >/dev/null"; }
cool(){ echo cooling > $O/cur; while [ $(soc) -gt 50000 ] || [ $(cat $B/temp) -gt 365 ]; do sleep 5; done; }
start(){ echo $1 > $O/cur; echo "$(date +%T) START $1 soc=$(soc) bat=$(cat $B/temp)" >> $L; }
stop(){ echo "$(date +%T) END $1 rc=$2 soc=$(soc) bat=$(cat $B/temp) $3" >> $L; }
camrun(){ n=$1; secs=$2; vf=$3; cool; start $n
  LIBCAMERA_LOG_LEVELS='*:INFO' timeout -s TERM $secs cam -c $MAIN -s role=viewfinder,width=${vf%x*},height=${vf#*x} -s role=raw,width=4072,height=3072 --capture=1200 > $O/cam-$n.txt 2>&1
  stop $n $? "frames=$(grep -c 'seq:' $O/cam-$n.txt)"; }
ocam(){ su - marcus -c "$E; cd $O; exec $BIN --debug --output-dir $O/photos --script '$1; quit'" >> $O/stdout-$2.txt 2>&1; }
# step NAME SCRIPT: SIGTERM omacam 3 s after a new photo appears (never before 8 s from start)
photo(){ n=$1; s=$2; cool; start $n; dpms enable; echo 1 > $BL/brightness
  before=$(ls $O/photos | wc -l); t0=$(date +%s); ocam "$s" $n & pid=$!
  while kill -0 $pid 2>/dev/null; do
    if [ $(ls $O/photos | wc -l) -gt $before ] && [ $(( $(date +%s) - t0 )) -ge 8 ]; then
      echo "$(date +%T) $n file after $(( $(date +%s) - t0 )) s: $(ls -t $O/photos | head -1)" >> $L
      sleep 3; pkill -TERM -f '^/var/lib/k-cam/omacam-'; break; fi
    sleep 1; done
  wait $pid; stop $n $? "files=$(( $(ls $O/photos | wc -l) - before ))"; dpms disable; }
sample & SP=$!
trap 'kill $SP; echo $bl0 > $BL/brightness; dpms disable' EXIT TERM
sess(){ n=$1; s=$2; cool; start $n; dpms enable; echo 400 > $BL/brightness; before=$(ls $O/photos | wc -l); ocam "$s" $n; stop $n $? "files=$(( $(ls $O/photos | wc -l) - before ))"; dpms disable; }
# while a B run is up, record the CPU lists of its merge threads every second
aff(){ while sleep 1; do p=$(pgrep -f '^/var/lib/k-cam/omacam-86634e2' | head -1); [ -n "$p" ] || continue
  for t in /proc/$p/task/*; do n=$(cat $t/comm 2>/dev/null); case $n in omacam-merge*|*merge*) echo "$(date +%T) $n $(grep Cpus_allowed_list $t/status | awk '{print $2}')";; esac; done; done >> $O/affinity.log; }
A=/var/lib/k-cam/omacam-17a263c; Bb=/var/lib/k-cam/omacam-86634e2
BIN=$A; photo A-hdr1 "wait 3; hdr on; wait 2; shutter; wait 60"
BIN=$A; photo A-night1 "wait 3; hdr off; wait 1; mode night; wait 3; shutter; wait 60"
aff & AP=$!
BIN=$Bb; photo B-2x "wait 3; hdr off; mode photo; zoom 2; wait 3; shutter; wait 60"
BIN=$Bb; photo B-3x "wait 3; zoom 3; wait 3; shutter; wait 60"
BIN=$Bb; photo B-hdr1 "wait 3; hdr on; wait 2; shutter; wait 60"
BIN=$Bb; photo B-night1 "wait 3; hdr off; wait 1; mode night; wait 3; shutter; wait 60"
kill $AP
echo "$(date +%T) DONE" >> $L
