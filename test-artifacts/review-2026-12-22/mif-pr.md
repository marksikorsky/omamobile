Title: clk: samsung: acpm: Let user space set the memory interface and bus rates

## What and why

On zumapro nothing in this kernel asks ACPM for a MIF or INT rate, so both stay where the bootloader left them: MIF at 2028 MHz on the Pixel 9 Pro XL (komodo), with the panel off too. Stock lowers them through devfreq.

This adds two module parameters to clk-acpm, `mif_khz` and `int_khz`, that send a rate to the firmware and read the firmware's rate back, for an idle policy in user space until there is a devfreq driver. A write before the clocks are registered is ignored, so a command-line option can't fail the module's load.

The user is `omamobile-komodo-idle-power` in omamobile/omamobile#1537 (omamobile-device-komodo), which lowers MIF while every panel is off. Without this commit that service does nothing on an upstream kernel.

## Testing

Kernel `7.3.0-rc6-omamobile-komodo-mif+` built from this branch (upstream 65a31966a + this commit), with the board DTB from #454 (the base has no komodo board file), booted normally from slot B through the bootloader; rolled back afterwards.

- `/sys/module/clk_acpm/parameters/mif_khz` and `int_khz` present.
- `omamobile-komodo-idle-power` switches MIF by itself: panel off 421000 kHz, on 2028000, off again 421000; each value reads back.
- phone-smoke below: boot, storage guard, kernel health (no oops/BUG), display, GPU, touch, keys, battery, thermal ok. What's not ok or skipped is what #454's tree doesn't have yet (AoC sound card, cameras, Wi-Fi, Bluetooth, sensors).
- Power: the 55 mA figure in the commit message is from the earlier phone kernels that have carried this code (panel off, on battery, three runs each way). This run was on USB power with the battery full (−223 mA at 421 MHz vs −214 mA at 2028 MHz), which says nothing about the saving, so I haven't re-measured it on this exact base.
- `kernel-pr-check`: checkpatch --strict clean, policy ok; clang W=1 build clean.

<details><summary>tools/phone-smoke</summary>

### phone-smoke: unknown

Kernel `7.3.0-rc6-omamobile-komodo-mif+`, tools at `unknown`, 2026-12-22T17:08Z.

| Check | Result | Detail |
| --- | --- | --- |
| boot (required) | ok | kernel 7.3.0-rc6-omamobile-komodo-mif+, slot b, up 208s |
| storage guard (required) | ok | 62 partitions; only userdata and slot b's boot images writable |
| root (required) | ok | ext4 on userdata, 208G free |
| kernel health (required) | ok | no oops or BUG; 1 WARN, 19 error lines in dmesg (17 known, 2 new) |
| new dmesg errors | not ok | systemd[N]: bpf-restrict-fs: Failed to load BPF object: No such process x1; gs-decon N: unexpected scanout size N (source N) x1 |
| systemd units | not ok | failed: omamobile-aoc.service |
| first boot units | skip | the first boot isn't in the journal (no omamobile-firstboot run found) |
| USB gadget (required) | ok | bound to 11210000.usb |
| display | ok | card0-Unknown-1 connected, 1344x2992 |
| GPU | ok | render node on panthor |
| session (required) | ok | Hyprland and the Omarchy shell running |
| lock | ok | PAM file present (the shell didn't answer lock status) |
| touch | ok | Synaptics TouchComm Touchscreen |
| buttons | ok | gpio-keys |
| Wi-Fi | skip | no wireless interface |
| Bluetooth | skip | no controller |
| battery | ok | 99% Full, 31 °C |
| sound cards | skip | none |
| sensors | skip | no sensor proxy |
| cameras | not ok | libcamera lists none (or a camera app holds them) |
| thermal | ok | hottest zone 38 °C |

Packages: hyprland 0.57.0-3.7, libcamera 0.7.2-4.25, mesa 1:26.2.4-1.4, omacam 0.3.3-1, omamessages 0.2.2-1, omamobile-apps 0.2.4-1, omamobile-device-komodo 0.0.12-1, omamobile-fingerprint 0.1.23-1, omamobile-firstboot 0.1.9-1, omamobile-gnss 0.2.12-1, omamobile-install-link 0.1.1-1, omamobile-keyring 20261026-1, omamobile-mirror 0.1.2-1, omamobile-modem 0.1.29-1, omamobile-modem-sit 0.3.55-1, omamobile-omarchy 0.1.60-1, omamobile-owl-widgets 0.1.3-1, omamobile-sensors 0.2.3-1, omamobile-settings 0.1.6-1, omamobile-shell 0.2.177-1, omamobile-voice 0.1.1-1, omaphone 0.2.3-1, omarchy 4.5.0-3, omatel-agent 0.2.4-2, quickshell 0.3.2.r7.g2b4501a-15
</details>

🤖 Generated with [Claude Code](https://claude.com/claude-code)
