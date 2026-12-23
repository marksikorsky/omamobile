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
  cp2=$(awk '/cp2ap_wakeup/ {for(i=2;i<=9;i++) s+=$i} END {print s+0}' /proc/interrupts)
  amp=$(awk '/cs35l41/ {for(i=2;i<=9;i++) s+=$i} END {print s+0}' /proc/interrupts)
  [[ $mode == rtc ]] && rtcwake -m no -s "$secs" >/dev/null
  n0=$(awk '/^suspends/ {print $2+0}' $D/status)
  t0=$(date +%s.%N)
  echo mem >/sys/power/state; rc=$?
  t1=$(date +%s.%N)
  echo 1 >$D/alive 2>/dev/null
  $HOOK post
  cp2b=$(awk '/cp2ap_wakeup/ {for(i=2;i<=9;i++) s+=$i} END {print s+0}' /proc/interrupts)
  echo 0 >/sys/class/rtc/rtc0/wakealarm
  say "cycle $c: state rc=$rc, $(awk -v a="$t0" -v b="$t1" 'BEGIN{printf "%.1f", b-a}') s, cp2ap +$((cp2b - cp2))"
  grep -E "^(suspends|last: wake|cp2|deep|tmu)" $D/status | sed 's/^/    /'
  dmesg | grep "zuma-sleep" | tail -3 | sed 's/^/    /'
  n1=$(awk '/^suspends/ {print $2+0}' $D/status)
  if [[ $n1 == "$n0" ]]; then
    say "cycle $c: refused before the module: $(cat /sys/power/suspend_stats/last_failed_dev) $(cat /sys/power/suspend_stats/last_failed_step) $(cat /sys/power/suspend_stats/last_failed_errno)"
    refused=$((${refused:-0} + 1)); ((refused > 5)) && fail "cycle $c: refused 6 times"
    c=$((c - 1)); sleep 8; continue
  fi
  sleep 2
  ampb=$(awk '/cs35l41/ {for(i=2;i<=9;i++) s+=$i} END {print s+0}' /proc/interrupts)
  say "cycle $c: amplifier IRQs +$((ampb - amp))"
  # 12-22: the bottom amplifier came back reset and its IRQ stormed.
  ((ampb - amp < 500)) || fail "cycle $c: amplifier IRQ storm (+$((ampb - amp)) in 2 s)"
  ! dmesg | tail -50 | grep -q "nobody cared" || fail "cycle $c: an IRQ was disabled (nobody cared)"
  grep -qx "deep: ready" $D/status || fail "cycle $c: module latched an error"
  # The ACPM TMU must come back: errors 0 and every sensor above 10 C.
  read -r terr ta tb tc td < <(awk '/^tmu:/ {print $7, $(NF-4), $(NF-3), $(NF-2), $(NF-1)}' $D/status)
  [[ ${terr:-x} == 0 ]] && ((ta > 10 && tb > 10 && tc > 10 && td > 10)) ||
    fail "cycle $c: TMU not back ($(grep '^tmu:' $D/status))"
  say "cycle $c: TMU back, $ta $tb $tc $td C"
  [[ $(cat /sys/devices/platform/cpif/modem_state) == ONLINE ]] || fail "cycle $c: modem $(cat /sys/devices/platform/cpif/modem_state)"
  data_ok || fail "cycle $c: data dead after the wake"
  say "cycle $c: modem ONLINE, data ok"
  sleep 8
done
echo N >$P/core_test
say "PASS $n/$n"
