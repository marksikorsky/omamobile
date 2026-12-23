# Zoomed preview crop on the phone (2026-12-23, 22:41-22:50Z)

Installed: libcamera 0.7.2-4.25 from marksikorsky/omamobile `claude/project-thread-pulvj0-review` 4dd5e2bb (93d0cfad + 0063). Built on the Mac; libcamera.so md5 d1ec0b0e, was cbb066eb. The libcamera, -ipa, -tools and gst-plugin packages are installed. omacam 17a263c is at /var/lib/k-cam/omacam-17a263c; system omacam 0.3.3 is untouched. `~/.config/omacam/lenses.toml`, main lens: `zoom_preview_from` 1.5 → 2.0, nothing else changed. Rollback: /var/lib/k-cam/rollback-93d0cfad/ (the 93d0cfad packages and lenses.toml.bak). Kernel tfp #2. Every run under k-guard with charging inhibited, then back to auto. Screenshots stay on the Mac: they show the room.

## A. Does it work (crop-a.sh, crop-omacam-log.txt)
- 2× and 3× use the crop on every entry (generations 2, 4, 6, 8, 14): `configuration validated … purpose=Preview asked=2040x1536 crop_of=4080x3072 status=Valid config=2040x1536-XRGB8888/sRGB 4080x3072-SGRBG10_CSI2P/RAW`. Note: 2040x1536 and 4080x3072, not 2036x1536 and 4072x3072.
- `cropped stream max=Rectangle { x: 16, y: 16, width: 16320, height: 12288 } crop=Rectangle { x: 4096, y: 3088, width: 8160, height: 6144 }` (sensor coordinates of the 50 MP array: the middle half).
- No `retrying the start` and no `crop of a larger mode`. No libcamera warnings or errors in the journal during the runs.
- Preview frame rate at 2× is 30.0-31.2 (25.0 for a moment after the switch) and 29.9-30.1 at 3×. Before the crop it was 19.6 at 2×. 1× stays 2024x1536 binned at 29.4-30.1.
- Switches 1→2→1→3→5→2→0.5→2 by preset each showed the right lens and zoom, took 0.95-1.13 s, with no stuck view and no black bands.
- Picture: the room was dim (Mark could not move the phone), so p. 2/4 (sharpness, focus, exposure) are open. 2× shows the middle half of the 1× view and 3× the middle third, upright, not mirrored, not stretched, no seam, no coloured edges. In the dark, every lens shows a strong blue-green cast, 1× as well. p. 3 (dark scene at 2×/3×): no bright stuck pixels and no noisy stripe along the edges in the screenshots. p. 7: `--script` has no pinch, skipped.

## B. Heat (crop-b.sh, crop-samples.txt), k-guard 70 / hold 2 / battery 39.5
| Step | SoC start → max → end, °C | Battery, °C | fps | Stop |
| --- | --- | --- | --- | --- |
| R3 (b), before the crop: preview 2× | 50 → 70 in 36 s | 37.5 → 38.3 | 19.6 | guard |
| preview 2× 3 min | 42 → 57 → 57 (52 after 30 s, then 54-57) | 33.6 → 36.7 | 30.0 | ran to the end |
| preview 3× 1 min | 45 → 57 → 57 | 36.5 → 37.0 | 29.9 | ran to the end |
| R3 (a), for comparison: preview 1× 3 min | 41 → 58 | 33.9 → 37.4 | 30.0 | ran to the end |

The 2× preview now heats like 1×: it settles at 54-57 °C. The battery still climbs about 1 °C a minute with charging off, the same as at 1×.

## Photos (crop-c.sh), k-guard 70 / hold 2 / `--burst-cap 85` / battery 39.5
| Shot | Peak (sampler / guard), °C | Readings ≥ 70 | Below 60 after | Battery, °C | File |
| --- | --- | --- | --- | --- | --- |
| 1× | 77 / 74 | 1 | ≤ 2 s | 36.3 | 1.7 MB |
| 2× | 82 / 78 (73, then 78) | 2 | ≤ 2 s after the save (save took ≈ 6 s) | 36.4 → 36.5 | 0.37 MB, saved; then the guard stopped the run: `SoC 78000 >= 70000, 2 reading(s) in a row` |
| 3×, video 2×, five 2× shots, HDR 2×, Night 1× | — | — | — | — | not reached |

- A 1× shot is a single spike: big reaches 77 for under 2 s, and the 85 burst cap lets it through.
- A 2× shot makes the stills stream heat for about 4 s (73, then 78 two readings apart). That is two readings at or above 70, so the guard stops it by the 70/hold-2 rule. The shot itself is saved. As specified, that is the result.

## Open
- p. 2 and 4 need a lit scene with text.
- 2× and 3× photos, the five 2× shots, video, HDR 2× and Night 1× need a decision on the limit for the capture moment (for example hold 3, or a short window after `shutter` where the 85 cap alone applies).

