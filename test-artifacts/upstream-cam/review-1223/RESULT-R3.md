# Camera R3 under k-guard (2026-12-23, 21:25-21:44Z)

Setup: omacam 702501b, libcamera 0.7.2-4.25, kernel tfp #2. Charging inhibited, cable left in. Run as `k-guard run cam-r3 --soc 70 --bat 39.5 -- r3.sh`. Screen on, backlight 1. A sampler wrote every 2 s: all four SoC zones, the battery, the cooling states and the CPU/GPU frequencies (r3-samples.txt). Steps waited for SoC ≤ 50 °C before starting. Scripts: r3.sh, r3b.sh. No photos are published.

| Step | Duration | SoC (hottest zone) start → max → end, °C | Battery start → end, °C | Preview fps | Cooling state | Stop |
| --- | --- | --- | --- | --- | --- | --- |
| (a) preview 1×, 3 min | 3:04 | 41 → 58 → 58 | 33.9 → 37.4 | 30.0 (once 29.3) | 0 on all | ran to the end |
| (b) preview 2×, 3 min | 0:36 | 50 → 71 (sampler) / 70 (guard) | 37.5 → 38.3 (38.6 after) | 29.3 | 0 on all | k-guard 21:29:09Z: SoC 70 ≥ 70 |
| (c) five 2× shots, 10 s apart | 0:09 | 45 → 70 (guard) | 35.9 → 35.8 | 2× full-res 19.6 | 0 on all | k-guard 21:44:06Z: SoC 70 ≥ 70, before the first shot |
| HDR 1×, HDR 2×, Night 1× (waiting for the file) | — | — | — | — | — | not reached |

## Findings
- 1× preview runs steadily: the SoC settles at 53-58 °C with the GPU at 723 MHz the whole time. The battery climbs about 1.1 °C a minute with charging off and does not settle in 3 min. 3 min of 1× preview takes the battery from 34 to 37.4 °C.
- 2× preview heats much faster: the big zone climbs 50 → 70 °C in 36 s. The 2× switch raises the sensor to 4072x3072 at 19.6 fps, the GPU runs at 723 MHz and the big cores at 2687 MHz.
- (c) never reached a shot. 3 s after the 2× switch, the hottest zone read 55 → 70 °C between two guard samples. The sampler saw single-sample peaks like this in (b) too (big 71 at 21:28:53Z, then 65). In R2, Night 1× had one 86 °C sample. These spikes are short. A guard acting on one reading stops every 2× step at 70 °C.
- The kernel did not throttle at all: every cooling device stayed at state 0, since no zone reached the 80 °C trip (85 °C for the GPU).
- Every stop was clean: omacam left on SIGTERM within 5 s, no kernel messages, no hang.
- Charging is back to auto.

## Open
- (c) and the HDR/Night repeats need either a higher SoC limit for the camera or a guard rule that wants two readings in a row over the limit, with the hard 75 °C cap still acting on one. Not changed without a decision.
