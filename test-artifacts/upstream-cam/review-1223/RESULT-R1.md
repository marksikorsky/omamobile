# Cameras after Derek's review, run 1 (2026-12-23 20:20-20:23Z)

libcamera 0.7.2-4.25 built on the Mac from omamobile claude/project-thread-pulvj0-review 93d0cfad (ARM container) and installed (`pacman -U`); the 21.12 build of 4.25 was installed before (one tuning file differed: imx858-i2c@10880000-camera@33.yaml); its files are kept in /var/lib/k-cam/rollback-4.25-1221 on the phone. omacam 702501b built on the Mac, run from /var/lib/k-cam/omacam-702501b (system omacam 0.3.3-1 untouched).

## 1. libcamera tuning (tuning-check.txt, `cam -c N`)
- main (camera@3d, GNK): `Using tuning file …/s5kgnk.yaml`, no "not found, falling back".
- ultrawide camera@1a on 10890000: `imx858-i2c@10890000-camera@1a.yaml`; tele camera@33 on 10880000: `imx858-i2c@10880000-camera@33.yaml`; front: `imx858.yaml`. All as expected.
- `cam -c 1 --capture` (its default full-size stream) failed with a dma-heap allocation error; omacam's own still path at 8160x6144 worked (below).

## 2. omacam 702501b script (one run of the planned two)
Scene completely dark (phone face down; luma 11-16, gain 16, 33 ms). Order: 0.5x, 1x, 2x, 3x, 5x photos; HDR 1x/2x; Night 1x/2x; video 5 s 1x/2x; front photo.

| shot | file | size | notes |
|---|---|---|---|
| 0.5x | 172043 | 2902x3862 | UW |
| 1x | 172051 | 3072x4072 | |
| 2x | 172058 | 3072x4080 | `asked=8160x6144 raw=true`, "developed 4080x3072 of a 8160x6144 quad-Bayer frame" |
| 3x | 172106 | 2048x2720 | raw 8160x6144, developed 2720x2048 |
| 5x | 172113 | 3024x4024 | tele |
| HDR 1x | 172127 | 3072x4072 | merged 8 raw frames, 2565 ms |
| HDR 2x | 172137 | **1536x2036** | merged 8 raw frames; 3 MP, not 12 |
| Night 1x | 172148 | 3072x4072 | merged 12 raw frames |
| Night 2x | 172202 | **1536x2036** | merged 12 raw frames; 3 MP, not 12 |
| front | 172237 | 2736x3832 | lit scene |
| video 1x/2x | VID_172212/172224 | 1920x1080 x264 | 149 frames in 4.9 s, 30.2 / 30.1 fps |

- No "no raw frames" notice anywhere; 2x and 3x stills from 8160x6144 raw.
- **HDR and Night at 2x come out at 1536x2036 (3 MP), not 12 MP** — the burst at 2x is not kept at 12 MP.
- Dark-scene colour bands: none at 1x, 2x or 5x (the x12 brightened copies show even noise with a green cast at gain 16, no bands or stripes).
- Preview fps: 1x 30.0-30.3 (2024x1536), UW 29.6-29.7, 2x/3x 18.5-19.9 (4072x3072 preview mode), tele per log.

## 3. omacam pr12 c9168d1
`cargo test -p omacam-record saving_requires -- --nocapture`: ok and not skipped once x264enc was installed in the container (it printed "skipped: no video encoder here" without gst-plugins-ugly). Whole crate: 12 passed, 0 failed (pr12-omacam-record-test.log).

## Heat
The run took the SoC from 42 to 80-81 °C (max of big/mid/little/gpu) in ~2 min, battery 35.5 → 38.9 °C, while charging from the Mac at ~0.87 A with the screen on. My monitor flagged it from 20:21:04Z but only stopped the deep-sleep/PPS units, so the run finished; fixed. Trip points on this kernel: CPU zones passive 80 and 95 °C (cpufreq cooling per cluster), GPU passive 85 °C (devfreq), critical 105 °C; step_wise. So the run reached the first CPU throttle point. The second run will go step by step with pauses.
