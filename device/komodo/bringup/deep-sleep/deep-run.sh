#!/bin/bash
# deep-run.sh core|rtc N SECONDS: supervised deep-sleep cycles with the modem
# online. Start it detached (systemd-run --unit=k-deep), with the cable out
# and the screen off: Wi-Fi is unbound during each cycle, so SSH drops and
# comes back after it. Data is checked by ping over the rmnet interface. Log: /var/lib/k-deep/run-<time>.log
# core: the whole preparation, aborted before the firmware (core_test=1).
# rtc:  real SYS_SLEEP, an RTC alarm SECONDS later as the backstop; a modem
#       wake (cp2ap) earlier is counted.
# Stops at the first failed check: modem not ONLINE, data dead, display
# not back, or the module latching an error.
set -u
mode=${1:?core|rtc}; n=${2:-1}; secs=${3:-30}
H=/var/lib/k-deep; mkdir -p $H
L=$H/run-$(date +%m%d-%H%M%S).log
exec >>"$L" 2>&1
D=/sys/kernel/debug/zuma_sleep; P=/sys/module/zuma_sleep/parameters
HOOK=$H/komodo-deep-sleep
say() { echo "$(date +%T.%3N) $*"; }
iface() { ip -o -4 addr show | awk '$2 ~ /^rmnet/ {print $2; exit}'; }
data_ok() {
  local i; i=$(iface)
  [[ -n $i ]] || { say "no rmnet address"; return 1; }
  ping -I "$i" -c1 -W5 1.1.1.1 >/dev/null || { sleep 3; ping -I "$i" -c1 -W5 1.1.1.1 >/dev/null; }
}
fail() { say "FAIL: $*"; $HOOK post; echo s2idle >/sys/power/mem_sleep; say "stopped"; exit 1; }

say "start mode=$mode n=$n secs=$secs kernel=$(uname -r)"
[[ $(cat $P/modem) == Y ]] || fail "module not loaded with modem=1"
data_ok || fail "data dead before the first cycle"
echo "$([[ $mode == core ]] && echo Y || echo N)" >$P/core_test
mkdir -p /etc/omamobile; touch /etc/omamobile/deep-sleep-enable; trap 'rm -f /etc/omamobile/deep-sleep-enable' EXIT
for ((c = 1; c <= n; c++)); do
  why=$($HOOK why); [[ $why == deep ]] || fail "cycle $c: $why"
  $HOOK pre
  [[ $(cat /sys/power/mem_sleep) == *"[deep]"* ]] || fail "cycle $c: hook chose s2idle"
  cp2=$(awk '/cp2ap/ {s=0; for(i=2;i<=9;i++) s+=$i; print s}' /proc/interrupts)
  [[ $mode == rtc ]] && rtcwake -m no -s "$secs" >/dev/null
  t0=$(date +%s.%N)
  echo mem >/sys/power/state; rc=$?
  t1=$(date +%s.%N)
  echo 1 >$D/alive 2>/dev/null
  $HOOK post
  cp2b=$(awk '/cp2ap/ {s=0; for(i=2;i<=9;i++) s+=$i; print s}' /proc/interrupts)
  echo 0 >/sys/class/rtc/rtc0/wakealarm
  say "cycle $c: state rc=$rc, $(awk -v a="$t0" -v b="$t1" 'BEGIN{printf "%.1f", b-a}') s, cp2ap +$((cp2b - cp2))"
  grep -E "^(suspends|last: wake|cp2|deep)" $D/status | sed 's/^/    /'
  dmesg | grep "zuma-sleep" | tail -3 | sed 's/^/    /'
  grep -qx "deep: ready" $D/status || fail "cycle $c: module latched an error"
  [[ $(cat /sys/devices/platform/cpif/modem_state) == ONLINE ]] || fail "cycle $c: modem $(cat /sys/devices/platform/cpif/modem_state)"
  data_ok || fail "cycle $c: data dead after the wake"
  say "cycle $c: modem ONLINE, data ok"
  sleep 8
done
echo N >$P/core_test
say "PASS $n/$n"
