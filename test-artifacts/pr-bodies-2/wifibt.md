## What and why

Wi-Fi and Bluetooth for the Pixel 9 Pro XL (komodo), whose BCM4390 combo chip has Wi-Fi on pcie_1 and Bluetooth on the APM's UART:

1. wifi: brcmfmac: add the BCM4390 (Pixel 9 Pro XL): PCI 14e4:4438 with komodo's bring-up details (fixed RAM size, PFM kickstart for b0/b1, per-revision firmware names)
2. dt-bindings: net: bluetooth: brcm: Add the BCM4390
3. Bluetooth: hci_bcm: Add the BCM4390 (100 ms BT_REG_ON delay, as komodo's stock HAL)
4. arm64: dts: exynos: google: zumapro-komodo: Add Wi-Fi and Bluetooth

Based on Luisyr's komodo patches, which were never sent as a pull request; each commit says so.

**Overlap:** the same chip is in the open drafts #390 / #386 (David Smith, Pixel 11 Pro XL) and #418 / #423 (Ryan Saari, Pixel 10). Those were not tested on komodo, and this one was tested only on komodo. Happy to rebase onto whichever lands first and keep only the komodo bits (board nodes, the RAM size and PFM kickstart for rev 5).

Depends on #454 (board file).

## Device and build

- **Phone:** Pixel 9 Pro XL (komodo), BCM4390 rev 5 (b1)
- **Kernel release:** 7.3.0-rc6-omamobile-komodo-tfp, with this board file plus the other pending komodo DT changes (#455, #457, speaker amplifiers) in vendor_kernel_boot_b, normal boot

## Checks

- [x] `tools/kernel-pr-check` passes; checkpatch --strict no errors
- [x] W=1 LLVM build of brcmfmac and hci_bcm clean; komodo DTB passes dtbs_check
- [x] AI help is an `Assisted-by:` trailer; I signed off

## On the phone

- [x] lspci 14e4:4438, brcmfmac loads brcmfmac4390b1-pcie, wlan0 associates (-65 dBm), 20/20 router pings at ~5 ms
- [x] hci0 powers on, a scan finds 4 nearby devices
- [x] What I did **not** test: other BCM4390 phones; system sleep with Wi-Fi up (suspend is blocked by the modem on this phone for now). A kexec boot can't test this: the BCM4390 resets the phone when PCIe comes up after kexec, with these nodes or the daily ones.
- [x] Nothing here writes outside slot B and `userdata`

The smoke report's "not ok" lines come from this test boot, not from this change: the modem unit (the modem node is not in these board PRs) and cameras (no camera nodes in this test DT).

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
