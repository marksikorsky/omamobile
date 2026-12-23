# Camera R4 under k-guard (2026-12-23, 21:52-22:06Z)

Setup: as R3 (omacam 702501b, libcamera 0.7.2-4.25 93d0cfad, tfp #2, charging inhibited, cable in), `k-guard run --soc 70 --soc-hold 2 --bat 39.5`, 75 °C cap on one reading. 2 s sampler (r4-samples.txt). Scripts r4.sh (M1-M3) and r4b.sh (HDR/Night). No photos published.

## M1-M3: where the 2× heat comes from
| Run | What | Sensor mode | Output | fps | Hottest zone, °C | Slope, °C per 30 s |
| --- | --- | --- | --- | --- | --- | --- |
| (a) R3 | omacam preview 1× | 2× binned | 2024x1536 | 30.0 | 41 → 53 in 21 s, then flat 53-58 | ≈ +12 first 30 s, then ≈ 0 |
| (b) R3 | omacam preview 2× | 4080x3072 | 4072x3072 | 19.6 / 29.3 shown | 50 → 70 in 36 s | ≈ +17 |
| M1 | `cam`, viewfinder 2036x1536 + raw 4072x3072, no screen, 40 s (1200 frames) | 4080x3072 (raw stream) | 2036x1536 | 30.00 | 42 → 51 (GPU 41 → 53) | ≈ +8 |
| M2 | `cam`, viewfinder 4072x3072 + raw, 30 s | 4080x3072 | 4072x3072 | 15.00 | 47 → 57 | ≈ +10 |
| M3 | omacam 2×, 20 s | 4080x3072 | 4072x3072 | 18.9 | 53 → 65 in ≈ 22 s | ≈ +14-16 |

- The sensor ran in 4080x3072 in M1 and M2 (`configuring streams: … (1) 4080x3072-SGRBG10_CSI2P/RAW`, `SoftwareIsp … Input 4080x3072`), at 30 fps for M1. M1 used the 12 MP mode at 30 fps while scaling down to 3 MP and heated about half as fast as (b).
- The ISP runs on the GPU: `eGL … GL_RENDERER: Mali-G715 MC7 (Panfrost)` in both cam runs. The GPU stayed at 723 MHz in every run.
- M2 (full 12 MP output from the ISP, no display) already heats more than M1 at half the frame rate. M3 (omacam on top: copy plus GTK upload) heats more still. Most of the extra 2× heat comes from the 12 MP output and its handling after the ISP, not from the sensor mode.
- M3 `top -H` (r4-top-M3.txt), 3 samples of 5 s: omacam main thread 44 %, SoftwareIsp worker 25-35 %, a second omacam thread 26-30 %, CameraManager 4-5 %, IPA proxy 2-5 %. System total ≈ 20 % (about 1.6 of 8 cores).

## HDR / Night with the file wait
| Step | SoC start → end, °C | Battery, °C | Result |
| --- | --- | --- | --- |
| HDR 1× | 44 → 58 | 35.1 | file IMG_…190606.jpg (1.6 MB) after 13 s, then SIGTERM, clean |
| HDR 2× | 46 → 77 (one reading) | 35.2 → 35.4 | stopped by the 75 °C cap at the shutter: in 2 s big 60 → 77, mid 68, little 65, all CPU clusters at their top clock (HDR merge on the CPU); no file |
| Night 1× | — | — | not reached (the runner was stopped with HDR 2×) |

## Findings
- HDR 1× works and writes its photo in 13 s. HDR at 2× merges 12 MP frames on the CPU and heats big 17 °C in 2 s, above the 75 °C cap. It cannot be finished under the cap as the code stands.
- Every stop was clean, with no kernel messages. Charging is back to auto.
- A runner bug (`wait` with no argument also waited for the sampler) left the r4 unit idle after M3 for 11 min with the camera closed. It is fixed in r4.sh (`wait $op`).
