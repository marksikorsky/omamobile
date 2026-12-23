#!/bin/bash
# long-sleep-test.sh [MINUTES...]: supervised long sleeps (default 5 10 20).
#
# Why: on komodo CLOCK_MONOTONIC runs through s2idle (no idle state is
# entered through s2idle, so no tick_freeze()), and systemd's service
# watchdogs (3 min) fired at the thaw after every sleep longer than that.
# The night of 2026-12-22 it aborted systemd-logind after a 20 min sleep
# and the autologin session looped until a forced restart.
# omamobile-device-komodo 0.0.14 turns the service watchdogs off
# (10-omamobile-komodo-sleep-watchdog.conf); this checks that it holds.
#
# Run as root, detached, cable out, the screen off, nothing else holding
# sleep:  systemd-run --unit=k-long /path/long-sleep-test.sh 5 10 20
# Log: /var/lib/k-long/run-<time>.log
#
# Each stage: an RTC alarm MINUTES ahead, then `systemctl suspend` (the
# normal path with the system-sleep hooks, Wi-Fi included). A wake before
# 3 minutes (modem, key) doesn't count: up to 4 tries per stage. After
# each wake it checks, and stops at the first failure:
#   - no "Watchdog timeout" in the journal since the start;
#   - journald, logind, networkd, resolved, sddm: same MainPID, NRestarts 0;
#   - sddm's session on tty1 still there, no new autologin failures;
#   - the modem ONLINE and a ping over rmnet;
#   - all thermal zones below 55 C (also polled every 5 s while awake).
set -u
H=/var/lib/k-long; mkdir -p $H
L=$H/run-$(date +%m%d-%H%M%S).log
exec >>"$L" 2>&1
stages=("$@"); ((${#stages[@]})) || stages=(5 10 20)
UNITS=(systemd-journald systemd-logind systemd-networkd systemd-resolved sddm)
say() { echo "$(date +%T) $*"; }
fail() { say "FAIL: $*"; echo 0 >/sys/class/rtc/rtc0/wakealarm; exit 1; }
ids() { local u; for u in "${UNITS[@]}"; do
  systemctl show -p MainPID -p NRestarts --value "$u" 2>/dev/null | paste -sd/; done | paste -sd' '; }
hot() { local z t; for z in /sys/class/thermal/thermal_zone*; do
  t=$(cat "$z/temp" 2>/dev/null) || continue
  ((t >= 55000)) && echo "$(cat "$z/type") $((t / 1000)) C"; done; }
rmnet_ok() { local i; i=$(ip -o -4 addr show | awk '$2 ~ /^rmnet/ {print $2; exit}')
  [[ -n $i ]] && { ping -I "$i" -c1 -W5 1.1.1.1 >/dev/null || ping -I "$i" -c1 -W5 1.1.1.1 >/dev/null; }; }
autologin_fails() { journalctl -q -b --since "@$start" -u sddm 2>/dev/null | grep -c "Failed to take control"; }

start=$(date +%s)
say "start: stages ${stages[*]} min, kernel $(uname -r), device-komodo $(cat /usr/share/omamobile/device-komodo/version 2>/dev/null || pacman -Q omamobile-device-komodo 2>/dev/null)"
[[ -f /usr/lib/systemd/system/service.d/10-omamobile-komodo-sleep-watchdog.conf ]] ||
  fail "10-omamobile-komodo-sleep-watchdog.conf is not installed"
for u in "${UNITS[@]:0:4}"; do
  w=$(systemctl show -p WatchdogUSec --value "$u")
  [[ $w == 0 || $w == infinity ]] || fail "$u still runs with a watchdog ($w): reboot after installing 0.0.14"
done
[[ $(cat /sys/class/udc/*/state 2>/dev/null) == "not attached" ]] || fail "USB attached: take the cable out"
before=$(ids); say "units: $before"
rmnet_ok || fail "no data over rmnet before the first sleep"

for m in "${stages[@]}"; do
  for try in 1 2 3 4; do
    h=$(hot); [[ -z $h ]] || fail "too hot before sleeping: $h"
    r0=$(cat /sys/class/rtc/rtc0/since_epoch); m0=$(awk '{print int($1)}' /proc/uptime)
    echo 0 >/sys/class/rtc/rtc0/wakealarm
    echo $((r0 + m * 60)) >/sys/class/rtc/rtc0/wakealarm
    say "stage $m min, try $try: suspend"
    systemctl suspend --check-inhibitors=no || say "systemctl suspend returned $?"
    # systemctl returns at once; wait for the resume (RTC moved on).
    for ((i = 0; i < m * 60 + 120; i += 5)); do
      sleep 5
      [[ $(journalctl -q -b --since "@$r0" -g 'PM: suspend exit' -k 2>/dev/null | wc -l) -gt 0 ]] && break
    done
    sleep 10
    r1=$(cat /sys/class/rtc/rtc0/since_epoch); m1=$(awk '{print int($1)}' /proc/uptime)
    say "  back: RTC +$((r1 - r0)) s, uptime +$((m1 - m0)) s (uptime runs through s2idle here), wake IRQ $(cat /sys/power/pm_wakeup_irq 2>/dev/null || echo ?)"
    n=$(journalctl -q -b --since "@$start" -g 'Watchdog timeout' 2>/dev/null | wc -l)
    ((n == 0)) || fail "$n watchdog timeouts: $(journalctl -q -b --since "@$start" -g 'Watchdog timeout' -o cat | head -3 | paste -sd';')"
    now=$(ids); [[ $now == "$before" ]] || fail "a unit restarted: before [$before] now [$now]"
    f=$(autologin_fails); ((f == 0)) || fail "sddm autologin failing ($f)"
    loginctl list-sessions --no-legend | grep -q tty1 || fail "no session on tty1"
    [[ $(cat /sys/devices/platform/cpif/modem_state 2>/dev/null) == ONLINE ]] || fail "modem $(cat /sys/devices/platform/cpif/modem_state 2>/dev/null)"
    rmnet_ok || fail "data dead after the wake"
    h=$(hot); [[ -z $h ]] || fail "too hot after the wake: $h"
    say "  ok: no watchdog timeouts, units unchanged, tty1 session, modem and data"
    if ((r1 - r0 >= 200)); then say "stage $m min: PASS (one sleep past the 3 min watchdog)"; break; fi
    ((try < 4)) || fail "stage $m min: no sleep longer than 200 s in 4 tries"
    say "  woke after $((r1 - r0)) s (< 200 s), again in 30 s"; sleep 30
  done
done
echo 0 >/sys/class/rtc/rtc0/wakealarm
say "PASS: stages ${stages[*]} min"
