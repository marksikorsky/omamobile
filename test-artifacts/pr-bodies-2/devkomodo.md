## What and why

The device package the Pixel 9 Pro XL (komodo) runs daily, omamobile-device-komodo 0.0.12, on current main. It builds on the first-light descriptor of #567 and #914 and extends #914's package. It includes:

- descriptor, USB networking, root-ready
- the guarded GPU start (Panthor up to 723 MHz)
- idle power: stop black frames while the panel is off, ASPM L1 on the Wi-Fi link
- haptics for feedbackd, and the NFC sleep hook
- the modem data bring-up (calls and SMS are out of scope), and the AoC start
- the speakers through Cirrus' protection firmware (UCM HiFi profile, WirePlumber rules), plus the factory speaker calibration script (installed, not enabled)

device/komodo: the AoC sound card overlay (aoc-sound.dtso, from Luisyr's komodo card, never sent as a PR) is selected next to modem-cpif, as the Pixel 7 Pro does. The amplifiers are in the linux-omamobile sound PR, and the vendor command line takes gs_decon.stage=1 (the KMS stage without a DSI path hung this phone).

No firmware, captures or identifiers: protection firmware, AoC and modem files are the owner's own, from the stock image.

## Device and build

- **Phone:** Pixel 9 Pro XL (komodo)
- **Kernel release (`uname -r`):** 7.3.0-rc6-omamobile-komodo-tfp
- **Packages changed, with versions:** omamobile-device-komodo 0.0.12 (new here; renumber as you like)

## Checks (no phone needed)

- [x] `tools/pr-check` passes
- [x] `tests/all` passes, except "says why missing gpgv is refused", which fails on my build box for its PATH layout (also on main); unrelated
- [x] the package's own tests pass
- [x] Area prefix, AI help as a trailer, my own Signed-off-by

## On the phone

- [x] The phone runs this package (0.0.12) daily; the report below is from a normal boot of the upstream-style board DT with the aoc-sound overlay: card google,komodo-aoc-snd-card up, protection firmware on both amplifiers
- [x] What I did **not** test: the modem with the upstream-style board DT (its node comes with the modem PRs, so the modem unit fails in that test boot); system sleep
- [x] Nothing writes outside slot B and `userdata`; the speaker calibration only reads persist (read-only under the storage guard)

<details>
<summary><code>tools/phone-smoke</code> report</summary>

### phone-smoke: unknown

Kernel `7.3.0-rc6-omamobile-komodo-tfp`, tools at `unknown`, 2026-12-21T23:17Z.

| Check | Result | Detail |
| --- | --- | --- |
| boot (required) | ok | kernel 7.3.0-rc6-omamobile-komodo-tfp, slot b, up 230s |
| storage guard (required) | ok | 62 partitions; only userdata and slot b's boot images writable |
| root (required) | ok | ext4 on userdata, 209G free |
| kernel health (required) | ok | no oops or BUG; 1 WARN, 87 error lines in dmesg (64 known, of them ASoC no backend DAIs (PipeWire probe) x1, 23 new) |
| new dmesg errors | not ok | brcmfmac: brcmf_chip_sysmem_ramsize: N: SYSMEM reports N bytes, using N x2; N N: error -ENODEV: no device tree node x2; N N: brcmf_c_set_joinpref_default: Set join_pref error (N) x2 |
| systemd units | not ok | failed: omamobile-komodo-modem-boot.service |
| first boot units | skip | the first boot isn't in the journal (no omamobile-firstboot run found) |
| USB gadget (required) | ok | bound to 11210000.usb |
| display | ok | card0-Unknown-1 connected, 1344x2992 |
| GPU | ok | render node on panthor |
| session (required) | ok | Hyprland and the Omarchy shell running |
| lock | ok | PAM file present, the shell can lock (passwordPam true, locked true) |
| touch | ok | Synaptics TouchComm Touchscreen |
| buttons | ok | gpio-keys |
| Wi-Fi | ok | wlp1s0 on brcmfmac, link up |
| Bluetooth | ok | hci0, powered true |
| battery | ok | 100% Charging, 36 °C |
| sound cards | ok | googlekomodoaoc |
| sensors | ok | Accelerometer AmbientLight Proximity |
| cameras | not ok | libcamera lists none (or a camera app holds them) |
| thermal | ok | hottest zone 44 °C |

Packages: hyprland 0.57.0-3.7, libcamera 0.7.2-4.25, mesa 1:26.2.4-1.4, omacam 0.3.3-1, omamessages 0.2.2-1, omamobile-apps 0.2.4-1, omamobile-device-komodo 0.0.12-1, omamobile-fingerprint 0.1.23-1, omamobile-firstboot 0.1.9-1, omamobile-gnss 0.2.12-1, omamobile-install-link 0.1.1-1, omamobile-keyring 20261026-1, omamobile-mirror 0.1.2-1, omamobile-modem 0.1.29-1, omamobile-modem-sit 0.3.55-1, omamobile-omarchy 0.1.60-1, omamobile-owl-widgets 0.1.3-1, omamobile-sensors 0.2.3-1, omamobile-settings 0.1.6-1, omamobile-shell 0.2.177-1, omamobile-voice 0.1.1-1, omaphone 0.2.3-1, omarchy 4.5.0-3, omatel-agent 0.2.4-2, quickshell 0.3.2.r7.g2b4501a-15

</details>

🤖 Generated with [Claude Code](https://claude.com/claude-code)