## Photos 2 (crop-d.sh), 17a263c, k-guard `--soc 70 --soc-hold 3 --burst-cap 85 --bat 39.5`, start at SoC ≤ 46 °C
| Step | Peak, sampler / guard, °C | Readings ≥ 70 | Below 60 after | Battery, °C | File |
| --- | --- | --- | --- | --- | --- |
| photo 3× | 76 / 74 | 1 | ≤ 2 s | 36.1 | yes, 13 s (merge of 8 frames, 2498 ms) |
| video 2×, 5 s | 63 / 61 | 0 | — | 36.2 → 36.4 | yes, 150 frames, 30.3 fps, 1920x1080 x264, 7.6 MB |
| five 2× shots, 10 s apart: #1 | 79 / 74 | 1 | ≤ 2 s | 36.5 | yes |
| #2 | 79 / 82 | 1 | ≤ 2 s | 36.5 | yes |
| #3 | 75 / 78 | 1 | ≤ 4 s | 36.7 | yes |
| #4 | 84 / 77 | 1 | ≤ 2 s | 36.9 | yes |
| #5 | — / 86 | 1 | — | 37.2 | no: stopped by the 85 cap on one reading (22:54:43Z) |
| HDR 2×, Night 1× | — | — | — | — | not reached |

The peaks are single readings, but they grew shot by shot (74 → 82 → 78 → 77 → 86). Note: these shots, like the 3× one, logged `merged 8 raw frames`, the multi-frame path. HDR had stayed on from the stopped crop-a run, so they were HDR shots, not plain 2×/3× shots (see below).

## Cool A/B (cool.sh, cool2.sh): A = omacam 17a263c, B = 86634e2 (merge threads off the prime core), same guard rule, each step from a cold start (SoC ≤ 50), charging inhibited
| Step | A peak big/mid/little, °C | A time | B peak big/mid/little, °C | B time |
| --- | --- | --- | --- | --- |
| photo 2× (plain, HDR off) | 60 / 58 / 58 | developed 4080x3072 of 8160x6144 in 1301 ms; file after 11 s | 66 / 68 / 64 | 1732 ms; file after 10 s |
| photo 3× (plain) | 57 / 54 / 55 | 2720x2048 in 579 ms; 11 s | 72 / 62 / 61 (one reading) | 740 ms; 11 s |
| HDR 1× | 75 / 68 / 67 (2 samples ≥ 70) | merged 8 frames in 2547 ms; file after 11 s | 63 / 65 / 63 | 3114 ms; 11 s |
| Night 1× | 86 / 70 / 69 (1 sample ≥ 70; guard 73) | merged 12 frames in 2533 ms; 13 s | 65 / 69 / 65 | 3198 ms; 13 s |

- The guard stopped nothing in the A/B runs.
- B, during its merges: every `omacam-merge-0…6` thread had `Cpus_allowed_list 0-6` (59 samples, photo-cool-samples.txt).
- B takes the big-core peak off HDR and Night: big 75 → 63 and 86 → 65, with mid and little 1-4 °C hotter. The merges take about 23-26 % longer (2547 → 3114 ms, 2533 → 3198 ms).
- Plain 2×/3× shots peak lower than HDR shots on both builds (57-72 °C). There B was not cooler: the develop step seems not to be the pinned pool, and it was 30 % slower. One run each, so the 2-6 °C differences there are within noise.

## Cool 2 (cool3.sh, cool2-samples.txt): omacam e5c5077, now the test build (/var/lib/k-cam/omacam-test → omacam-e5c5077)
e5c5077 = 17a263c plus the merge pool kept off the prime core for HDR/Night bursts only. A single develop uses every core again. Guard `--soc 70 --soc-hold 3 --burst-cap 85 --bat 39.5`, charging inhibited, start at SoC ≤ 50, HDR set explicitly in each step. The guard stopped nothing.

| Step | Peak big/mid/little, °C | Time | Threads |
| --- | --- | --- | --- |
| HDR 1× | 68 / 65 / 62, no reading ≥ 70 | merged 8 frames in 3150 ms, file after 12 s | omacam-merge-0…6: Cpus_allowed_list 0-6 |
| plain 2× (HDR off) | 77 / 68 / 67, one sample ≥ 70 | developed 4080x3072 of 8160x6144 in 1396 ms, file after 12 s | omacam-merge-*: 0-7 |
| HDR 2× series, five shots 10 s apart | #1 60/63/60, #2 66/72/67, #3 73/74/68, #4 73/70/67, #5 67/70/65 (guard: 69, 66, 69/74, 73, 70) | merged 8 frames in 3301 / 3093 / 3171 / 3207 / 3132 ms; all 5 files | merge on 0-6 |

- HDR 1× on e5c5077 peaks 68/65/62. That is 17a263c's 75/68/67 without the big-core spike, as with 86634e2.
- The plain shot is back on all cores and is quick again: 1396 ms against 1301 on 17a263c and 1732 on 86634e2. Its big-core peak is 77 for one reading, the guard saw 70.
- HDR 2× five times in a row: it builds up slowly to shot 3 (60 → 73) and then levels off at 70-74. No two readings in a row at 70 or above came close to the hold of 3. The battery went 35.0 → 36.5. On 17a263c the same series climbed to 86 and was stopped at shot 5.
