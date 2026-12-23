<!-- SPDX-License-Identifier: MIT -->
# Pixel 9 Pro XL (komodo): sleep with the modem up

Status (2026-12-22 evening): **S0-S3 run; S2 passed, S3 saves about 28 %,
one silent reset in the first sleep of a run.** The package still keeps the
modem's sleep inhibitor by default; S4 is the owner's.

## Why the phone doesn't sleep with the modem up today

`omamobile-komodo-modem-up` came from the 10a's start script, which came from
the 9a's. It takes a sleep inhibitor (`omamobile-komodo-modem-nosleep`)
before any driver loads and keeps it until the reboot, unconditionally.
Nobody tried sleep with the modem up on komodo: the rule is the 9a's
("one never woke", 2026-10-27), from before the link's sleep fixes.

The 7 Pro sleeps with the modem up since 2026-11-15 through
`omamobile-modem-sleep-policy` (AGENTS.md, "Suspend and modem"; cheetah
SUSPEND-PLAN M6-D). Komodo's kernel already has what that needed:

- `pcie-gs201-cp` with `sleep_guard` on zumapro: a sleep is refused in a
  PM_SUSPEND_PREPARE notifier while the link is up or the PHY is out of
  isolation (`sleep refused before the freeze`), and the root port and modem
  are kept out of the PCI core's system sleep (the 9a's `Can't set D0`).
- CPIF's `suspend_cp()` refuses while the CP holds CP2AP_WAKEUP (gpa5-1), and
  for the S5400 while the CP isn't ONLINE; CP2AP_WAKEUP is a wake interrupt
  (`enable_irq_wake`), and gpa5 has its SPIs in komodo's device tree.
- `follow_screen = yes`: with the panel off the modem stops its signal
  reports (47 a minute, each a link power-on, 2026-12-14).

## What changes (omamobile-device-komodo 0.0.13)

- `omamobile-komodo-modem-up` asks the sleep policy before taking the
  inhibitor. A yes needs the device's word, the owner's file, no opt-out and
  the kernel's early refusal (the policy reads the link module's file).
- The package ships `/usr/lib/omamobile-modem/suspend-runbook`, the attended
  runbook's marker, not `suspend-verified`. Alone it changes nothing: the
  phone sleeps with the modem up only in a boot started with
  `/etc/omamobile/modem-suspend-enable` present.
- Off again: `rm /etc/omamobile/modem-suspend-enable` (or create
  `/etc/omamobile/modem-suspend-disable`), then `systemctl reboot`.

## Known risks

1. The S5400 powers its link down when idle and up again on demand. With the
   phone asleep each wake costs a link power-on; komodo hung about once in a
   thousand power-ons before `elbi_order=2` (about 4500 passed after it, all
   awake). A hang in a sleep is possible: the cluster watchdog (20 s, systemd)
   is stopped in suspend, so a hard hang needs the buttons.
2. The network drops the internet bearer every few minutes while the phone
   sleeps (7 Pro: nine drops in 45 minutes). sitd sets it up again; data is
   gone for up to a minute and a push can be late.
3. Downloads: nothing keeps the phone awake for a download. While data flows
   the link is up and the kernel refuses each sleep (7 Pro: 10 of 10 refused
   with a 1 s ping, no packet lost); in a pause the phone sleeps and the
   download's program is frozen until the next wake. Long downloads: the
   "Stay awake" tile.
4. Wi-Fi can't wake the phone on any Omamobile device (no WL_HOST_WAKE
   consumer, no WoWLAN in the firmware): pushes over Wi-Fi wait for the next
   wake. Only mobile data wakes it.

## Runbook

Each step: the command, Expect, Stop, Rollback, risk. The phone stays on
slot B; nothing here writes a boot image, NV or `persist`. The owner
(2026-12-21) wants no yes asked for ordinary steps such as these reboots:
tell him only when his hands are needed (the cable out for S3, leave the
phone alone during a series, a button after a hang).

### S0. Read only (any time, risk none)

```sh
uname -r; cat /sys/power/mem_sleep; cat /proc/cmdline | tr ' ' '\n' | grep -E 'wdt|mem_sleep'
pacman -Q omamobile-device-komodo omamobile-modem omamobile-modem-sit
systemd-inhibit --list --no-legend --mode=block
/usr/lib/omamobile-vendor/omamobile-modem-sleep-policy check; echo rc=$?
m=$(modinfo -n pcie_gs201_cp); zstdcat -f "$m" | grep -a -c -e 'sleep refused before the freeze' -e gs201_pcie_cp_pm_notify   # the module is .ko.zst
cat /sys/module/cpif/parameters/keep_link_up /sys/module/pcie_gs201_cp/parameters/elbi_order
cat /sys/module/s3c2410_wdt/parameters/keep_in_suspend 2>/dev/null
grep -E 'cp2ap|gs201-pcie-cp' /proc/interrupts
ls /sys/class/rtc/rtc0/wakealarm
journalctl -k -b | grep -c 'cpbc: a poweron'
```

