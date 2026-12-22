#!/bin/bash
# SPDX-License-Identifier: MIT
# modem-sleep-capture.sh: sleep with the modem up on the Pixel 9 Pro XL
# (komodo), stage S2 of device/komodo/MODEM-SLEEP-TEST.md. The Pixel 7 Pro's
# m6-data-capture.sh (device/cheetah/bringup, MODEM-PLAN M6-D) with komodo's
# modem start: its inhibitor is omamobile-komodo-modem-nosleep, which
# omamobile-komodo-modem-up skips only on omamobile-modem's sleep policy's
# yes (the owner's /etc/omamobile/modem-suspend-enable beside the package's
# runbook marker, created before the boot under test).
#
# Run on the phone as root, attended, on the charger, Wi-Fi off, in a boot
# that ends in `systemctl reboot` (AGENTS.md section 4, "Suspend and modem"),
# started detached (systemd-run) with every SSH session closed: sleepd won't
# sleep under SSH. Auto-sleep (omamobile-sleepd) does the sleeping. This
# script arms an RTC alarm in each awake window and, the moment a wake is
# seen (polled every 0.5 s), takes a sleep inhibitor of its own and holds it
# while it reads, so the next sleep can't cut the check off.
#
# Per wake it records: the wake source and whether the RTC alarm was due
# (a PMIC wake well before the alarm is counted apart), CPIF's state before
# and after a ping over the bearer, the bearer's packet counters, the route,
# the UFS error-handler count, and the modem link's kernel lines since the
# last wake with komodo's counts: the link driver's power-ons (cpbc markers),
# its early and late sleep refusals, CPIF's aborts, and "Can't set D0" (the
# 9a's dead-link state before the early refusal). Besides its log it arms
# the RTC alarm and sends pings.
#
# No identifiers: addresses and gateways are logged only as present or
# absent with their prefix length, routes by device and metric.
#
# Ends after WAKES RTC wakes, three failing wakes in a row, any rise in the
# UFS error-handler count, a "Can't set D0" line, or MAX_S seconds (45
# minutes). On any exit, a signal included, it takes the modem's inhibitor
# again (the start script's own unit) and removes the owner's enable file:
# the phone stops sleeping with the modem up the moment the series ends, and
# the next boot keeps the inhibitor unless the file is created again.
#
#   systemd-run --unit=modem-sleep-capture -E WAKES=10 -E SLEEP_S=60 \
#     bash /root/modem-sleep-capture.sh
#
# IFACE defaults to the rmnet device of a default route.
# Log: /var/log/omamobile/modem-sleep-capture.log (an earlier one is kept as
# .prev).
set -u
WAKES=${WAKES:-10}
SLEEP_S=${SLEEP_S:-60}
MAX_S=${MAX_S:-2700}
ENABLE=/etc/omamobile/modem-suspend-enable
POLICY=/usr/lib/omamobile-vendor/omamobile-modem-sleep-policy
CP_STATE=/usr/lib/omamobile-vendor/omamobile-modem-cp
out=/var/log/omamobile/modem-sleep-capture.log
cpif=/sys/devices/platform/cpif
IFACE=${IFACE:-$(ip route show default 2>/dev/null | grep -oE 'dev rmnet[0-9]+' | head -1 | cut -d' ' -f2)}

inhibit() {	# omamobile-komodo-modem-up's own inhibitor, until the reboot
	systemctl is-active -q omamobile-komodo-modem-nosleep ||
		systemd-run -q --unit=omamobile-komodo-modem-nosleep \
			systemd-inhibit --what=sleep --who=omamobile-komodo-modem \
			--why="suspend with the modem up isn't qualified on the Pixel 9 Pro XL" --mode=block sleep infinity
	rm -f "$ENABLE"
}
die() {
	inhibit
	echo "modem-sleep-capture: $*" >&2; exit 1
}

