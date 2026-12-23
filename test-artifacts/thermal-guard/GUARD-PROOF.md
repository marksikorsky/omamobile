# k-guard: one thermal guard for every test load on komodo (2026-12-23)

## Why the earlier stops failed
- 2026-12-22 (PPS prep): I drained the battery with a 6-core busy loop and force-discharge while my monitor was not running, and the one I had looked at the battery and the LN8411 die only, not the SoC. Battery 44.5 °C, SoC 58 °C.
- 2026-12-23 run 1 (camera): k-therm saw the heat (STOP from 20:21:04Z) but its stop list named only the deep-sleep/PPS units; the camera run went on to 80-81 °C. Run 2: a one-sample 86 °C on big during a Night merge; `systemctl stop k-deep pps-mon "k-omacam*"` named units that did not exist and stopped nothing; the step runner went on.
- 2026-12-23 20:53Z, first k-guard version: at the limit it did `systemctl kill SIGKILL k-guard.slice` (did not reach the process) then a blocking `systemctl stop k-guard.slice`. omacam was 1.5 s into its start: the stop landed at the moment its first stream was switched on (`gs201-csis 1c040000.csis: LoCH 0 on` 5 ms after "Stopping"). The process never left the kernel, the guard's loop sat in `systemctl stop`, systemd killed the guard on its watchdog, and ~2 s later the SoC watchdog reset the phone (bootreason `watchdog, apc, early`, pstore empty). Journal and kernel lines: omacam-kill-hang.txt (no /proc/<pid>/stack was taken). That looks like a camera driver bug: a task killed while CSIS starts a stream does not come out.

## The guard (k-guard, k-guard.service)
- systemd service, Type=notify, WatchdogSec=10, Restart=always; reads every thermal zone every 2 s (big/mid/little/gpu, battery, LN8411 die when present) into /run/k-guard/state and the log /var/log/omamobile/k-guard.log. Not tied to the Mac or SSH.
- Tests start only through `k-guard run NAME [--soc C] [--bat C] -- CMD`: a transient unit k-test-NAME in k-guard.slice with BindsTo=k-guard.service (guard stops or dies → test stops), TimeoutStopSec=6. It refuses to start without a running guard or with readings older than 10 s.
- Limits: defaults SoC/GPU 55 °C, battery 40 °C; camera profile given explicitly (70 / 39.5); caps 75 / 41 that no parameter can exceed. A test unit with no limits file gets the defaults.
- Invalid readings kill too: a SoC zone unreadable or ≤ 10 °C, no battery reading, all SoC zones identical and unchanged for 60 s, or the test flag /run/k-guard/fake-stale.
- The stop runs in its own process (the reading loop never waits): SIGTERM to every process of each test unit (a camera app closes its streams), 5 s, SIGKILL to what is left, `systemctl stop --no-block`, LN8411 to inhibit-charge if loaded, every systemctl call under `timeout 3`; reason and values logged.
- The old k-therm.sh and pps-mon.sh are moved to /var/lib/k-old-monitors and no longer used.

## Proof on the phone (proof-outputs.txt), no heating above the starting level
- (c) guard stopped with a test running: test unit inactive within 1 s (BindsTo).
- (d) stale readings (test flag), limits 75/41 so only staleness can trigger: `KILL: invalid readings: readings stale (test flag)` 1 s after the flag, unit gone.
- omacam SIGTERM in a steady preview (stream open ~14 s): process gone within 1 s, unit inactive within 2 s, no kernel messages.
- (a) omacam in steady preview (`stream started`), SoC limit lowered to 48 °C at 50 °C: `KILL: SoC 49000 >= 48000`, omacam gone at t+1 s, unit inactive at t+3 s, only wireplumber holds /dev/video*, load 0.6.
- (b) the same with the battery limit (35.3 °C at 35.6 °C): `KILL: battery 35600 >= 35300`, omacam gone at t+1 s; this run had opened the cameras again after (a), so they were free.
- Also seen: a one-sample big spike of 57 °C at idle killed a sleep test under the default 55 °C limit; the guard acts on a single reading, by design.

## Kernel throttling (throttle.txt)
No cooling-device statistics in this kernel (CONFIG_THERMAL_STATISTICS off) and the reboot cleared R2's state. With emul_temp: big at 82 °C → cooling_device2 state 1, policy7 max 2687 → 2499 MHz; GPU at 86 °C → state 1, max 723 → 649 MHz; both back at once at 0. The DT gives every zone polling-delay 1000 ms and polling-delay-passive 250 ms (thermal-zones-live.dts; this kernel has no polling_delay files in sysfs). With an emulated temperature that does not change, step_wise sees a stable trend and stays at state 1, so this test shows the first step (7-10 %) only, not how far it goes when the real temperature keeps rising. Trip points: CPU passive 80/95 °C, GPU passive 85 °C, critical 105 °C.

## Kernel source and DT (thermal-sysfs.txt, thermal-zones-live.dts)
- Kernel source: marksikorsky/linux-omamobile branch claude/project-thread-m7ssim, commit 51e36fe00 = komodo-f2 75ccbd795 plus the working-tree changes, with the phone's /proc/config.gz as komodo-tfp2.config.
- The thermal-zones node of the running DTB matches the one compiled from that tree's zumapro-komodo.dts. The running DTB as a whole is not from that tree: it also has fingerprint, battery and NFC nodes from the board PR branches.

## SoC hold rule (`--soc-hold N`, added 2026-12-23 21:48Z)
Short single-reading spikes on big (71 °C in R3 (b), 86 °C in R2) stopped every 2× camera step at a 70 °C limit. With `--soc-hold 2` the SoC limit needs two readings in a row at or above it (readings every 2 s); without the flag nothing changes (hold 1). The 75 °C cap always acts on one reading; the battery limit acts on one reading as before. Proof with emul_temp on big-thermal and empty sleep tests, no load (hold-proof.sh, hold-proof-output.txt):
- (e) limit 70, hold 2, one reading at 71 then back: guard logged over=1, then over=0; the test stayed active.
- (f) the same, two readings at 71: over=1, over=2, `KILL: SoC 71000 >= 70000, 2 reading(s) in a row`; test gone at once.
- (g) limit 70, hold 2, one reading at 75: `KILL: SoC 75000 >= cap 75000 (one reading)` on that reading; test gone.
- Afterwards big back at 44 °C, every cooling device at 0.

## Burst cap for capture tests (`--burst-cap C`, added 2026-12-23 22:48Z)
Processing a still (1× included) lifts big from about 54 to 78 °C for one reading, and it falls back to about 51 within 2-4 s. The 75 °C one-reading cap stopped every photo. With `--burst-cap C` (75 to 85, only together with `--soc-hold 2` or more) the one-reading stop is at C instead of 75. The SoC limit (at most 75) still needs `hold` readings in a row, and the battery limits do not change. Without the flag nothing changes. Proof with emul_temp on big-thermal and empty sleep tests (burst-proof.sh, burst-proof-output.txt):
- (h) `--soc 70 --soc-hold 2 --burst-cap 85`, one reading at 80: over=1, then over=0; the test stayed active.
- (i) the same, two readings at 71: over=2, `KILL: SoC 71000 >= 70000, 2 reading(s) in a row`.
- (j) the same, one reading at 85: `KILL: SoC 85000 >= cap 85000 (one reading)`.
- (k) without the flag, one reading at 75: `KILL: SoC 75000 >= cap 75000 (one reading)`.
- (l) `--burst-cap 90` and `--burst-cap 85` without a hold are refused (rc 64).
