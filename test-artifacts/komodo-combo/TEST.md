# komodo combo DT: one normal slot-B boot for all pending upstream PRs

zumapro-komodo-combo.dtb (sha256 cf360739...) = upstream-style board file with every pending PR on top:
#454 board, #455 NFC, #456/#457 fingerprint, Wi-Fi+BT (fork claude/project-thread-e9z32x-wifi-bt),
speaker amplifiers (fork ...-sound), with omamobile's overlays applied: modem-cpif and the new
aoc-sound (AoC sound card, fork omamobile claude/project-thread-e9z32x-device-komodo).
Kernel tree: linux-omamobile local branch combo-test. zumapro-komodo-combo-base.dtb = before overlays.
No camera nodes: cameras are not part of this test (the camera thread has its own PR).

Normal boot, not kexec (AoC needs Trusty; BCM4390 hangs after kexec):
1. Back up the current vendor_kernel_boot_b (rollback = tfp #2's vkb_b).
2. Build vkb_b = current vkb_b with this DTB (keep the ramdisk/bootconfig). Keep the tfp #2 kernel.
   Check first: the tfp kernel's clk-zumapro has the HSI0 USI1 clocks with IDs 33-37
   (CLK_GOUT_HSI0_USI1_IP = 36, _PCLK = 37) as Luisyr's patch; otherwise spi19 gets wrong clocks.
3. Reboot to slot B.

Checks (save dmesg + journal; no identifiers):
- W  lspci 14e4:4438, wlan0 associates, SSH over Wi-Fi works, ~1 min of traffic
- B  hci0 up, bluetoothctl power on + scan sees devices
- S  card "google,komodo-aoc-snd-card" appears after the AoC start; both speakers play
     (short quiet tone through HiFi, top then bottom; no loud sounds at night) and the
     protection firmware loads on both amps (as package 0.0.12 does)
- N  nfc0 present, card read if possible
- F  fingerprint unlock (Mark) or at least qfp-daemon sees the sensor
- T  touch, keys, torch, haptics, GPU 150-723 MHz, charger
- P  tools/phone-smoke report, save as phone-smoke-combo.txt
- R  restore vkb_b (rollback) and reboot back to tfp #2
