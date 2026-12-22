# S2 attempt 2 (2026-12-22 18:25-19:11Z): sleep with the modem up, on the Mac's USB power

tfp #2, omamobile-device-komodo 0.0.13, new Bondio eSIM profile (roaming LTE, data only). Started over USB by the runner (`/var/lib/k-sleep/s2-run.sh`, Wi-Fi off, auto-sleep on, screen off and locked). Boot log: "sleep with the modem up allowed by the sleep policy (attended test): no inhibitor this boot"; ping over rmnet0 3/3 before the start.

| | |
| --- | --- |
| suspends | 44 by suspend_stats (50 entry/exit pairs in the kernel log), 6 refused |
| time asleep | **1973 s** of the 45 min (most sleeps 56-57 s, longest 57 s) |
| wakes | 29 on irq 60 (the PMIC's RTC alarm), 12 on 5-0025 (the USB-C port controller: the Mac's cable), 3 cp2ap_wakeup (the modem) |
| RTC wakes as the script counts them | 1 of 10, so it ran to its 45 min deadline (see below) |
| checks | **46 of 46 `ping=3 received`** over rmnet0 |
| bearer | up and rmnet0 present at every check, no drop, rx 141 / tx 168 packets, 0 dropped |
| link | 135 link-ups, 132 power-ons (cpbc), cpif aborts 0 |
| early refusals ("sleep refused before the freeze: link up") | 6, noirq refusals 0 |
| D0 failures | 0 |
| UFS error handler | 0 |
| inhibitor | taken back at the end (the log line says 0 because it counted before the new unit registered; `systemd-inhibit` showed it held a moment later), enable file removed |

**Script miscount:** 28 of the 29 irq-60 wakes are logged "pmic, before the alarm, alarm due -60 s ago": after the resume, the loop re-armed the alarm (now >= alarm) before it saw `suspend_stats/success` change, so the wake was compared with the new alarm. The 56-57 s sleeps and the 64 s spacing show they are the RTC alarm. Fix: read the counter before re-arming, or compare with the alarm that was armed before the sleep.

**Runner:** its 40 min limit was under the script's 45, so it put Wi-Fi back on and auto-sleep off at 19:05:41Z, 4.5 min before the script ended. No harm (all suspends counted were before that).

End: `systemctl reboot`. After it: modem inhibitor held, no enable file, fp bridge with one storageproxyd, CP ONLINE, roaming LTE-CA, ping over rmnet 3/3, 4 video nodes, GPU, AoC, idle-power, Wi-Fi, sitd and sit-data active, no failed units. USB power on, battery 100 %.

Files: modem-sleep-capture.log, k-s2-runner.log, kernel-series.txt (kernel log 15:25-16:12 -03), policy.txt. Addresses redacted.
