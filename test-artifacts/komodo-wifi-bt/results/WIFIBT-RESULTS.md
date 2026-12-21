# komodo Wi-Fi + Bluetooth DTB: kexec test, 2026-12-21

DTB zumapro-komodo-wifibt.dtb (sha256 211be4ca…, checked) + the live /memory nodes
(ed2055a5…). Kernel: build 11 Image (7.3.0-rc6-omamobile-komodo+ #11, sha dacac7b3),
vkb13 vendor ramdisk + bootconfig, `kexec -c`, masks: modem, fp, AoC, idle-power;
NetworkManager and bluetooth left on. Source kernel: tfp #2 (normal slot-B boot) with the
fingerprint service masked (no storageproxyd/qfp-daemon running).

## Result: not verifiable over kexec

| Try | DTB | Before kexec | Outcome |
|---|---|---|---|
| 1 | wifibt | Wi-Fi/BT up in tfp | watchdog reset ~3 s into boot; last kernel line `brcmfmac 0000:01:00.0: BCM4390 rev 5: PFM kickstart set` (journal-try1-kernel.txt) |
| 2 | wifibt | bluetooth/NetworkManager stopped, hci_uart and brcmfmac unloaded | watchdog reset ~3 s; last line `gs201-pcie 13120000.pcie: link up on try 1` (journal-try2-kernel.txt) |
| 3 | wifibt with pcie_1 + its PHY disabled (BT only) | same as 2 | boots; hci0 registered, but `command 0xfc18 tx timeout`, baud change and reset fail (-110): BT chip does not answer (dmesg-btonly-kernel.txt, phone-smoke-btonly.txt) |

The bootloader reason after tries 1, 2 and after the reboot out of try 3 is `watchdog, apc, early`.

- W1: lspci shows 14e4:4438 only in the normal boot; in the kexec boots the system resets
  during brcmfmac/PCIe bring-up, before wlan0 appears. W2: not reached.
- B1: fails in the BT-only kexec boot (UART commands time out). On the BCM4390 the BT side
  appears to need the chip brought up via the Wi-Fi/PCIe side, so a BT-only bisect is not
  meaningful.
- S1/S2: no stable kexec boot with Wi-Fi to run them on.

The same pattern is in the older board tries: with the build-11 Wi-Fi node
(zumapro-komodo-test-wifi.dtb, whose pcie_1 node is identical to this DTB's) try 2 died
right after brcmfmac/panthor and try 3 at the PCIe PHY. The variants that passed over kexec
(A, A2, A3) had no Wi-Fi. So the hang is the kexec path (PCIe/BCM4390 after a kexec), not
the new nodes: diffing against the live DT of the working tfp boot, every Wi-Fi/BT node
and pin group (pcie_1, uart18/bluetooth, bt-power, bt-host-wake, bt-ble-dbo, the two
wakeup pinctrls) is present and enabled there too, and Wi-Fi and BT work in that boot.

## To verify for real
A normal boot with this DT in vendor_kernel_boot_b (with the matching kernel), then W1, W2,
B1, S1, S2. That is a slot-B flash, not done here.

Return: normal reboot, fingerprint unmasked, another reboot: tfp #2, omamobile-fp
`stage bridge running`, one storageproxyd, fprintd lists right-index-finger, Wi-Fi and hci0 up.
