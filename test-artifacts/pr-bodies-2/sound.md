## What and why

The speaker amplifiers of the Pixel 9 Pro XL (komodo): two Cirrus Logic CS35L41 on HSI0's USI1 (stock's spi_19).

1. dt-bindings: clock: google,zumapro: Add the HSI0 USI1 clocks
2. clk: samsung: zumapro: Add the HSI0 USI1 clocks
3. arm64: dts: exynos: google: zumapro: Add HSI0's USI1 and its SPI controller (disabled by default)
4. arm64: dts: exynos: google: zumapro-komodo: Add the speaker amplifiers

As on the Pixel 7 Pro, the board file describes the amplifiers only; the AoC sound card and the amplifiers' TDM slots come from an overlay in omamobile (device/komodo/overlays/aoc-sound.dtso, in the omamobile-device-komodo PR), since the card has no binding yet.

Based on Luisyr's komodo patches, which were never sent as a pull request; each commit says so.

Depends on #454 (board file). The new zumapro USI1 clocks follow the USI2-USI4 layout of the same CMU and don't change any other board.

## Device and build

- **Phone:** Pixel 9 Pro XL (komodo)
- **Kernel release:** 7.3.0-rc6-omamobile-komodo-tfp, with this board file plus the other pending komodo DT changes in vendor_kernel_boot_b, normal boot

## Checks

- [x] `tools/kernel-pr-check` passes; checkpatch --strict 0 warnings
- [x] W=1 LLVM build of clk-zumapro clean; komodo DTB passes dtbs_check, and the sound overlay applies to it
- [x] AI help is an `Assisted-by:` trailer; I signed off

## On the phone

- [x] Both amplifiers probe on spi19 and load the protection firmware (top and bottom); the AoC card google,komodo-aoc-snd-card comes up with them on TDM 0
- [x] The phone's daily kernel plays through both speakers with the same amplifier description
- [x] What I did **not** test: listening to this exact test boot (it ran at night); other zumapro boards
- [x] Nothing here writes outside slot B and `userdata`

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
