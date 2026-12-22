Title: libcamera 0.7.2-4.25: the Pixel 9 Pro XL's cameras

## What and why

The Pixel 9 Pro XL (komodo) needs its sensors known to libcamera, and its pictures had three faults the existing patches couldn't fix:

- **0058** the S5KGNK (main) and IMX858 (ultrawide, front, telephoto) sensor helpers (black levels and gain models measured on the phone), properties, and tuning files. Without it gains go out as raw codes and the ultrawide's AE can't settle.
- **0059** `LensShading` `colourR` / `colourB`: a colour shading the radial model can't describe (on the main camera the top and bottom come out about 5 % bluer and the sides redder), as two smooth 2-D terms for the red and blue gains, corrected in the GPU debayer. Files without them are unchanged.
- **0060** the GPU debayer reads all ten bits of packed RAW10. It read the high eight, and with the tone curve lifting dark gradients that showed as banded purple and yellow arcs. This affects every RAW10 camera, not only komodo's.
- **0061** a camera's own tuning file, `<model>-<bus>-<node>.yaml` (from its id), before the model's `<model>.yaml`: three of the phone's cameras are IMX858s behind different lenses with different shading. Other phones keep loading `<model>.yaml`.
- **0062** komodo's tuning: the main camera's colour shading and detail (noise reduction and sharpening chosen on A/B shots at 1x, 2x and 5x), and the ultrawide's and telephoto's own lens shading, fitted on flat fields.

## Device and build

- **Phone:** Pixel 9 Pro XL (komodo)
- **Kernel release (`uname -r`):** 7.3.0-rc6-omamobile-komodo-tfp
- **Packages changed, with versions:** libcamera 0.7.2-4.25

## Checks (no phone needed)

- [x] `tools/pr-check origin/main` passes
- [x] `tests/all` passes
- [ ] `tests/packages libcamera`: the package has no `test/all` (as before this change)
- [x] The package's `pkgrel` is bumped (4.25) and in the commit subject
- [x] Commits have area prefixes and bodies that say why; AI help is a `Co-Authored-By:` trailer, never a `Signed-off-by:`

## On the phone

- [x] I ran this on my own phone: built the package with `makepkg` on the phone and installed libcamera, libcamera-ipa, libcamera-tools and gst-plugin-libcamera with `pacman -U` (`pacman -Qkk libcamera libcamera-ipa`: no altered files). `cam -l` lists the four cameras; omacam streamed and took stills on all four (ultrawide 4024x3024, main 4072x3072 and 8160x6144, telephoto 4024x3024, front 3832x2736). The pycamera, qcam and lc-compliance parts were turned off for that build only, because pybind11 and qt6-tools weren't installable on the phone at the time; the PKGBUILD here is unchanged.
- What I did **not** test: other phones with this exact build (0060 and 0061 change paths they use: RAW10 unpacking and the tuning file lookup).
- [x] Nothing in this change writes outside slot B and `userdata`.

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