Expect: `s2idle` selected; the module count above 0; `keep_link_up` 0,
`elbi_order` 2; `keep_in_suspend` N or absent (Y resets the phone in any
sleep over about 87 s); the policy says no (no runbook marker yet).
Stop: the module count is 0 (the kernel has no early refusal: don't go on),
or `keep_in_suspend` is Y.

### S1. Install 0.0.13 (risk low, no reboot)

`tools/phone-install-package packages/omamobile-device-komodo`.
Expect: `/usr/lib/omamobile-modem/suspend-runbook` exists; the policy still
says no ("ignored" only once the owner's file exists). Nothing changes in
this boot. Rollback: install 0.0.12 again (branch claude/project-thread-iyg7qu).

### S2. Attended series on the charger (risk medium; one reboot)

Link to the phone: USB from the Mac, which is also the charger (500 mA
counts as online). The USB link drops while the phone sleeps and returns
when it wakes; the script runs detached, so nothing depends on it. If USB
NCM doesn't come back after the series, turn Wi-Fi on from the phone and
read the log over Wi-Fi.

1. `touch /etc/omamobile/modem-suspend-enable`, Wi-Fi off, NFC polling off,
   then `systemctl reboot` (never `reboot-to`).
2. After the boot: `journalctl -b -u omamobile-komodo-modem-boot | grep -E 'sleep policy|no inhibitor'`,
   `/usr/lib/omamobile-vendor/omamobile-modem-cp state` ONLINE, a ping over
   the rmnet bearer 3/3.
   Stop: the inhibitor is held (the policy said no: read its line).
3. Copy and start `bringup/modem-sleep-capture.sh` detached, then close
   every SSH session, lock the phone, screen off, auto-sleep on:
   `systemd-run --unit=modem-sleep-capture -E WAKES=10 -E SLEEP_S=60 bash /root/modem-sleep-capture.sh`
4. After 15-20 minutes connect over SSH: once the series ends the script
   takes the inhibitor back, so the phone stays awake. Read
   `/var/log/omamobile/modem-sleep-capture.log`. Ask the owner for one short
   press of Power only if SSH doesn't answer.
   Pass: 10 RTC wakes, every check `ping=3 received` (or the first check
   after a bearer drop 0/3 and the next 3/3), `D0 failures: 0`, no UFS
   error-handler line, `inhibitor restored: 1`.
   Stop: a silent phone after the press (wait two minutes, press again,
   then Power held about 30 s: the hang of risk 1, note the time), or the
   script ending on three bad checks, UFS or D0.
5. Optional, incoming data (the push path): before step 3 start a stream on
   the phone, `systemd-run --unit=push-test curl -sN https://ntfy.sh/<random-topic>/json`;
   during the series send `curl -d test https://ntfy.sh/<random-topic>` from
   the Mac a few times. Pass: each message in `journalctl -u push-test`
   within a minute, with a `cp2ap` wake in the log at that time.
6. Optional, a download: `curl -o /dev/null` of a large file over rmnet
   with the screen off. Expect early refusals while it runs, sleeps after.
7. End: `systemctl reboot`. The script already removed the enable file.

### S3. Drain with the modem up (risk low; two boots, cable out: the owner's hands)

Same charge level, Wi-Fi off, screen off and locked, SSH closed, one hour
each, `bringup/modem-sleep-power.sh` detached:

- A: a normal boot (inhibitor held): `LABEL=inhibitor`.
- B: a boot with the enable file: `LABEL=sleep`. `systemctl reboot` after,
  and `rm /etc/omamobile/modem-suspend-enable` unless S4 says keep it.

Read both logs: mean mA, sleeps, wake sources, cp2ap interrupts, link
power-ons. Record the rows in docs/POWER-BASELINES.md style.

### S4. Decision (the owner's)

Keep sleep with the modem up only if S2 passed and B uses clearly less
than A. Then the device package can ship `suspend-verified` (as
device-cheetah 0.1.60) in its own version; otherwise the inhibitor stays
and this plan records why.

## S4 night (2026-12-22/23) and S5: long sleeps

S4 ran one night and failed, not on the modem: CLOCK_MONOTONIC runs
through s2idle on komodo (no idle state is entered through s2idle, so no
`tick_freeze()`; the Pixel 9a's #765), so every sleep longer than 3 min
tripped systemd's service watchdogs at the thaw (247 timeouts). After a
20 min sleep systemd aborted logind and journald; the autologin session
then failed to take tty1 in a loop (48,030 times) until a forced restart.
S2 and S3 missed it: their sleeps were a minute long. Report:
`/mnt/project-files/komodo-sleep-modem/results/night-1223/NIGHT.md`.

Fix: omamobile-device-komodo 0.0.14 installs
`/usr/lib/systemd/system/service.d/10-omamobile-komodo-sleep-watchdog.conf`
(`WatchdogSec=0` for every system service, the 9a's drop-in). It works only
from the next boot: a running service keeps its watchdog.

S5, before modem sleep goes back on:
1. Install 0.0.14, `systemctl reboot`. Check
   `systemctl show -p WatchdogUSec systemd-logind systemd-journald` reads 0.
2. Create `/etc/omamobile/modem-suspend-enable`, `systemctl reboot`, check
   "no inhibitor this boot". Cable out, screen off, k-therm on, then
   `systemd-run --unit=k-long /path/long-sleep-test.sh 5 10 20`
   (it suspends with `--check-inhibitors=no`, so only with the policy's yes:
   with the modem's inhibitor up it would go round it, which the rules
   forbid). Pass: `PASS: stages 5 10 20 min` in `/var/lib/k-long/run-*.log`.
   It stops on a watchdog timeout, a restarted journald/logind/networkd/
   resolved/sddm, an sddm autologin failure, no tty1 session, the modem
   not ONLINE, dead data or a zone at 55 C.
3. Pass: auto-sleep back on, watch one night; `journalctl -b | grep -c
   'Watchdog timeout'` must stay 0.
4. After any test, reboot with the inhibitor still held:
   `systemd-run --on-active=5 systemctl reboot`, so the phone can't fall
   asleep first and the reboot isn't tied to the SSH session.
Rollback: `rm /etc/omamobile/modem-suspend-enable`, `systemctl reboot`.

## Results

All on one phone, kernel tfp #2, package 0.0.13, data-only eSIM in LTE
roaming, Wi-Fi off. Logs are the attended runs' own (not in the tree).

- **S0 (2026-12-22):** passed. The link module is `.ko.zst`; the policy
  reads it (zstd), the runbook's first grep didn't.
- **S2, 18:25-19:11Z, on the Mac's USB power:** passed. 44 sleeps, 6 early
  refusals (link up), 1973 s asleep; wakes: 29 RTC, 12 the USB-C
  controller (the cable), 3 the modem. Data 46 of 46 checks, no bearer
  drop, `Can't set D0` 0, UFS 0, CPIF aborts 0. The recorder counted the
  RTC wakes wrong (fixed in 3a8bfbea).
- **S3, cable out, auto-sleep on, an hour each:**

  | | A: inhibitor | B: sleep allowed |
  | --- | --- | --- |
  | start | 99 %, 4.412 V | 90 %, 4.309 V |
  | mean current (charge_now) | 372 mA | 268 mA |
  | time asleep | 0 | 4037 of 4353 s (93 %) |
  | wakes | none | 27, all the modem's |
  | cp2ap interrupts / link power-ons | 1844 / 451 | 464 / 119 |
  | D0 / UFS | 0 / 0 | 0 / 0 |

  About 104 mA (28 %) less with sleep. 268 mA asleep is still high: s2idle
  here keeps the cores in WFI with no idle states, so the saving is mostly
  user space and the modem link stopping; the rest is the SoC floor.
- **A silent reset in B's first try:** 7 s after Wi-Fi was turned off,
  brcmfmac logged four query timeouts; the next line was `PM: suspend
  entry (s2idle)` and the boot ended there. The phone restarted by itself
  68 s later (no oops, no pstore). Not seen in S2's 44 sleeps or B's 28.
  Reading (2026-12-22, not proven): the Wi-Fi stall WIFI-SLEEP.md describes.
  A sleep at 17:46:29 was refused at once (the modem's wake line), so
  brcmfmac went to D3 and took its hot resume; from 2 s later every query
  to the chip timed out, as in that incident, and the next sleep, with the
  driver still bound to a chip that no longer answered, never woke. The
  modem's link came up and went down cleanly in between. Turning the radio
  off doesn't unbind brcmfmac. The opt-in hook `bringup/komodo-wifi-sleep`
  (detach the Wi-Fi PCIe host before a sleep, bind it after) avoids that
  path; with sleep on in daily use it belongs on the phone. The gauge has no
  `charge_counter` (modem-sleep-power.sh's "charge used" stays empty).
