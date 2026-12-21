# Upstream camera stack on komodo, 2026-12-21

Kernel tfp #2 (normal slot-B boot). omacam marksikorsky/omacam claude/project-thread-pulvj0
cface47, built with `--features libcamera` (previous 0468afc kept as a backup).
libcamera from marksikorsky/omamobile claude/project-thread-pulvj0 d2172bbc, packages/libcamera
0.7.2-4.25 (0001-0057 + komodo 0058 + 0059-0062), built with makepkg on the phone and installed
with pacman -U: libcamera, libcamera-ipa, libcamera-tools, gst-plugin-libcamera.

Local deviations for the phone build only (the PKGBUILD in the branch is unchanged):
pybind11/qt6-tools were not installable (stale package databases), so the build ran with
`-D pycamera=disabled -D qcam=disabled -D lc-compliance=disabled`, without python-libcamera,
and with a tolerant `_pick` for the files those options leave out.

Tuning files: the package's s5kgnk.yaml, imx858.yaml and the two imx858-i2c@...yaml files
match the hand-installed ones (Detail B values) except for comments; the hand copies were
replaced by the package's. `pacman -Qkk libcamera libcamera-ipa`: 0 altered files.

Script run (omacam --script): 0.5x, 1x, 2x, 3x, 5x, 2x photo->video->photo, flip to front:
- all six stills written: UW 4024x3024, main 4072x3072 (1x), main 8160x6144 quad-Bayer
  (2x and 3x, from the 50 MP mode), tele 4024x3024 (5x), front 3832x2736;
- each lens switch streams (main preview 2024x1536 and 4072x3072 when zoomed, UW, tele, front);
- the photo/video switch at 2x and the flip worked, no hang;
- the front camera has no per-camera tuning file in the package and uses imx858.yaml (by design).
The room was dark (gain at maximum), so image quality was not judged; photos are not included.
The 50 MP stills reported digital gain 1.00 against 4.00 in the preview: to check in daylight.

phone-smoke: phone-smoke-upstream-cam.txt (cameras ok, 4; GPU ok). The failed
omamobile-komodo-modem-boot is the modem start latch left by a test earlier in the evening,
not the camera stack.
