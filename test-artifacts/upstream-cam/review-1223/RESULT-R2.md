# Camera R2, step by step (2026-12-23, 20:45:33-20:49:43Z)

omacam 702501b test build, libcamera 0.7.2-4.25 (93d0cfad), kernel tfp #2. Charging was inhibited. Each step: omacam opened, one action, closed, 5-10 s pause. Temperatures are the hottest SoC zone and the battery, read at step start and end. The old monitor (k-therm) was running; it logged a STOP at 20:48:20Z (one 86 °C big sample at the end of Night 1×) but did not stop the runner (see test-artifacts/thermal-guard/GUARD-PROOF.md). Every later test runs under k-guard.

| Step | Start | SoC start → end, °C | Battery start → end, °C | Output |
| --- | --- | --- | --- | --- |
| 0.5× (UW) | 20:45:33 | 44 → 52 | 35.7 → 35.7 | 2902x3862, black (phone lying lens down) |
| 1× | 20:45:50 | 50 → 56 | 35.7 → 35.8 | 3072x4072 |
| 2× | 20:46:04 | 46 → 62 | 35.8 → 35.8 | 3072x4080 |
| 3× | 20:46:21 | 49 → 60 | 35.8 → 35.8 | 2048x2720 |
| 5× | 20:46:43 | 50 → 56 | 35.8 → 35.9 | 3024x4024 |
| Front | 20:47:00 | 51 → 64 | 35.9 → 36.1 | 3832x2736 |
| HDR 1× | 20:47:22 | 50 → 70 | 36.3 → 36.4 | no file |
| HDR 2× | 20:47:43 | 48 → 62 | 36.6 → 36.7 | no file |
| Night 1× | 20:48:09 | 49 → 69 (one sample 86) | 36.8 → 36.9 | no file |
| Night 2× | 20:48:31 | 48 → 68 | 37.0 → 37.2 | 2036x1536 |
| Video 1×, 5 s | 20:48:59 | 50 → 61 | 37.4 → 37.6 | mp4, 7.6 MB |
| Video 2×, 5 s | 20:49:26 | 51 → 58 | 37.7 → 37.8 | mp4, 7.5 MB |

## Findings
- Heat: a single capture step adds 6-20 °C to the SoC in about 10 s. The highest were HDR 1× (+20) and the Night steps (+19, +20). The battery rose 2.1 °C over the whole run with charging off.
- Three steps wrote no photo: HDR 1×, HDR 2× and Night 1×. The runner closed omacam about 10 s after the shutter, so these probably had not finished merging. In R1, HDR/Night 2× needed longer and did write. This needs a rerun that waits for the file, under k-guard.
- Quality: the phone lay or leaned during steps 0.5×-5× (Mark stood it on its side at 20:47:44Z), so those frames show a dark surface, a plain wall or an object closer than the focus range. They say nothing about sharpness per lens. Colour on the wall is neutral grey; no bands and no rings in any frame. Night 2× (scene in daylight through a window) is sharp, with natural colour and no bands. The R1 dark-scene frames remain the dark-scene reference.
- No frames from this run are published: they show the room.
