# Night 2026-12-22/23: the phone "would not turn on" — sddm autologin loop after systemd watchdogs fired on a resume

## What happened (boot 74e788c3, 2026-12-22 23:57Z → 2026-12-23 19:49Z)

1. **My reboot never ran.** At 00:38:50Z I released my sleep inhibitor and ran `(sleep 2; systemctl reboot) &` over SSH. sleepd suspended the phone at 00:38:51Z (s2idle, S4 on), and the backgrounded reboot died with the SSH session scope. So the phone did not reboot; it slept (zuma_sleep had been unloaded).
2. **Every long s2idle trips the systemd service watchdogs (limit 3 min).** 247 "Watchdog timeout" lines in that boot (b-1-watchdog-timeouts.txt): journald, logind, nsresourced, networkd, resolved, homed, at the resume after each sleep longer than ~3 min (the first one already at 00:35:31Z after the 18.5 min sleep). So the watchdog clock (CLOCK_MONOTONIC) keeps running across s2idle on this kernel and the frozen services look hung on the wake.
3. **At the 00:59:11Z resume (after a 20 min sleep) systemd killed systemd-logind (and journald, nsresourced) with SIGABRT** (b-1-2159-resume.txt). After logind restarted, sddm's autologin session could no longer take /dev/tty1 (`Failed to take control of "/dev/tty1" ("marcus"): Operation not permitted`) and sddm restarted the autologin **in a loop: 48,030 failures, ~46,500 sessions in `last`**, from 00:59Z until Mark's forced restart. sddm grew to 800 MB, CPU load ~5, big core 72 °C when I reached it at 19:47Z. With no compositor the screen never came on, hence "Power does nothing".
4. The phone kept sleeping between the loop's bursts: 85 suspend/resume pairs in that boot, last sleep 19:41–19:47Z (b-1-sleeps.txt). No shutdown, no low-battery, no kernel crash; pstore empty. Battery stayed at 78 % on the Mac's USB.
5. **19:49:05Z: Mark's Power + Volume-up forced restart.** Bootloader reason now `reboot, longkey, pmic_cold`. Slot _b, kernel tfp #2 (`#2 SMP PREEMPT Mon Dec 21 19:18:53`), verity orange as before; no slot change. The "process" Mark saw is the normal boot after a long-key reset. I could not read the image hashes in this pass (partition path); the kernel build string matches tfp #2.

## Is it S4, the Wi-Fi hook or the deep-sleep module?

- Not the deep-sleep module (unloaded at 00:38:50Z, never loaded again) and not the Wi-Fi hook (it detaches/restores fine; no brcmfmac timeouts).
- It is **long s2idle sleeps as such** with systemd's WatchdogSec=3min services; S4 only made the sleeps long (before S4 the inhibitor kept them short). Any long sleep on this kernel can do it again.

## Done now

- `/etc/omamobile/modem-suspend-enable` removed (next boot back to the inhibitor), auto-sleep toggle off; my inhibitor holds sleep in this boot. Hook left installed (it only acts in systemd suspends). zuma_sleep not loaded.
- Health: no failed units, sddm active with one marcus session on tty1, fingerprint (1 storageproxyd), modem ONLINE, rmnet ping 3/3, "no inhibitor this boot" (that is this boot's policy, decided before I removed the file).
- Battery 78 %, charging from the Mac (PD), 38.3 → 38.0 °C; SoC 49 → 45 °C, cooling.

## To fix before turning S4 back on

Either make timekeeping stop in s2idle (find why CLOCK_MONOTONIC runs on across s2idle here) or give the watchdog services room (drop-in `WatchdogSec=0` for logind/journald/resolved/networkd/nsresourced/homed on komodo), and make sddm/logind recover (a logind restart must not leave the autologin looping). Also: run reboots after a test as `systemd-run --on-active=… systemctl reboot` with the inhibitor still held.
