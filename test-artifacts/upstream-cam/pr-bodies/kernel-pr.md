Title: Pixel 9 Pro XL (komodo): the four cameras

Depends on:
- #454 (the komodo board), which this branch is on;
- #327, W4HO's six zumapro camera commits (PMU PHY control, the S2MPG14/15 GPIO blocks and their binding, the ISP-FE sysreg binding, the zumapro camera receiver), carried here unchanged;
- #272, Nate's IMX787 variant of the imx386 driver and the ak7375 standby wait, carried here with one conflict resolved: the IMX712, merged since #272 was opened, becomes a variant like the IMX787.

Once those merge, the rest of this branch is komodo's own.

## What and why

The Pixel 9 Pro XL has four cameras, all on C-PHY into the zumapro CSIS that Lef's driver already handles:

| Camera | Sensor | Bus | CSIS link |
|---|---|---|---|
| main | Samsung S5KGNK (0x08ef) | HSI2C5 0x3d | 0, three trios |
| ultrawide | Sony IMX858 | HSI2C2 0x1a | 1, three trios |
| telephoto (5x, folded) | Sony IMX858 | HSI2C1 0x33 | 2, two trios |
| front | Sony IMX858 | HSI2C3 0x1a | 6, three trios |

- **imx386: the IMX858** on Nate's variant scheme: chip ID 0x0858, C-PHY, gain 1024 / (1024 - code) (measured, 960 is 16x). The front and telephoto modules power up in their own stock orders, so they get their own compatibles (`google,komodo-imx858-front`, `-tele`) with per-rail waits; the telephoto also has an AF/OIS controller reset and a streaming pin state. Its data file is for three trios and it has two wired, so the driver sets `csi_lane_mode`; it looks through a prism, so `sony,horizontal-flip` mirrors the readout back (the Bayer order follows). A `lens-focus` actuator is powered while the sensor streams.
- **s5kgn1: the S5KGNK**, in stock's power-up order, with an optional OIS motor supply.
- **ak7375:** `omamobile,powered-with-sensor` leaves the lens's power to its sensor (on komodo the lens supplies feed the whole module, and libcamera holds the lens open), and a refused position write is retried.
- **gs201-csis:** a stop that caught a frame half-written left the zumapro LoCH stuck (about one camera switch in six), and every later stream got no frames until a reboot. Abort the LoCH while it's enabled and stop it before the link.
- **clk / dts: PERIC0 USI1** (the telephoto's I2C bus) and **CSIS link 2**, disabled in zumapro.dtsi.
- **zumapro-komodo:** the cameras, their power (the SLG51002 camera PMIC and RT6160 buck-boost on HSI2C4 next to the torch, the S2MPG15's LDO12 and GPIOs, the S2MPG14's GPIOs) and lenses.

The sensors' initialisation and mode tables are data files the owner builds from their own phone's camera HAL (`tools/extract-camera-data` in omamobile), as for the other Pixels; nothing of Google's is in this branch.

## Testing

On my Pixel 9 Pro XL, this branch's kernel and its own zumapro-komodo.dtb (one commit before the rebase onto #454's latest push, which only lowered the charger's PPS range) booted normally from slot B (the phone's usual images written back afterwards), with libcamera 0.7.2-4.25 (omamobile #1539) and omacam (omacam #16):

- `cam -l` lists the four cameras. Ten starts of each at 2016x1512 through libcamera, 40 of 40 streamed: that run was the same kernel started by kexec, the day before.
- The main camera's full 8160x6144 mode with plain `v4l2-ctl --stream-mmap=3 --stream-count=10`: 3 of 3 runs, no errors (frame starts 11, written 11).
- omacam 0.5x, 1x, 2x, 3x, 5x and the front camera with a photo at each (2x and 3x from the 50 MP mode): 3 of 3 runs, six pictures each, no stuck stream across the switches.
- `tools/phone-smoke` below: display, GPU and the four cameras are fine. Wi-Fi, Bluetooth, sound and the AoC aren't in this board file yet (they are other pull requests), so those rows are skipped and the `omamobile-aoc` unit fails.

What I did **not** test: the telephoto's autofocus and OIS (its controller has no driver; the lens sits where the module parks it), the other phones that use imx386, s5kgn1 and ak7375 (the IMX858 and S5KGNK are new variants and `omamobile,powered-with-sensor` is opt-in; the ak7375 retry and the gs201-csis stop order run for them too and were only run on komodo).

Builds: `W=1` clean for the touched drivers, `checkpatch --strict` clean, `dt_binding_check` for the three touched bindings and `dtbs_check` for zumapro-komodo.dtb clean.

<details>
<summary><code>tools/phone-smoke</code> report</summary>

### phone-smoke: unknown

Kernel `7.3.0-rc6-omamobile-komodo-campr`, tools at `unknown`, 2026-12-22T13:54Z.

| Check | Result | Detail |
| --- | --- | --- |
| boot (required) | ok | kernel 7.3.0-rc6-omamobile-komodo-campr, slot b, up 230s |
| storage guard (required) | ok | 62 partitions; only userdata and slot b's boot images writable |
| root (required) | ok | ext4 on userdata, 208G free |
| kernel health (required) | ok | no oops or BUG; 0 WARN, 11 error lines in dmesg (10 known, 1 new) |
| new dmesg errors | not ok | systemd[N]: bpf-restrict-fs: Failed to load BPF object: No such process x1 |
| systemd units | not ok | failed: omamobile-aoc.service |
| first boot units | skip | the first boot isn't in the journal (no omamobile-firstboot run found) |
| USB gadget (required) | ok | bound to 11210000.usb |
| display | ok | card0-Unknown-1 connected, 1344x2992 |
| GPU | ok | render node on panthor |
| session (required) | ok | Hyprland and the Omarchy shell running |
| lock | ok | PAM file present, the shell can lock (passwordPam true, locked true) |
| touch | ok | Synaptics TouchComm Touchscreen |
| buttons | ok | gpio-keys |
| Wi-Fi | skip | no wireless interface |
| Bluetooth | skip | no controller |
| battery | ok | 95% Full, 34 °C |
| sound cards | skip | none |
| sensors | skip | no sensor proxy |
| cameras | ok | 4 listed by libcamera |
| thermal | ok | hottest zone 55 °C |

Packages: hyprland 0.57.0-3.7, libcamera 0.7.2-4.25, mesa 1:26.2.4-1.4, omacam 0.3.3-1, omamessages 0.2.2-1, omamobile-apps 0.2.4-1, omamobile-device-komodo 0.0.12-1, omamobile-fingerprint 0.1.23-1, omamobile-firstboot 0.1.9-1, omamobile-gnss 0.2.12-1, omamobile-install-link 0.1.1-1, omamobile-keyring 20261026-1, omamobile-mirror 0.1.2-1, omamobile-modem 0.1.29-1, omamobile-modem-sit 0.3.55-1, omamobile-omarchy 0.1.60-1, omamobile-owl-widgets 0.1.3-1, omamobile-sensors 0.2.3-1, omamobile-settings 0.1.6-1, omamobile-shell 0.2.177-1, omamobile-voice 0.1.1-1, omaphone 0.2.3-1, omarchy 4.5.0-3, omatel-agent 0.2.4-2, quickshell 0.3.2.r7.g2b4501a-15

</details>


🤖 Generated with [Claude Code](https://claude.com/claude-code)

https://claude.ai/code/session_01XgCRJ5D4N1heTmKDjjihH7
