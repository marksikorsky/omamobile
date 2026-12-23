# Zoomed preview: only the visible window (crop) - phone test plan, 2026-12-23

## What changed

- libcamera: patch `0063-software_isp-debayer_egl-Take-ScalerCrop.patch` (in this folder; in the package on
  marksikorsky/omamobile `claude/project-thread-pulvj0-review`, 4dd5e2bb, one commit on top of 93d0cfad, pkgrel still 4.25).
  The GPU debayer shows the part of its input that the ScalerCrop control names.
- omacam: marksikorsky/omacam `claude/project-thread-pulvj0-review` = 17a263c (one commit on top of 702501b).
  From 2x (komodo.toml: `zoom_preview_from = 2.0`, was 1.5) the main camera's preview is a 2036x1536 stream
  that is the middle half of the 12 MP mode, with a raw stream beside it only to hold the sensor in that mode.
  Between 1.5x and 2x the preview is the binned mode's crop again.

Nothing here was run on a GPU: it compiles, omacam's `scripts/check.sh` passes, the GL path is untested.
If the phone has its own `~/.config/omacam/lenses.toml`, it needs `zoom_preview_from = 2.0` on the main lens
(or remove the file so the built-in komodo table is used). Say which you did.

## A. Does it work (kernel tfp, under the guard, screen kept on by the test)

1. Start omacam, 1x. Go to 2x by preset. In omacam's log expect:
   - `configuration validated` with `crop_of=4072x3072` and a config of `2036x1536-XRGB8888` plus a raw stream
     (4080x3072);
   - `cropped stream` with `max` (the whole mode) and `crop` (its middle);
   - no `retrying the start`. If there is one with step `crop of a larger mode`, the fallback ran (whole 12 MP
     frame, as before): report the reason line and stop here.
   Report both rectangles and the preview frame rate at 2x (expected near 30, was 19.6).
2. Picture check, the important one. Take a screenshot (grim) at 1x and at 2x of the same static scene with some
   detail and text. At 2x the screen must show the middle half of the 1x view, upright, not mirrored, not
   stretched, no garbage or coloured bands at the edges, no seam. Compare with a 2x screenshot from before
   (702501b) if you have one: same framing, same sharpness. Then 3x: the middle third.
3. Dark scene at 2x: no bright stuck pixels and no noisy stripe along the four edges of the picture (the defective
   pixel pass now runs only over the crop plus 8 pixels).
4. Exposure, white balance and focus at 2x: brightness and colour settle as at 1x; continuous autofocus focuses on
   a near object in the middle; tap to focus on an off-centre object focuses there.
5. Switches: 1x -> 2x -> 1x -> 3x -> 5x -> 2x -> 0.5x -> 2x, each by preset, a frame after each. No stuck view, no
   black bands that stay. After 2x -> 1x the old picture may hold for the fraction of a second the stream
   restarts (it must not shrink into the middle with black around it).
6. Photos: one at 1x, 2x, 3x (2x and 3x still come from the raw 8160x6144 frame), HDR at 2x. Video at 2x for 5 s
   (video keeps the binned mode, uncropped).
7. If `--script` can drive a pinch (gesture zoom, not a preset): from 2.5x pinch out to 1.5x, hold 2 s, back to
   2.4x, release. Expected: under 2x the view follows the pinch after a short hold (the stream is told to show the
   whole mode, scaled), over 2x it sharpens again, no restart on release. If the script has no gesture, skip and
   say so.

## B. Heat (the reason for the change)

Same method as R3 (guard, two-readings rule, 75 C hard cap, start each step at SoC <= 50 C, charging inhibited):

- (b') preview 2x for 3 min: SoC start -> max -> end, battery, fps, CPU/GPU frequencies. R3 (b) was 50 -> 70 C in
  36 s. Expected now: no worse than 1x (a), which settled at 53-58 C.
- (c') five 2x shots 10 s apart.
- 3x preview for 1 min (same stream as 2x, so the same load is expected).

## What I need back

The two rectangles, fps, the screenshots' verdict (they show the room: keep them on the Mac, describe them), the
heat table, and anything in the journal from libcamera at warning or error level.
