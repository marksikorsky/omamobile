## What and why

Upstream's `tools/extract-camera-data` knows none of the Pixel 9 Pro XL's (komodo) sensors, so only one phone could produce the files its cameras need (omamobile/omamobile#1539, omamobile/omacam#16 and the coming kernel camera PR). Two commits:

1. **IMX858 ultrawide, front and tele**: their init and mode lists are found as the Samsung parts' are; the two rear IMX858s share one table, the front has its own (chosen by output size). The same pass writes `zumapro-dcphy.bin` from this phone's HAL (its PHY transaction has one extra register descriptor in front compared with the 9a's).
2. **S5KGNK main camera**, new `--sensor s5kgnk [--quad-bayer]`: its settings object is built away from the driver, as the 9a's S5KGN8's is, so a part can now ask for both the "operator new" and the "built" searches. Per-part relaxations: four sizes the HAL lists a second time at a link rate the PLL registers don't give are left out with a line saying so (still an error for every other part); 2.5 % fps tolerance for this part; the 8160-wide quad Bayer modes only with `--quad-bayer` (8160x6144 at 24 fps, used for omacam's 50 MP zoomed photos). One global change: the fps sanity cap goes from 480 to 500 (the 1280x720 mode runs at 480.9 fps).

## Testing

- Run on the camera HAL of CP4A.261105.040.A1 (`liblyric_hwl.so` sha256 c44fc085...): `s5kgnk-main.bin` without `--quad-bayer` is byte-identical to the file the phone has used since 2026-12-14 (fe0a0103...), with it to the 50 MP file it runs now (05df53d6...); `imx858-uw` and `zumapro-dcphy.bin` are byte-identical to the files the phone's cameras run on. Those earlier files came from a patched copy of this tool with a hard-coded address.
- `tests/extract-camera-data` passes (8 new checks); `tools/pr-check` passes.
- No phone-smoke report: this changes a host tool only, nothing that runs on the phone.
- Not checked: other phones' HALs. Only the komodo parts ask for the new search and the relaxations are per part; the fps cap is the one change that applies to all.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
