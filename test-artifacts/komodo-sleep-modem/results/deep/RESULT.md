# DEEP D0–D4 (2026-12-22, 23:48–23:59Z): one real SYS_SLEEP with the modem online; ACPM TMU reads 10 °C after it

Kit: fork branch claude/komodo-deep-sleep, device/komodo/bringup/deep-sleep. Kernel tfp #2. Cable out, battery 79→77 %, all thermal zones logged every 3 s by k-therm.sh (auto-stop at battery 40 / SoC 55 / LN8411 80 °C; it never fired). Normal sleep blocked by an inhibitor during D2–D4 (deep-run's `echo mem` bypasses it).

- **D0** (D0.txt): mem_sleep `[s2idle] deep`, 19470000 → gs-decon, Wi-Fi 13120000.pcie on gs201-pcie, modem ONLINE, MODVERSIONS off. Build tree /work/build-tfp-ext.
- **D1**: `build.sh` fails at modpost (the ext tree has no Module.symvers); the same command with `KBUILD_MODPOST_WARN=1` builds; vermagic equals cpif's.
- **D2**: insmod with the runbook parameters: rc 0, `firmware buffer found`, `deep: ready`, `why` = not enabled.
- **D3** core ×3: PASS 3/3 (second run). Each cycle: EBUSY abort as designed, blocks 0x7ffcf down and up, 40 gates handed back, 13 S2MPUs, 0 SMC refusals, 0 timeouts, `deep: ready`, modem ONLINE, ping ok. Display after `dpms enable`: dpmsStatus true, DECON/DSIM restored (compositor screenshot = lock screen; the panel itself not seen remotely).
- **D4** rtc 1 30: **the SoC slept** 30.4 s (`SoC down count 0 -> 1`, memory 0 -> 0, wake-up status 0x0 0x40000 = RTC), TOP_OUT 0x8573 at the wake, `pins restored 4`, cp2 `lost 0xf`, `deep: ready` after it, modem ONLINE, data ok, Wi-Fi back. First D4 try: `echo mem` EBUSY from **cpif in suspend_noirq** (-16), module never reached.

## Stop: CPU/GPU temperatures dead after the deep sleep

From the first sample after the wake every gs101-acpm-tmu zone (big, mid, little, gpu) read exactly **10000** (10 °C) and stayed there (k-therm.log, 20:56:10 on); the battery and LN8411 zones were fine. The TMU is read through ACPM, so most likely ACPM's TMU is never told about the resume (Google's driver sends a TMU resume/init IPC); thermal throttling is blind until a reboot. I unloaded the module and rebooted: zones read 41–42 °C again, health ok (fp, CP ONLINE, rmnet ping 3/3, 4 cameras, AoC, Wi-Fi). **D5/D6 must not run until the module re-inits the ACPM TMU on resume** (or the TMU driver is resumed).

## deep-run.sh bugs (fixed here, deep-run-fixes.diff)

1. `awk '/cp2ap/ …'` matches two lines (cp2ap_wakeup and mif_cp2ap_msg) and prints two numbers; `$((cp2b - cp2))` then fails, bash leaves the loop and prints **a false `PASS 3/3` after one unchecked cycle**. Fix: `/cp2ap_wakeup/ … END {print s+0}`.
2. A sleep refused before the module (the cpif noirq EBUSY above) was logged as a passed cycle (another false PASS). Fix: compare the module's `suspends` count before and after; a refusal logs `last_failed_dev/step/errno` and the cycle is retried (at most 6 refusals).
3. Runbook: `hyprctl dispatch dpms off` no longer works (Hyprland Lua config); use `hyprctl dispatch 'hl.dsp.dpms({ action = "disable" })'`.

Also seen: after this boot `systemd-suspend.service` is `failed` once (S4 enabled, before any test); to look into separately.
