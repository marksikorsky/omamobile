#!/bin/bash
# kh.sh TOOL TRIG N: start the camera with TOOL (cam|omacam), send TERM at TRIG (loch = on the
# "LoCH 0 on" line, rand = 0.5-2.5 s after the start), KILL 2 s later; record every task's
# state, wchan and stack every 0.2 s for 8 s, then sysrq w and l. Output /var/log/omamobile/kill-hang-N.txt
TOOL=$1; TRIG=$2; N=$3; F=/var/log/omamobile/kill-hang-$N.txt; BL=/sys/class/backlight/*/brightness
E='export XDG_RUNTIME_DIR=/run/user/1000 WAYLAND_DISPLAY=wayland-1 HYPRLAND_INSTANCE_SIGNATURE=$(ls /run/user/1000/hypr | head -1)'
dpms(){ su - marcus -c "$E; hyprctl dispatch 'hl.dsp.dpms({ action = \"$1\" })'" >/dev/null 2>&1; }
log(){ echo "$(date +%T.%N | cut -c1-12) $*" | tee -a $F; }
snap(){ p=$1; for t in /proc/$p/task/*; do [ -d $t ] || continue
  echo "-- $p/${t##*/} $(cat $t/comm 2>/dev/null) $(grep ^State: $t/status 2>/dev/null | cut -f2) wchan=$(cat $t/wchan 2>/dev/null)"; cat $t/stack 2>/dev/null; done; }
: > $F; pgrep -x omacam && { log "omacam already running, stop"; exit 2; }
trap 'kill $WP 2>/dev/null; [ $TOOL = omacam ] && dpms disable' EXIT
log "run $N tool=$TOOL trig=$TRIG kernel=$(uname -r)"
dmesg -W > /tmp/kh-kmsg-$N.txt 2>&1 & WP=$!; sleep 0.3
if [ $TOOL = cam ]; then cam -c 1 -s role=viewfinder,width=2032,height=1536 --capture=300 > /tmp/kh-cam-$N.txt 2>&1 & P=$!
else dpms enable; echo 1 > $BL; su - marcus -c "$E; exec /var/lib/k-cam/omacam-test --script 'wait 20; quit'" > /tmp/kh-cam-$N.txt 2>&1 &
  for i in $(seq 50); do P=$(pgrep -f '^/var/lib/k-cam/omacam-' | head -1); [ -n "$P" ] && break; sleep 0.05; done; fi
T0=$(date +%s.%N); log "started pid=$P"
if [ $TRIG = loch ]; then for i in $(seq 100); do grep -q "LoCH 0 on" /tmp/kh-kmsg-$N.txt && break; sleep 0.03; done
  log "LoCH seen=$(grep -c 'LoCH 0 on' /tmp/kh-kmsg-$N.txt) after $(awk -v a=$(date +%s.%N) -v b=$T0 "BEGIN{printf \"%.2f\", a-b}") s"
else d=$(awk -v s=$RANDOM 'BEGIN{printf "%.2f", 0.5 + 2.0 * s / 32767}'); sleep $d; log "random delay $d s"; fi
kill -TERM $P; log "TERM sent"; K=0
for i in $(seq 40); do
  [ $i = 11 ] && { kill -KILL $P 2>/dev/null; log "KILL sent"; K=1; }
  if [ -d /proc/$P ]; then { echo "== t+$(awk -v i=$i "BEGIN{printf \"%.1f\", i*0.2}") s"; snap $P; } >> $F
  else log "pid $P gone at t+$(awk -v i=$i "BEGIN{printf \"%.1f\", i*0.2}") s"; break; fi
  for d in $(grep -l "^State:.D" /proc/[0-9]*/task/*/status 2>/dev/null); do t=${d%/status}; echo "D-task $t $(cat $t/comm) wchan=$(cat $t/wchan)"; cat $t/stack; done >> $F
  sync; sleep 0.2; done
{ echo "== PID 1"; snap 1 | head -20; } >> $F
[ $K = 1 ] && sleep 2; [ -d /proc/$P ] && { log "still alive after loop: sysrq w + l"; echo w > /proc/sysrq-trigger; echo l > /proc/sysrq-trigger; sleep 1; dmesg | tail -300 > /var/log/omamobile/kill-hang-$N-sysrq.txt; sync; }
sleep 1; grep -E "csis|LoCH|link 0|stream|stopped|cam|isp|BUG|WARN|hung|watchdog" /tmp/kh-kmsg-$N.txt | cut -c1-200 >> $F
log "cam rc/out: $(tail -2 /tmp/kh-cam-$N.txt | tr '\n' ' ' | cut -c1-200)"; sync
