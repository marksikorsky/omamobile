#!/bin/bash
# CAM-CROP part A: omacam 17a263c, logs + screenshots (kept on the phone/Mac only) + switches + photos
O=/var/lib/k-cam/crop-a; rm -rf $O; mkdir -p $O/photos $O/shots; chown -R marcus $O; L=$O/steps.log; S=$O/samples.log
E="export XDG_RUNTIME_DIR=/run/user/1000 WAYLAND_DISPLAY=wayland-1 HYPRLAND_INSTANCE_SIGNATURE=\$(ls /run/user/1000/hypr | head -1)"
BL=$(ls -d /sys/class/backlight/* | head -1); bl0=$(cat $BL/brightness)
B=/sys/class/power_supply/max77779-battery
soc(){ m=0; for z in 0 1 2 3; do t=$(cat /sys/class/thermal/thermal_zone$z/temp); [ $t -gt $m ] && m=$t; done; echo $m; }
sample(){ while :; do z=""; for i in 0 1 2 3; do z="$z $(cat /sys/class/thermal/thermal_zone$i/temp)"; done
  echo "$(date +%T) zones(b,m,l,g)=$z bat=$(cat $B/temp) gpu=$(cat /sys/class/devfreq/1f000000.gpu/cur_freq)" >> $S; sleep 2; done; }
dpms(){ su - marcus -c "$E; hyprctl dispatch 'hl.dsp.dpms({ action = \"$1\" })' >/dev/null"; }
sample & SP=$!
trap 'kill $SP; echo $bl0 > $BL/brightness; dpms disable' EXIT TERM
while [ $(soc) -gt 50000 ]; do sleep 5; done
echo "$(date +%T) START soc=$(soc) bat=$(cat $B/temp)" >> $L
dpms enable; echo 400 > $BL/brightness
G="$O/shots"
SCRIPT="wait 5; shot $G/1x.png; zoom 2; wait 5; shot $G/2x.png; zoom 3; wait 4; shot $G/3x.png;
zoom 1; wait 3; shot $G/sw-1x.png; zoom 2; wait 3; shot $G/sw-2x.png; zoom 1; wait 3; shot $G/sw-1x-b.png;
zoom 3; wait 3; shot $G/sw-3x.png; zoom 5; wait 3; shot $G/sw-5x.png; zoom 2; wait 3; shot $G/sw-2x-b.png;
zoom 0.5; wait 3; shot $G/sw-uw.png; zoom 2; wait 4; shot $G/sw-2x-c.png;
zoom 1; wait 3; shutter; wait 5; zoom 2; wait 3; shutter; wait 6; zoom 3; wait 3; shutter; wait 6;
zoom 2; wait 2; hdr on; wait 2; shutter; wait 15; hdr off; wait 2;
mode video; zoom 2; wait 3; shutter; wait 5; shutter; wait 4; mode photo; wait 2; quit"
su - marcus -c "$E; cd $O; exec /var/lib/k-cam/omacam-17a263c --debug --output-dir $O/photos --script '$(echo $SCRIPT | tr '\n' ' ')'" > $O/stdout.txt 2>&1
echo "$(date +%T) END rc=$? soc=$(soc) bat=$(cat $B/temp) files=$(ls $O/photos | wc -l)" >> $L
