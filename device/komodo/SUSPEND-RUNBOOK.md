<!-- SPDX-License-Identifier: MIT -->
# Pixel 9 Pro XL (komodo) suspend and power runbook

Status (2026-12-16): written, not run. Nothing here has run on a phone in
this form. It gathers the on-phone checks that five open or newly merged
changes still need into one gated order:

| Change | What the phone has to show | Phase |
| --- | --- | --- |
| [omamobile#1466](https://github.com/derekross/omamobile/pull/1466) (merged), [WIRED-POWER](WIRED-POWER.md) W1, W2 | the meter's sign, units, port and gadget state, and a window that an unplug invalidates | 1 |
| [omamobile#1468](https://github.com/derekross/omamobile/pull/1468), its `WIFI-SLEEP.md` step 3 | one real system suspend and resume with the Wi-Fi hook installed | 3 |
| [linux-omamobile#426](https://github.com/derekross/linux-omamobile/pull/426) (AK7375) | idle lenses keep zero supply votes across a sleep and after streaming ([SLEEP-PLAN](SLEEP-PLAN.md) P3) | 4 |
| [linux-omamobile#427](https://github.com/derekross/linux-omamobile/pull/427) (CS40L26) | playback stops before sleep, no stale pulse on wake, playback works after | 5 |
| [linux-omamobile#428](https://github.com/derekross/linux-omamobile/pull/428) (UFS) | cold boot, runtime PM, then one link-off system resume with clean calibration, no storage errors and the same gear and lanes | 6 |

The human runs or approves every step. A step marked **ask** is a reboot, a
push, or something that changes the screen or the feel of the phone: the
agent stops there and asks, and the human answers for that step only
([AGENTS](../../AGENTS.md) section 1). Only slot B's boot images and
`userdata` are written, and the boot images only through
`bin/omamobile push` (or `flash` from slot A in a rollback). No step writes
a register, the storage guard, the bootloader, `devinfo`, `persist`,
`efs*`, `modem*` or `vbmeta`.

Rules that hold throughout:

- **One change per boot.** Each kernel stage adds one pull request to the
  stage before it. Two new things that fail together tell you nothing.
- **Attended.** Every sleep in this runbook runs with the human holding the
  phone or next to it, on the charger with the cable in. No series runs
  unattended; a longer series is a separate decision after phase 7.
- **s2idle only.** Tensor phones have no SoC sleep sequence in Linux; on the
  7 Pro and the 9a `deep` does not wake. [#1468](https://github.com/derekross/omamobile/pull/1468)
  records earlier komodo attempts labelled `deep`, so phase 0 checks the
  state and every sleep here is s2idle.
- **The modem stays out.** Suspend with the modem up is unqualified on
  komodo. Sleeps run only in a boot where the modem's drivers never loaded.
  Never pass its inhibitor (`systemctl suspend -i`, `rtcwake -m`, a write to
  `/sys/power/state`), and never stop the modem unit by hand to get there.
- **Sleeps go through logind** (`systemctl suspend`), so the sleep hooks
  run, with a 60 s RTC alarm. Shorter than 30 s can fire before the sleep
  begins; longer than three minutes can cost systemd services their
  watchdog on Tensor, where the clock runs through s2idle.
- **After every wake, storage first**:
  `dmesg | grep -E "link startup failed|Host init failed|I/O error|ufshcd.*(err|fail)|EXT4-fs error"`.
  A match is a stop. If SSH answers but nothing on disk loads, that is dead
  storage: `echo b > /proc/sysrq-trigger`, then check the ext4 recovery on
  the next boot and record it.
- **A phone that stays dark** after a wake: ask for one short Power press
  and read the journal before calling it hung. If it is hung, wait a minute
  for the reboot watchdog, then ask the human for the buttons. Don't send
  more commands to a phone that has stopped answering.
- **Never commit or paste identifiers** from the logs this produces: MAC and
  Bluetooth addresses, serials, IMEIs, SSIDs. Use placeholders.

Each step gives Run, Expect/Pass, Stop, Rollback and Risk. "Phone" commands
run as root over `tools/phone-ssh` unless noted. Copy the helpers to the
phone's `/run` (gone at reboot) once per boot from the laptop's checkout:
`for f in device/komodo/bringup/lens-idle.py device/komodo/bringup/wired-power.py tools/ff-rumble; do tools/phone-ssh "cat > /run/${f##*/}" < $f; done`.

## Phase 0. Preflight (read only)

**0.1 Identity and slot.** Run `tools/phone-smoke` from the laptop, and on
the phone `uname -r`, `cat /proc/cmdline`.
*Pass:* slot b, the storage guard shows only `userdata` and slot B's boot
images writable, no failed units, the kernel release recorded as **K0**.
*Stop:* slot a, a guard row other than ok, an oops.
*Risk:* none.

**0.2 Backups.** On the laptop: `tools/nv-backup --check DIR` against the
off-repo backup. Confirm the owner has a copy of anything on `userdata`
they can't lose; phase 6 touches the storage path.
*Pass:* all checksums match, the owner confirms the data copy.
*Stop:* no backup, a mismatch (take a fresh read-only backup first if the
phone booted stock since the last one).
*Risk:* none.

**0.3 Keep K0's images.** Note the build directory that produced K0 (its
`images/` is the rollback for phase 4). If K0 was not built locally, build
it again from the same sources into its own output directory before
anything else and check `uname -r` would match.
*Pass:* a K0 image set on the laptop.
*Stop:* no way to rebuild K0: decide with the maintainer before phase 4.
*Risk:* none.

**0.4 Sleep facts.** On the phone:

```sh
cat /sys/power/mem_sleep /sys/power/state
grep -h . /etc/systemd/sleep.conf.d/* /usr/lib/systemd/sleep.conf.d/* 2>/dev/null
ls /sys/class/rtc/rtc0/wakealarm
U=$(find /sys/devices/platform -maxdepth 2 -type d -name '*.ufs'); echo "$U"
cat $U/spm_lvl $U/spm_target_link_state $U/rpm_lvl $U/power_info/* 2>/dev/null
ls /sys/devices/system/cpu/cpu0/cpuidle/ 2>/dev/null
ls /usr/lib/systemd/system-sleep/ /etc/systemd/system-sleep/ 2>/dev/null
/usr/lib/omamobile-vendor/omamobile-modem-sleep-policy check; echo "exit $?"
systemd-inhibit --list
[ -d /sys/module/cpif ] && echo "modem driver loaded"
systemctl is-active neard 2>/dev/null
cat /sys/power/suspend_stats/success /sys/power/suspend_stats/fail
```

*Pass, and record:* exactly one UFS host; `spm_lvl` 5 with
`spm_target_link_state` OFF (the path #428 changes; at another level that
path is not exercised and phase 6 says so); the RTC alarm file exists; the
gear and lane count from `power_info`; whether any cpuidle state beyond
WFI exists; every installed sleep hook; whether the modem inhibitor is held.
*Stop:* `mem_sleep` with no `s2idle`; no `wakealarm` (a sleep would end only
on a key); more than one UFS host; a sleep hook nobody can account for; a
deeper cpuidle state with no hook that keeps the cores in WFI for a sleep
(on the 9a, C2 through s2idle's own path gave silent no-wakes): ask the
maintainer before any sleep.
*Note:* a `komodo-wifi-sleep` hook already in `system-sleep/` from earlier
work is a second variable for phase 2: move it to `/run/komodo-wifi-sleep`
(ask) and put it back only in phase 3.
*Note:* `suspend_stats` above zero means this boot already slept; record
how (with the modem up or not) before going on.
*Note:* if `mem_sleep` shows `[deep]`, every sleep below first runs
`echo s2idle > /sys/power/mem_sleep` (lost at reboot, nothing persistent).
*Risk:* none.

**0.5 Log capture.** On the laptop, before any sleep or push:
`tools/phone-ssh 'journalctl -kf -o short-monotonic' > logs/komodo-sleep-$(date +%F).log &`.
Confirm the journal is persistent (`ls /var/log/journal`) and look at
`/sys/fs/pstore` after any reset.
*Risk:* none.

## Phase 1. Wired power meter, #1466 (read only)

The meter is merged. These are [WIRED-POWER](WIRED-POWER.md) W0-W2 as
written there; nothing writes to the phone.

**1.1 W0.** On the laptop, from `device/komodo/bringup`:
`python3 -B test-wired-power.py`. *Pass:* all fixtures pass.

**1.2 W1.** Phone on a known wired source, no wireless pad, screen locked:
`python3 -B /run/wired-power.py`. *Pass:* `online` 1, a `status` of Charging or
Full, a TCPM row or `no-tcpm`, a `udc` state that matches the host's view.
*Stop:* the tool can't find the MAX77779 supplies (the kernel lacks them;
record and skip phase 1).

**1.3 W2.** `python3 -B /run/wired-power.py --measure` with stable charging.
*Pass:* `quality` valid or `battery-only`, a battery power with the sign
expected while charging (positive), a peak temperature under 40 °C.
Then run it again and pull the cable once in the middle. *Pass:* the window
is reported invalid, not as a number.
*Rollback:* none needed. *Risk:* none. Plugging and unplugging is the human's.

Record the source (charger model, cable), screen state, battery level and
the results in WIRED-POWER.md under a dated heading.

## Phase 2. Baseline sleep on K0

This is the reference every later stage is compared against.

**2.1 A boot without the modem. (ask: reboot)** Get a boot in which the
modem's drivers never load. On the komodo development build (2026-12-17)
the modem starts from `omamobile-komodo-modem-boot.service` and the shell
has no Modem switch (`omamobile-modem-switch status` reports
`available:false`), so: `systemctl disable omamobile-komodo-modem-boot.service`,
then `systemctl reboot` (which stops the modem cleanly; never `reboot-to`
with the modem up). Where the switch is offered, use it instead.
*Pass after boot:* `omamobile-modem-sleep-policy check` and
`systemd-inhibit --list` show no `omamobile-modem` block; no
`/sys/module/cpif`; Wi-Fi radio off for this phase (`nmcli radio wifi off`,
so the Wi-Fi stall #1468 describes is not in the baseline); the shell's
auto-sleep off for the session (it puts a screen-off wake back to sleep
after 5 s, which looks like a no-wake from the laptop); NFC polling
stopped if `neard` runs.
*Rollback:* `systemctl enable omamobile-komodo-modem-boot.service` (or the
switch back on) and `systemctl reboot` at the end of the runbook.
*Risk:* low. The phone has no cellular service for these phases: tell the
human.

**2.2 One sleep. (ask: the screen goes dark for a minute)**

```sh
s0=$(cat /sys/power/suspend_stats/success); r0=$(cat /sys/class/rtc/rtc0/since_epoch)
# a sleep inhibitor (the modem's above all) is a stop, never something to pass
systemd-inhibit --list --mode=block | grep -w sleep && exit 1
rtcwake -m no -s 60 && systemctl suspend
# after the wake, from a fresh login:
r1=$(cat /sys/class/rtc/rtc0/since_epoch); echo "slept $((r1 - r0)) s by the RTC"
cat /sys/power/suspend_stats/success /sys/power/suspend_stats/fail /sys/power/pm_wakeup_irq
journalctl -k -b --since=-3min | grep -E 'PM: suspend (entry|exit)|ufs|phy|calib'
```

*Pass:* `PM: suspend entry (s2idle)` and exit in the journal; `success`
up by one and `fail` unchanged; an RTC length near 60 s; a fresh
`tools/phone-ssh --fresh true` works; the display comes back on the Power
key; the storage check is clean; the UFS lines recorded as K0's baseline
(the calibration warning SLEEP-PLAN describes is expected here and is what
phase 6 compares against).
`systemctl --check-inhibitors=yes` is not used: it also refuses whenever
the owner's session is logged in, which on a phone in use is always
(2026-12-17). The block-inhibitor check before the alarm takes its place.
*Stop:* the request refused (read the inhibitor list), no entry line, a
dark phone after 2 minutes, any storage line.
*Rollback:* none. *Risk:* medium: a first sleep on a boot can hang.

**2.3 Two more sleeps** the same way, only if 2.2 passed. Record all three.

## Phase 3. Wi-Fi hook through a real suspend, #1468 step 3

Stage the hook from the pull request's branch as `/run/komodo-wifi-sleep`
(root, 0755). Turn the Wi-Fi radio back on and let it connect.

**3.1 Read only.** `/run/komodo-wifi-sleep check`. *Pass:*
`Komodo Wi-Fi host eligible`. *Stop:* anything else, an existing hook for
this radio, a pending restore.

**3.2 Install for this boot.** Stop if the destination exists, then
`install -m755 /run/komodo-wifi-sleep /usr/lib/systemd/system-sleep/komodo-wifi-sleep`.
*Risk:* low; it only acts in a systemd sleep.

**3.3 One sleep with Wi-Fi up. (ask: screen dark, Wi-Fi drops for the sleep)**
Run 2.2. *Pass, in addition:* both hook messages in the journal (`Komodo Wi-Fi
host detached` before the sleep, `Komodo Wi-Fi host restored` after); no pending
directory under `/run` afterwards; within about 15 s NetworkManager
reconnects; a fresh scan lists access points and
`curl -4 --interface wlp1s0 --max-time 10 -sS -o /dev/null -w '%{http_code}\n' https://example.org/`
prints 200; `dmesg` shows no brcmfmac query timeouts or ring reservation
failures after the wake.
*Stop:* a pending restore that stays, a bind failure, timeouts.
*Rollback:* while awake, `/run/komodo-wifi-sleep post suspend`; once the
host is back, remove only `/usr/lib/systemd/system-sleep/komodo-wifi-sleep`.
*Risk:* medium (connectivity).

**3.4** Two more sleeps the same way. Then remove the hook for phases 4 to
6 so it is not a second variable; put it back only if the human wants it
during later stages, and record which sleeps had it.

Copy the results into the pull request's step 3 checkbox and WIFI-SLEEP.md.

## Building the stage kernels (laptop only)

Each stage is the kernel K0 was built from, plus one pull request:

| Stage | Adds | Output directory |
| --- | --- | --- |
| K1 | linux-omamobile#426 (`omamobile-ak7375-sleep`) | `out-komodo-k1` |
| K2 | K1 + #427 (`omamobile-cs40l26-suspend`) | `out-komodo-k2` |
| K3 | K2 + #428 (`omamobile-komodo-ufs-reset`) | `out-komodo-k3` |

Cherry-pick into a worktree per stage and build with explicit paths, from a
tree that has the komodo descriptor (#914), for example
`DEVICE=komodo KERNEL_DIR=~/omamobile-kernel/wt-komodo-k1 KERNEL_OUT=~/omamobile-kernel/out-komodo-k1 bin/omamobile kernel`,
then `modules` and `images`. Run `tools/kernel-pr-check --build` on each
pull request's branch. Keep every stage's `images/`: each is the rollback
for the next.

If a pull request does not apply on K0's sources, stop and record that;
don't resolve a conflict in the test tree by hand.

## Pushing a stage (used by phases 4 to 6)

**P.1 (ask: push and reboot into slot B).** With the modem off this boot
(phase 2.1) nothing needs stopping; otherwise `systemctl stop
omamobile-modem` first. Then
`DEVICE=komodo KERNEL_OUT=~/omamobile-kernel/out-komodo-kN bin/omamobile push`.
*Pass:* the push verifies every image by sha256, the phone comes back on
slot b with the new `uname -r`, `tools/phone-smoke` as in 0.1, modules
loaded (GPU, Wi-Fi, touch, cameras).
*Stop:* the phone does not come back within 3 minutes; a slot a boot; a
missing driver.
*Rollback:* push the previous stage's images the same way (ask). If slot B
does not start and the phone falls back to stock on slot A,
`bin/omamobile flash --from-slot-a` with the previous stage's images
(ask), then take a fresh read-only NV backup: stock writes the radio
partitions.
*Risk:* medium.

After each push, repeat 0.4 and 2.1's checks (the modem setting persists;
auto-sleep and NFC may need setting again).

## Phase 4. Idle lenses, K1 (#426)

**4.1** Push K1 (P.1). Cameras closed, wait 30 s for runtime PM to settle.

**4.2 Read only.** `python3 /run/lens-idle.py`. *Pass:* exit 0, all four counts zero.
*Stop:* exit 1 or 2.

**4.3 One sleep (ask)** as 2.2, then `lens-idle.py` again. *Pass:* exit 0.
On K0, for comparison, this is where both lenses kept one vote each.

**4.4 Stream each camera (ask: camera use).** `cam -l`, then for each
camera `cam -c N --capture=3`, close it, wait 30 s, `lens-idle.py`.
*Pass:* three frames each, exit 0 each time, focus moves when omacam
taps to focus (look at the image; record if not checked).
*Stop:* a capture error, a retained vote.
*Rollback:* push K0 (P.1). *Risk:* low.

## Phase 5. Haptics stop before suspend, K2 (#427)

Announce first: this buzzes the phone in the human's hand.

**5.1** Push K2 (P.1). Find the force-feedback device:
`grep -l cs40l26 /sys/class/input/*/device/name` or
`grep -B4 -A4 -i cs40l26 /proc/bus/input/devices`. *Stop:* no CS40L26
input device on this build: record and skip to phase 6.

**5.2 Plain playback. (ask: haptics)** On the phone:
`python3 /run/ff-rumble --ms 100 --strength 25`.
*Pass:* one short buzz, no driver warning in `dmesg`.

**5.3 Idle sleep (ask)** as 2.2 with nothing playing. *Pass:* as 2.2, no
`failed to stop` warning, no buzz on wake.

**5.4 Sleep with an effect playing. (ask: haptics and dark screen)**

```sh
rtcwake -m no -s 60
python3 /run/ff-rumble --ms 2000 --strength 20 & systemctl suspend
```

`ff-rumble` plays at most 2 s, so the suspend has to start inside that
window: check that `PM: suspend entry` comes less than 2 s after the
command (`journalctl -k -o short-monotonic`). If it came later the effect
had already ended and this step is inconclusive, not passed.
*Pass:* the buzz stops when the phone sleeps (the human feels it); none
during the sleep; no buzz on wake; `dmesg` has no `failed to stop`
warning; afterwards 5.2 plays normally.
*Stop:* a buzz that continues into the sleep or comes back on the wake,
a suspend refused by the driver (`PM: ... cs40l26 ... returns`), the
device not answering after the wake.
*Rollback:* push K1 (P.1). *Risk:* medium (a stuck vibrator drains and
heats; if it doesn't stop, ask the human to reboot by Power held 30 s).

**5.5 Close and reopen.** Run 5.2 three times in a row. *Pass:* three
buzzes, no warnings.

The pull request asks for the same checks on the 7 Pro as well; that
device is the maintainer's, not part of this runbook.

## Phase 6. UFS calibration on link-off resume, K3 (#428)

The highest risk: a bad resume here loses the root filesystem until a
reboot. Repeat 0.2 if more than a day has passed. Record K0's UFS lines
from phase 2 beside each result.

**6.1** Push K3 (P.1). The quirk applies only to `google,zumapro-komodo`:
`tr '\0' '\n' < /proc/device-tree/compatible` must list it.

**6.2 Cold boot (read only).** `dmesg | grep -iE 'ufs|phy'` and
`power_info`. *Pass:* link up at the gear and lane count recorded in 0.4,
no calibration timeout, no error-handler pass, root mounted rw
(`findmnt -no OPTIONS /`). *Stop:* any of those, or a different gear.

**6.3 Runtime PM (read only).** Leave the phone idle and locked for 2
minutes, then `cat $U/power/runtime_status`, then read something not in the
cache: `sync; echo 3 > /proc/sys/vm/drop_caches; cat /usr/lib/os-release`
and `journalctl -k --since=-3min | grep -iE 'ufs|phy'`.
*Pass:* the read succeeds, no new UFS lines.
*Stop:* any error line.

**6.4 One link-off system suspend. (ask: dark screen; storage risk)**
Confirm `spm_lvl` 5 and `spm_target_link_state` OFF again, then 2.2.
*Pass, in addition:* the storage check is clean; the UFS lines show the PHY
initialised once, after the host reset, with no calibration timeout (K0's
warning gone, or recorded if not); `power_info` back at the same gear and
lanes; `dmesg | grep -i 'EXT4-fs'` adds nothing; a fresh file write and read
on `userdata` works: `dd if=/dev/urandom of=/var/tmp/ufs-check bs=1M count=8 && sync && sha256sum /var/tmp/ufs-check && rm /var/tmp/ufs-check`.
*Stop:* any storage line, a link at a lower gear or fewer lanes, a
calibration timeout that K0 did not have. Dead storage: the sysrq reboot
from the rules above.
*Rollback:* push K2 (P.1) and record the result on #428.
*Risk:* high.

**6.5** Only if 6.4 passed and the human agrees: two more single sleeps,
each checked the same way.

## Phase 7. A short attended series on K3

Only after phases 2 to 6 passed on the same build. Ten 60 s sleeps, one at a
time or by a loop the human watches, each followed by the storage check and
stopped by the first failure. Then
`systemctl reboot` (ask) with the modem switch back on, and `tools/phone-smoke`.
A longer or unattended series is a separate decision with its own
conditions, as the 9a's are in AGENTS.md.

## Phase 8. Power comparison (optional)

`tools/power-ab --suspend systemd --phase 600 --rounds 3 --detach s2idle`
on K3 with the modem off and the cable out (the human unplugs it), screen
off, Wi-Fi as in phase 3. Compare the frozen phase's mean current with
SLEEP-PLAN's 65.21 mA. A full discharge, if one is run, also goes in
[POWER-BASELINES](../../docs/POWER-BASELINES.md) with every conditions
column filled.

## Results

Record each phase here with the date, `uname -r`, the stage, who ran it,
whether it was attended, and Pass or the stop reason. Copy each pull
request's result to that pull request.

| Date | Stage (`uname -r`) | Phase | Result | Attended |
| --- | --- | --- | --- | --- |