# Refusals, before anything is armed.
[ "$(id -u)" = 0 ] || die "run as root"
tr -d '\0' < /proc/device-tree/compatible 2>/dev/null | grep -c zumapro-komodo >/dev/null || die "not a Pixel 9 Pro XL (komodo)"
online=0
for s in /sys/class/power_supply/*/online; do [ "$(cat "$s" 2>/dev/null)" = 1 ] && online=1; done
[ "$online" = 1 ] || die "not on the charger: modem tests run on the charger"
systemctl is-active -q omamobile-komodo-modem || die "the modem profile isn't running"
"$CP_STATE" state 2>/dev/null | grep -ci online >/dev/null || die "the CP isn't ONLINE"
[ -n "$IFACE" ] && ip link show "$IFACE" >/dev/null 2>&1 || die "no bearer (rmnet) on a default route: mobile data is not up"
if nmcli -t -f TYPE,STATE device 2>/dev/null | grep -c '^wifi:connected' >/dev/null; then
	die "Wi-Fi is connected: turn it off for the series, so data and pushes use the modem"
fi
if systemd-inhibit --list --no-legend 2>/dev/null | grep -c omamobile-komodo-modem >/dev/null; then
	die "the modem's sleep inhibitor holds: create $ENABLE and reboot first (MODEM-SLEEP-TEST.md S2)"
fi

restore() {
	inhibit
	for _ in $(seq 25); do	# a transient unit's lock shows a moment after its start
		systemd-inhibit --list --no-legend 2>/dev/null | grep -c omamobile-komodo-modem >/dev/null && break
		sleep 0.2
	done
	echo "inhibitor restored: $(systemd-inhibit --list --no-legend 2>/dev/null | grep -c omamobile-komodo-modem), enable file $([ -e "$ENABLE" ] && echo kept || echo removed) $(date -Is)" >> "$out"
}
trap restore EXIT
trap 'exit 1' INT TERM HUP

mkdir -p "$(dirname "$out")"
[ -e "$out" ] && mv -f "$out" "$out.prev"

ufs_count() { dmesg | grep -c ufshcd_err_handler; }
d0_count() { dmesg | grep -c "Can't set D0"; }

addr_shape() {	# presence and prefix length only, never the address
	ip -o addr show "$IFACE" | awk '{split($4, a, "/"); print $3 "/" a[2]}' | tr '\n' ' '
}

snap() {	# $1: label
	echo "--- $1 $(date -Is)"
	echo "suspend_stats success=$(cat /sys/power/suspend_stats/success) fail=$(cat /sys/power/suspend_stats/fail) ufs=$(ufs_count) d0=$(d0_count)"
	echo "[legacy_queues]"; cat $cpif/legacy_queues 2>&1
	echo "[pktproc dl]"; grep -E 'Queue|fore/rear|pass|fail' $cpif/pktproc/status 2>&1
	echo "[pktproc ul]"; grep -E 'Queue|fore/rear|pass|fail|total' $cpif/pktproc_ul/status 2>&1
	echo "[irqs]"; grep -E 'mif_|cp2ap|gs201-pcie-cp|pcie-cp|DW-PCI-MSI' /proc/interrupts |
		awk '{s=0; for (i = 2; i <= 9; i++) s += $i; print $1, s, $NF}'
	echo "[$IFACE] $(ip -s -o link show "$IFACE" | grep -oE 'state [A-Z]+') addr: $(addr_shape)"
	ip -s link show "$IFACE" | awk '/RX:/ {getline; print "rx packets", $2} /TX:/ {getline; print "tx packets", $2, "dropped", $4}'
	echo "[route] defaults: $(ip route show default | awk '{for (i = 1; i <= NF; i++) if ($i == "dev" || $i == "metric") printf "%s %s ", $i, $(i+1); printf "; "}')"
	echo "route for 1.1.1.1 oif $IFACE: $(ip route get 1.1.1.1 oif "$IFACE" 2>&1 | grep -oE 'dev [^ ]+|unreachable|No route[^,]*' | head -1)"
	echo "[modem] $(omamobile-sit status 2>&1 | grep -oE 'data bearer: [a-z]+|network: [a-z]+' | tr '\n' ' ')"
}

check() {
	p=$(ping -c3 -W2 -I "$IFACE" 1.1.1.1 2>&1 | grep -oE '[0-9]+ received')
	echo "check ping=${p:-none}"
}

kernel_since() {	# $1: seconds since the epoch
	k=/run/msc-kmsg.$$
	journalctl -k --no-pager -o short-precise --since "@$1" 2>/dev/null > "$k"
	grep -E 'cpif|pcie-cp|sleep refused|abort suspend|Can.t set D0' "$k" |
		grep -vE 'secure ATU|DBI ID|MSI re-armed|kerneltime|PHY isolated|link up: Gen|cpbc:' |
		sed -E 's/^[A-Za-z]+ [0-9]+ //; s/ [^ ]+ kernel: / /' | tail -40
	echo "link-ups: $(grep -cE 'link up: Gen' "$k")  power-ons(cpbc): $(grep -c 'cpbc: a poweron' "$k")  early refusals: $(grep -c 'sleep refused before the freeze' "$k")  noirq refusals: $(grep -c 'sleep refused: ' "$k")  cpif aborts: $(grep -c 'abort suspend' "$k")  D0 failures: $(grep -c "Can't set D0" "$k")"
	rm -f "$k"
}

ufs0=$(ufs_count)
d00=$(d0_count)
{
	echo "start $(date -Is) kernel $(uname -r) wakes=$WAKES sleep=${SLEEP_S}s max=${MAX_S}s iface=$IFACE ufs=$ufs0 d0=$d00"
	echo "policy: $("$POLICY" check 2>&1)"
	echo "params: keep_link_up=$(cat /sys/module/cpif/parameters/keep_link_up 2>/dev/null) elbi_order=$(cat /sys/module/pcie_gs201_cp/parameters/elbi_order 2>/dev/null) wdt_keep_in_suspend=$(cat /sys/module/s3c2410_wdt/parameters/keep_in_suspend 2>/dev/null) mem_sleep=$(cat /sys/power/mem_sleep)"
	snap baseline
	check
	snap "baseline after ping"
} > "$out" 2>&1

start=$(cat /sys/power/suspend_stats/success)
last=$start
mark=$(date +%s)
alarm=0
prev_alarm=0	# the alarm before a re-arm: a wake on it can be seen after the re-arm
rtc_wakes=0
early=0
bad=0
deadline=$(( $(date +%s) + MAX_S ))
while :; do
	now=$(cat /sys/power/suspend_stats/success)
	if [ "$now" -ne "$last" ]; then
		systemd-inhibit --what=sleep --who=modem-sleep-capture --why="data check after a wake" \
			--mode=block sleep 120 &
		hold=$!
		t=$(date +%s)
		irq=$(cat /sys/power/pm_wakeup_irq 2>/dev/null)
		name=$(awk -v i="$irq" '$1 == i":" {print $NF}' /proc/interrupts)
		case $name in
		*pmic*|*rtc*)
			# the current alarm, or the one just replaced: the loop can see
			# the alarm's time pass before suspend_stats counts its wake
			if { [ "$alarm" -gt 0 ] && [ "$t" -ge $((alarm - 3)) ]; } ||
			   { [ "$prev_alarm" -gt 0 ] && [ "$t" -ge $((prev_alarm - 3)) ] && [ "$t" -le $((prev_alarm + 30)) ]; }; then
				rtc_wakes=$((rtc_wakes + 1)); kind="rtc"
			else
				early=$((early + 1)); kind="pmic, before the alarm"
			fi ;;
		*) kind=${name:-unknown} ;;
		esac
		{
			snap "wake $((now - start)) ($kind, irq $irq, alarm due $((alarm > 0 ? t - alarm : 0)) s ago)"
			echo "[kernel since last wake]"; kernel_since "$mark"
			check
			snap "after the ping"
		} >> "$out" 2>&1
		kill "$hold" 2>/dev/null; wait "$hold" 2>/dev/null
		case $(grep '^check ' "$out" | tail -1) in *"ping=3 received"*) bad=0 ;; *) bad=$((bad + 1)) ;; esac
		mark=$t
		last=$now
		alarm=0
		prev_alarm=0
		u=$(ufs_count)
		[ "$u" -gt "$ufs0" ] && { echo "end: the UFS error handler ran ($ufs0 -> $u)" >> "$out"; break; }
		[ "$(d0_count)" -gt "$d00" ] && { echo "end: CPIF lost the CP (Can't set D0): reboot" >> "$out"; break; }
	fi
	[ "$rtc_wakes" -ge "$WAKES" ] && { echo "end: $WAKES RTC wakes ($early early PMIC wakes)" >> "$out"; break; }
	[ "$bad" -ge 3 ] && { echo "end: three failing wakes in a row" >> "$out"; break; }
	[ "$(date +%s)" -ge "$deadline" ] && { echo "end: deadline" >> "$out"; break; }
	# arm one when none is set, and again when the last went off while awake
	# (5 s past it, so a wake on it has time to show in suspend_stats first)
	if [ "$alarm" -eq 0 ] || [ "$(date +%s)" -ge $((alarm + 5)) ]; then
		[ "$alarm" -gt 0 ] && prev_alarm=$alarm
		rtcwake -m no -s "$SLEEP_S" >/dev/null 2>&1 && alarm=$(( $(date +%s) + SLEEP_S ))
	fi
	sleep 0.5
done

# The inhibitor comes back first (the trap), then the awake read.
restore
trap - EXIT
{
	echo "--- awake, 60 s after the end, the modem's inhibitor holding"
	sleep 60
	snap "awake end"
	check
	echo "summary: sleeps $(( $(cat /sys/power/suspend_stats/success) - start )), refused $(cat /sys/power/suspend_stats/fail) in all, failing checks $(grep -c '^check ping=[0-2] received\|^check ping=none' "$out")"
	echo "done $(date -Is)"
} >> "$out" 2>&1
