Title: komodo: 50 MP zoomed photos, focus, per-camera tuning and a sharper zoomed view

Depends on #9 (the komodo lens table): this branch is on top of it.

## What and why

The Pixel 9 Pro XL's main camera (S5KGNK) bins 4x4 for its 12 MP mode, so 2x and 3x were crops of a 12 MP frame stretched over the screen. This uses the sensor's unbinned 50 MP mode where it helps, and makes the other cameras look right.

- **Zoomed photos from 50 MP.** A lens can name `zoom_still` (an unbinned still mode) and `zoom_still_from` (default 1.5x of its own view). The S5KGNK's 8160x6144 mode reads each 2x2 group of same-colour pixels as it sits (quad Bayer), which the software ISP can't debayer, so `zoom_still_quad_bayer` takes the photo from the raw stream, remosaics only the zoomed window (five swaps per 4x4 tile) and finishes it on the CPU with the camera's own tuning (black level, white balance, colour matrix, lens and colour shading, tone). The still holds the preview's exposure, gain and white balance, so it doesn't wait for AE in the new mode and keeps the first frame that shows those settings.
- **A sharper zoomed view.** A lens can name `zoom_preview` (and `zoom_preview_from`): from that zoom the preview streams in the larger mode. komodo's main camera previews 2024x1536 at 30 fps at 1x and 4072x3072 at about 19 fps from 1.5x. A preset switches at once, a pinch when it ends, and video keeps the binned mode.
- **Focus.** The main camera's AK7375 focuses (contrast AF and tap to focus); a restarted stream starts the lens where it was instead of at rest, so a photo doesn't refocus.
- **Per-camera tuning in the raw finish.** Three of the phone's cameras are IMX858s behind different lenses, so the raw finish looks for `<model>-<bus>-<node>.yaml` before `<model>.yaml`, as libcamera does with the matching package change.
- **Front camera rotation** (270), until the device tree gives it one.

## Device and build

- **Phone:** Pixel 9 Pro XL (komodo)
- **Kernel release (`uname -r`):** 7.3.0-rc6-omamobile-komodo-tfp (the phone's camera kernel; the matching linux-omamobile camera PR follows)
- **Packages changed, with versions:** omacam (this branch); libcamera 0.7.2-4.25 (omamobile PR, link TBD) for the per-camera tuning files and colour shading

## Checks

- [x] `scripts/check.sh` passes (rustfmt, clippy -D warnings, unit tests)
- [x] Commits have area prefixes and bodies that say why; AI help is a `Co-Authored-By:` trailer

## On the phone

- [x] Installed on my phone (omacam built with `--features libcamera`, libcamera 0.7.2-4.25 from the package PR) and ran `omacam --script`: 0.5x, 1x, 2x, 3x, 5x, a 2x photo, video, photo again, and a flip to the front. Every lens switch streamed and every still was written: ultrawide 4024x3024, main 4072x3072 at 1x, main 8160x6144 quad Bayer at 2x and 3x, telephoto 4024x3024, front 3832x2736. No hang across the photo/video switch at 2x.
- [x] In a dark room a 2x photo came out darker than the view before the last commit (mean grey 0.022 against 0.031 at 1x); with it, 0.052 against 0.031.
- [x] Earlier daylight A/B shots (same code paths) chose the main camera's detail settings; 2x and 3x from 50 MP are clearly sharper than the 12 MP crop, and AF on the main camera focuses near and far.
- What I did **not** test: other phones' tables (they don't set the new fields, and tests cover that the defaults change nothing).
- The 50 MP mode needs the S5KGNK data file to have its 8160x6144 mode. Without it libcamera adjusts the request to the 12 MP mode and the photo is developed as before (not tried on a phone without that mode).

<details>
<summary><code>tools/phone-smoke</code> report</summary>

### phone-smoke: unknown

Kernel `7.3.0-rc6-omamobile-komodo-tfp`, tools at `unknown`, 2026-12-21T23:07Z.

| Check | Result | Detail |
| --- | --- | --- |
| boot (required) | ok | kernel 7.3.0-rc6-omamobile-komodo-tfp, slot b, up 1317s |
| storage guard (required) | ok | 62 partitions; only userdata and slot b's boot images writable |
| root (required) | ok | ext4 on userdata, 209G free |
| kernel health (required) | ok | no oops or BUG; 0 WARN, 47 error lines in dmesg (46 known, 1 new) |
| new dmesg errors | not ok | N N: brcmf_c_set_joinpref_default: Set join_pref error (N) x1 |
| systemd units | not ok | failed: omamobile-komodo-modem-boot.service |
| first boot units | skip | the first boot isn't in the journal (no omamobile-firstboot run found) |
| USB gadget (required) | ok | bound to 11210000.usb |
| display | ok | card0-DSI-1 connected, 1344x2992 |
| GPU | ok | render node on panthor |
| session (required) | ok | Hyprland and the Omarchy shell running |
| lock | ok | PAM file present, the shell can lock (passwordPam true, locked true) |
| touch | ok | Synaptics TouchComm Touchscreen |
| buttons | ok | gpio-keys |
| Wi-Fi | ok | wlp1s0 on brcmfmac, link up |
| Bluetooth | ok | hci0, powered true |
| battery | ok | 99% Full, 40 °C |
| sound cards | ok | googlekomodoaoc |
| sensors | ok | Accelerometer AmbientLight Proximity |
| cameras | ok | 4 listed by libcamera |
| thermal | ok | hottest zone 54 °C |

Packages: hyprland 0.57.0-3.7, libcamera 0.7.2-4.25, mesa 1:26.2.4-1.4, omacam 0.3.3-1, omamessages 0.2.2-1, omamobile-apps 0.2.4-1, omamobile-device-komodo 0.0.12-1, omamobile-fingerprint 0.1.23-1, omamobile-firstboot 0.1.9-1, omamobile-gnss 0.2.12-1, omamobile-install-link 0.1.1-1, omamobile-keyring 20261026-1, omamobile-mirror 0.1.2-1, omamobile-modem 0.1.29-1, omamobile-modem-sit 0.3.55-1, omamobile-omarchy 0.1.60-1, omamobile-owl-widgets 0.1.3-1, omamobile-sensors 0.2.3-1, omamobile-settings 0.1.6-1, omamobile-shell 0.2.177-1, omamobile-voice 0.1.1-1, omaphone 0.2.3-1, omarchy 4.5.0-3, omatel-agent 0.2.4-2, quickshell 0.3.2.r7.g2b4501a-15

</details>


🤖 Generated with [Claude Code](https://claude.com/claude-code)

https://claude.ai/code/session_01XgCRJ5D4N1heTmKDjjihH7
