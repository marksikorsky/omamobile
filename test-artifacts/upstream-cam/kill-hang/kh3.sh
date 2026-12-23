#!/bin/bash
# kh2.sh N: as the first k-guard did on 2026-12-23 20:53Z: omacam in its own unit; on "LoCH 0 on",
# SIGKILL to the unit and a blocking systemctl stop; record D tasks every 0.2 s for 8 s.
N=$1; F=/var/log/omamobile/kill-hang-$N.txt; U=k-khu$N; BL=/sys/class/backlight/*/brightness
E='export XDG_RUNTIME_DIR=/run/user/1000 WAYLAND_DISPLAY=wayland-1 HYPRLAND_INSTANCE_SIGNATURE=$(ls /run/user/1000/hypr | head -1)'
dpms(){ su - marcus -c "$E; hyprctl dispatch 'hl.dsp.dpms({ action = \"$1\" })'" >/dev/null 2>&1; }
log(){ echo "$(date +%T.%N | cut -c1-12) $*" | tee -a $F; }
: > $F; trap 'kill $WP 2>/dev/null; dpms disable' EXIT
dmesg -W > /tmp/kh-kmsg-$N.txt 2>&1 & WP=$!; sleep 0.3; dpms enable; echo 1 > $BL
systemd-run -q --unit=$U --slice=k-guard.slice -p User=marcus -p Environment=XDG_RUNTIME_DIR=/run/user/1000 -p Environment=WAYLAND_DISPLAY=wayland-1 /var/lib/k-cam/omacam-test --script "${SCRIPT:-wait 20; quit}"
log "run $N unit $U started"
for i in $(seq 300); do [ $(grep -c "LoCH 0 on" /tmp/kh-kmsg-$N.txt) -ge ${NTH:-1} ] && break; sleep 0.03; done; log "LoCH seen=$(grep -c 'LoCH 0 on' /tmp/kh-kmsg-$N.txt)"
P=$(systemctl show -p MainPID --value $U); systemctl kill -s KILL $U; log "KILL sent to $U (pid $P)"
timeout 15 systemctl stop $U; log "systemctl stop rc=$?"
for i in $(seq 40); do [ -d /proc/$P ] || { log "pid gone at step $i"; break; }
  for d in $(grep -l "^State:.D" /proc/[0-9]*/task/*/status 2>/dev/null); do t=${d%/status}; echo "D-task $t $(cat $t/comm) wchan=$(cat $t/wchan)"; cat $t/stack; done >> $F; sync; sleep 0.2; done
[ -d /proc/$P ] && { log "still alive: sysrq w + l"; echo w > /proc/sysrq-trigger; echo l > /proc/sysrq-trigger; sleep 1; dmesg | tail -300 > /var/log/omamobile/kill-hang-$N-sysrq.txt; sync; }
grep -E "csis|LoCH|link 0|stopped|BUG|WARN|hung" /tmp/kh-kmsg-$N.txt | cut -c1-200 >> $F; sync
