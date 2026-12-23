# Kernel throttling on komodo: what changed and how to test it

Branch: `marksikorsky/linux-omamobile` `claude/project-thread-g45bef` (4 commits on the #454 board head 497a8b8cd).

## Cause
The zones do have polling delays. step_wise steps down only when a poll reads hotter than the last one, so at a steady temperature it stops at the first step until 95 C (GPU: for good). A constant `emul_temp` shows exactly that. In a real climb it does step further, one level per 1 C poll.

## Change
| Zone | big | mid | little | GPU |
|---|---|---|---|---|
| 75 C | 2294 | 2130 | 1849 | 580 |
| 80 C | 1999 | 1795 | 1696 | 521 |
| 85 C | 1557 | 1328 | 1328 | 419 |
| 90 C | 1164 | 787 | 955 | 302 |
| 95 C | 700 | 357 | 324 | 150 |
| battery 40 C | 1999 | 1795 | 1696 | 521 |
| battery 43 C | 1557 | 1328 | 1328 | 419 |
| battery 46 C | 1164 | 787 | 955 | 302 |

MHz, the highest left at a steady temperature. SoC trips release 5 C lower (95 C: 10 C lower for the CPUs), battery trips 2 C lower. Critical stays at 105 C; the battery zone has no critical trip.
The battery rows need the new `max77779_battery` module as well as the DTB. The rest needs the DTB only.

## Checked off the phone
DTB and module object build; the changed bindings pass; the branch merges cleanly into `claude/project-thread-e9z32x-wifi-sound-test2` (bbf3a6af9). A Python model of step_wise run on the old DTB gives the phone's own measurements (82 C: 2499 MHz; GPU 86 C: 649 MHz), and on the new one the table above. `thermal-emul-test.sh` passes against that model and fails on the old DTB. Not checked: a real phone, and the effect on speed or camera frame rate.

## Files here
- `patches/`: the four commits.
- `zumapro-komodo-g45bef+wifi-sound-test2.dtb`: the DTB of that merge.
- `komodo-thermal.dtbo` / `.dtso`: the same zones for the DTB the phone runs now (tfp).
- `max77779_battery-for-tfp-tree.patch`: the driver change for the older driver in the tfp tree (51e36fe00).
- `thermal-emul-test.sh`: the check. No load; only `emul_temp` is written, up to 96.5 C, and cleared on exit.

## Steps
1. Preferred: merge the branch into the kernel of the queued #459+#460 slot-B boot, so no extra boot is needed. That kernel needs the new module from the same build.
   For the daily tfp kernel: `fdtoverlay -i LIVE.dtb -o NEW.dtb komodo-thermal.dtbo` (the base must have `__symbols__`, else it stops with an error), plus the patched module. Keep the current vendor boot image for rollback.
2. After boot: `dmesg | grep -iE "thermal|max77779"` has no zone or binding errors; there are zones `big/mid/little/gpu-thermal` and `battery-thermal`; `battery-thermal` reads the same as `max77779-battery`. If a SoC zone is missing, roll back: that zone has no protection.
3. With no k-guard test running (k-guard reads emulated SoC heat as real): `systemd-run --wait --pipe --unit=thermal-emul /path/thermal-emul-test.sh all`. Expect `RESULT: PASS`, about 1.5 minutes.
4. Read the zones again: real temperatures are back, every cooling device is at state 0.
5. Later, with the next camera run Mark has agreed to (k-guard limits as usual): log zone temperatures, cooling states and the preview frame rate, to see whether 75 C is too early for the camera.

Send back: the script's output, the dmesg lines, and the zone list. No upstream PR before that.
