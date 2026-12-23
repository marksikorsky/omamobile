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
