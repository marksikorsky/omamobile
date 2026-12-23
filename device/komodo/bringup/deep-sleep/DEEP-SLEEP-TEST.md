# Komodo: deep SoC sleep with the modem online (runbook D0–D6)

Goal: the phone sleeps in deep SoC sleep (SYS_SLEEP, 25–85 mA in Mark's
#8 runs) instead of s2idle (268 mA measured 12-22), with the S5400 online,
the data session kept, and the modem able to wake it (CP2AP_WAKEUP).

## What changed against Mark's #8 module

Source: Mark's `zuma_sleep.c` and headers from fork branch
`claude/project-thread-e9z32x-backup`,
`upstream-prep/extra/handoff-2026-12-14/ksleep/`. Diff: `zuma-sleep-v2.diff`.

- No build flags any more: `modem=1` (was `cp_trial`, built only with
  `-DKOMODO_CP_TRIAL`).
- More than one sleep per module load. #8 allowed one cycle per load, and
  the plain build always aborted before the firmware (`pm_system_wakeup()`),
  only the `cp2-rtc` build with `rtc_owner` could go in. Now every suspend
  may go into the firmware. An error from a cycle (pins not restored,
  PHONE_ACTIVE lost, clock or rollback failure) stays latched and refuses
  every later deep sleep; status then says `deep: refused (errors latched)`
  and the hook falls back to s2idle.
- `core_test=1` (writable): the old "core test": the whole preparation, then
  an abort right before the firmware.
- Refuses deep sleep while the Wi-Fi port 13120000.pcie is bound: every #8
  deep cycle ran with it unbound (`wifi.sh off`).
- Status: `cp2-core: ... cycles N pins restored M` and `deep: ready|refused`.
- Compiles with W=1 against the K0 #11 tree (7.3.0-rc6) with no warnings;
  the syscore/suspend API it uses is unchanged in that tree.

Not changed: the PMU sequences, the domain cycle, the display save/restore
(`keep_display`), the S5400 pin restore at syscore. These are #8's,
unchanged.

## Results so far (12-22, audit thread)

D0–D4 passed: one real SYS_SLEEP of 30.4 s with the modem online, data ok
after it. Stop: after the deep sleep every ACPM TMU zone (big, mid, little,
gpu) read 10 C for good, so throttling was blind until a reboot. Fixed in
the module (below); D3 and D4 run again before D5. deep-run.sh fixes from
that run are in (false PASS on a double cp2ap line, a refusal before the
module counted as a pass).

Second run (f8ded621, 12-23 00:5x): D3 3/3 with the TMU back each time;
D4 slept 31.1 s, TMU back only after INIT (`reinits 1`: AP_RESUME alone
is not enough), modem and data fine. Then an IRQ storm on IRQ 97, the
bottom amplifier (cs35l41@1, gpa7-2 level high) until the kernel disabled
it ("nobody cared", ~100k IRQs, big core 55 C): the amplifier came back
reset. Fix: the amplifiers' reset lines (gpp6-3 top on PERIC0, gph2-1 bottom
on HSI1) join the pins put back at syscore before the pads are released.
`cp2: ... lost` bit 4 = top reset, bit 5 = bottom reset lost their
register state. deep-run.sh stops on +500 amplifier IRQs in 2 s or a
"nobody cared".

## The TMU across deep sleep

