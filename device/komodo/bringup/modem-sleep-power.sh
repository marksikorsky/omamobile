#!/bin/bash
# SPDX-License-Identifier: MIT
# modem-sleep-power.sh: battery drain with the screen off and the modem up,
# for stage S3 of device/komodo/MODEM-SLEEP-TEST.md (one run per boot: once
# with the modem's inhibitor, once with sleep allowed). Read-only: it changes
# no setting and requests no sleep; auto-sleep (omamobile-sleepd) sleeps or
# not as the boot's policy says. It reads the fuel gauge at the start and
# end of the run and once a minute while awake, counts the sleeps and their
# wake sources, and the modem link's power-ons.
#
# Run detached on the phone as root, cable out (the drain is the gauge's
# only honest number off the charger), screen off and locked, SSH closed:
#
#   systemd-run --unit=modem-sleep-power -E RUN_S=3600 -E LABEL=inhibitor \
#     bash /root/modem-sleep-power.sh
#
# The gauge on this phone starts from a power-on reset at every boot, so its
# percentage is a guess; the charge counter's change and the mean current over
# the run are what the comparison uses, and both runs should start at a
# similar charge. Log: /var/log/omamobile/modem-sleep-power-<LABEL>.log
set -u
RUN_S=${RUN_S:-3600}
LABEL=${LABEL:-run}
out=/var/log/omamobile/modem-sleep-power-$LABEL.log

die() { echo "modem-sleep-power: $*" >&2; exit 1; }
[ "$(id -u)" = 0 ] || die "run as root"
tr -d '\0' < /proc/device-tree/compatible 2>/dev/null | grep -c zumapro-komodo >/dev/null || die "not a Pixel 9 Pro XL (komodo)"
bat=
for d in /sys/class/power_supply/*; do
	[ "$(cat "$d/type" 2>/dev/null)" = Battery ] && { bat=$d; break; }
done
[ -n "$bat" ] || die "no battery in /sys/class/power_supply"
for s in /sys/class/power_supply/*/online; do
	[ "$(cat "$s" 2>/dev/null)" = 1 ] && die "a charger is online: run with the cable out"
done

rd() { cat "$bat/$1" 2>/dev/null || echo NA; }
irq_sum() {	# the modem's wake line and the link's interrupts, all CPUs
	grep -E "$1" /proc/interrupts | awk '{s=0; for (i = 2; i <= 9; i++) s += $i; t += s} END {print t+0}'
}
gauge() { echo "charge_counter=$(rd charge_counter) current_now=$(rd current_now) current_avg=$(rd current_avg) voltage_now=$(rd voltage_now) capacity=$(rd capacity)"; }

mkdir -p "$(dirname "$out")"
t0=$(date +%s)
cc0=$(rd charge_counter)
s0=$(cat /sys/power/suspend_stats/success); f0=$(cat /sys/power/suspend_stats/fail)
cp0=$(irq_sum cp2ap); po0=$(journalctl -k -b --no-pager 2>/dev/null | grep -c 'cpbc: a poweron')
{
	echo "start $(date -Is) label=$LABEL kernel $(uname -r) run=${RUN_S}s"
	echo "policy: $(/usr/lib/omamobile-vendor/omamobile-modem-sleep-policy check 2>&1)"
	echo "inhibitors: $(systemd-inhibit --list --no-legend --mode=block 2>/dev/null | awk '{print $1}' | tr '\n' ' ')"
	echo "wifi: $(nmcli -t -f TYPE,STATE device 2>/dev/null | grep '^wifi' | tr '\n' ' ')"
	echo "gauge start: $(gauge)"
} > "$out"

declare -A wakes
last=$s0
next=$((t0 + 60))
while [ "$(date +%s)" -lt $((t0 + RUN_S)) ]; do
	now=$(cat /sys/power/suspend_stats/success)
	if [ "$now" -ne "$last" ]; then
		irq=$(cat /sys/power/pm_wakeup_irq 2>/dev/null)
		name=$(awk -v i="$irq" '$1 == i":" {print $NF}' /proc/interrupts)
		wakes[${name:-unknown}]=$(( ${wakes[${name:-unknown}]:-0} + 1 ))
		last=$now
	fi
	if [ "$(date +%s)" -ge "$next" ]; then
		echo "$(date +%T) $(gauge) sleeps=$((now - s0))" >> "$out"
		next=$((next + 60))
	fi
	sleep 1
done

t1=$(date +%s)
cc1=$(rd charge_counter)
{
	echo "gauge end: $(gauge)"
	echo "sleeps entered: $(( $(cat /sys/power/suspend_stats/success) - s0 )), failed or refused: $(( $(cat /sys/power/suspend_stats/fail) - f0 ))"
	echo "wake sources:"; for k in "${!wakes[@]}"; do echo "  $k ${wakes[$k]}"; done
	echo "cp2ap_wakeup interrupts: $(( $(irq_sum cp2ap) - cp0 )), link power-ons: $(( $(journalctl -k -b --no-pager 2>/dev/null | grep -c 'cpbc: a poweron') - po0 ))"
	if [[ $cc0 =~ ^-?[0-9]+$ && $cc1 =~ ^-?[0-9]+$ ]]; then
		echo "charge used: $(( (cc0 - cc1) / 1000 )) mAh in $(( t1 - t0 )) s, mean $(( (cc0 - cc1) * 3600 / (t1 - t0) / 1000 )) mA"
	else
		echo "charge used: the gauge has no charge_counter"
	fi
	echo "done $(date -Is)"
} >> "$out"
