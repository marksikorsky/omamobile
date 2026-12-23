#!/bin/bash
# camera R3 under k-guard: steady-state preview 1x/2x, five 2x shots, HDR/Night repeats waiting for the file
O=/var/lib/k-cam/run3; rm -rf $O; mkdir -p $O/photos; chown -R marcus $O; L=$O/steps.log; S=$O/samples.log
E="export XDG_RUNTIME_DIR=/run/user/1000 WAYLAND_DISPLAY=wayland-1 HYPRLAND_INSTANCE_SIGNATURE=\$(ls /run/user/1000/hypr | head -1)"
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
cool(){ echo cooling > $O/cur; while [ $(soc) -gt 50000 ]; do sleep 5; done; }
# step NAME SCRIPT [WAITFILE]: WAITFILE=1 -> SIGTERM omacam 3 s after a new photo appears (never in its first 5 s)
step(){ n=$1; s=$2; w=${3:-0}; cool; echo $n > $O/cur
  echo "$(date +%T) START $n soc=$(soc) bat=$(cat $B/temp)" >> $L
  dpms enable; echo 1 > $BL/brightness
  before=$(ls $O/photos | wc -l); t0=$(date +%s)
  su - marcus -c "$E; cd $O; exec /var/lib/k-cam/omacam-702501b --debug --output-dir $O/photos --script '$s; quit'" >> $O/stdout-$n.txt 2>&1 &
  pid=$!
  if [ $w = 1 ]; then
    while kill -0 $pid 2>/dev/null; do
      if [ $(ls $O/photos | wc -l) -gt $before ] && [ $(( $(date +%s) - t0 )) -ge 8 ]; then
        echo "$(date +%T) $n file after $(( $(date +%s) - t0 )) s: $(ls -t $O/photos | head -1)" >> $L
        sleep 3; pkill -TERM -f '^/var/lib/k-cam/omacam-702501b'; break; fi
      sleep 1; done
  fi
  wait $pid; rc=$?
  echo "$(date +%T) END $n rc=$rc soc=$(soc) bat=$(cat $B/temp) files=$(( $(ls $O/photos | wc -l) - before ))" >> $L
  dpms disable
}
sample & SP=$!
trap 'kill $SP; echo $bl0 > $BL/brightness' EXIT
step prev1x "wait 3; wait 180"
step prev2x "wait 3; zoom 2; wait 180"
step shots2x "wait 3; zoom 2; wait 3; shutter; wait 10; shutter; wait 10; shutter; wait 10; shutter; wait 10; shutter; wait 10"
step hdr1  "wait 3; hdr on; wait 2; shutter; wait 60" 1
step hdr2  "wait 3; zoom 2; wait 2; hdr on; wait 2; shutter; wait 60" 1
step night1 "wait 3; hdr off; wait 1; mode night; wait 3; shutter; wait 60" 1
echo "$(date +%T) DONE" >> $L