The mainline gs101-acpm-tmu driver has no PM callbacks; Google's gs_tmu_v3
turns each sensor off and sends AP_SUSPEND before every suspend, and sends
AP_RESUME and turns each sensor on after it. The module now does that, only
around a deep sleep, from a device of its own (`zuma-sleep-tmu`):
- no ACPM TMU handle at load = the module refuses to load;
- the TMU not suspended = deep sleep refused;
- after the wake it reads all sensors; if big or gpu reads 10 C or less it
  sends INIT again (as the driver's probe) and turns the sensors on;
- status line `tmu: suspends N resumes N errors N (last E) reinits N, after
  the last wake B M L G C`, and a `zuma-sleep: TMU back, ...` kernel line;
- deep-run.sh stops a run when the TMU has errors or any of the four reads
  10 C or less, and k-therm.sh stays on for every run.

## Pieces

| file | where on the phone |
|---|---|
| `zuma_sleep.ko` (built by `build.sh KDIR` on the Mac) | `/var/lib/k-deep/` |
| `komodo-deep-sleep` (pre/post/why) | `/var/lib/k-deep/`, later `/usr/local/lib/komodo-deep/` |
| `komodo-deep-sleep.service` (Before=sleep.target) | D6 only |
| `deep-run.sh` (supervised cycles) | `/var/lib/k-deep/` |
| `probe.sh` (read-only facts) | anywhere |

Module parameters (Mark's cp2 set): `modem=1 keep_display=1 pd_cycle=0x7ffcf
s2mpu_nr=13 sleep_hint=6 wakeup_int_en=0x180bf deadman_s=180`. `deadman_s`:
after a resume, restart unless `zuma_sleep/alive` is written within 180 s
(deep-run.sh writes it right after each wake), so a wake with a dead display
or a wedged shell comes back by itself.

## Rules for every step

- Cable OUT for D3 onwards (the hook refuses deep sleep with USB attached;
  #8 too). On the cable nothing changes: s2idle.
- Screen off (`hyprctl dispatch 'hl.dsp.dpms({ action = "disable" })'`) before each run: the display save
  wants the controller idle with one window.
- Run `deep-run.sh` detached: `systemd-run --unit=k-deep /var/lib/k-deep/deep-run.sh ...`.
  Wi-Fi is unbound during each cycle, so SSH drops; it comes back between
  cycles (8 s) and after the run. Read `/var/lib/k-deep/run-*.log`.
- A hang inside the firmware has no software way out: Mark holds Power
  until the phone restarts. That is the only case that needs his hands.
- Nothing persistent is written by D0–D5 (no partitions, no NV, no RPMB).
  Rollback: `rmmod zuma_sleep` or just a reboot.
- After each run, every boot ends in `systemctl reboot` if anything
  looked wrong (modem, display, Wi-Fi).

## D0: facts (read-only)

`bash probe.sh` on the phone, send back the file. Needed:
vermagic + MODVERSIONS (which tree to build against), `mem_sleep` has
`deep`, the display controller's driver (19470000), the Wi-Fi device name,
modem params, `/var/lib/k1214` (the old #8 kit) present or not.
Also from the Mac: the build tree of `7.3.0-rc6-omamobile-komodo-tfp #2`
(`/work/build-tfp-ext`?).

## D1: build

On the Mac: `./build.sh /work/<tfp build tree>`; vermagic must equal the
phone's (`modinfo -F vermagic cpif`). Copy the .ko and the scripts to
`/var/lib/k-deep/`.

## D2: load, nothing sleeps

```
insmod /var/lib/k-deep/zuma_sleep.ko modem=1 keep_display=1 pd_cycle=0x7ffcf \
  s2mpu_nr=13 sleep_hint=6 wakeup_int_en=0x180bf deadman_s=180
cat /sys/kernel/debug/zuma_sleep/status; cat /sys/kernel/debug/zuma_sleep/blocks
/var/lib/k-deep/komodo-deep-sleep why
```
Pass: loads, `firmware buffer found`, `deep: ready`, `why` names only
"not enabled". Fail on load: send dmesg, stop.

## D3: core test x3 (no firmware)

Cable out, screen off, then
`systemd-run --unit=k-deep /var/lib/k-deep/deep-run.sh core 3`.
Each `echo mem` returns an error (the abort is the point); pass = log says
`PASS 3/3`: module ready after each, modem ONLINE, ping over rmnet, and the
screen comes back on with `hl.dsp.dpms({ action = "enable" })` (check it shows a picture).

## D4: one real deep sleep, RTC 30 s

`deep-run.sh rtc 1 30`. Also: the thermal zones stay live after it (k-therm.log
moves, not 10000 flat), and `tmu:` shows `errors 0`; `reinits 1` means
AP_RESUME alone was not enough and INIT brought it back: say so in the result. Pass: dmesg `zuma-sleep: the SoC slept`, modem
ONLINE, data ok, screen fine after dpms enable, Wi-Fi back.
"the SoC stayed up" = firmware refused (not a failure, but no saving): send
the log.

## D5: series 20 x 60 s, and modem wakes

`deep-run.sh rtc 20 60`. Pass 20/20. The log's `cp2ap +N` per cycle and
`wake-up status` show wakes by the modem before the alarm; count them.
Then once with a long alarm (`deep-run.sh rtc 3 600`): any wake before
600 s with `cp2ap +` is a modem wake.

## D6: drain and turning it on

Cable out 10 min, phone locked, the hook installed as a service and the
module loaded at boot:
```
install -D -m755 komodo-deep-sleep /usr/local/lib/komodo-deep/komodo-deep-sleep
install -m644 komodo-deep-sleep.service /etc/systemd/system/
systemctl enable komodo-deep-sleep.service
touch /etc/omamobile/deep-sleep-enable
```
Measure with `modem-sleep-power.sh` (LABEL=deep) and compare to 268 mA.
Off switch: `touch /etc/omamobile/deep-sleep-disable` (s2idle at the next
sleep), or `rm /etc/omamobile/deep-sleep-enable`.

## Known risks (from #8)

- #8 had resume failures: one crash exit (cp1), a display that did not come
  back (cp2-140229). deadman_s restarts the phone after 3 min if the run
  did not confirm the wake.
- The S5400 lost PHONE_ACTIVE in SYS_SLEEP on #8 until the pin restore at
  syscore; if it happens again the module latches and refuses, the modem
  may need `systemctl restart omamobile-komodo-modem-boot` or a reboot.
- Wi-Fi is off during every deep sleep and reconnects after a full wake
  (a few seconds); a dark wake by the modem goes back to sleep in 5 s,
  so while locked only mobile data works.
- The komodo-wifi-sleep hook runs after this unit's pre; with the port
  unbound it must do nothing (check its log in D6).
