# komodo Wi-Fi + Bluetooth board DT: kexec test (for the upstream PR)

DTB: zumapro-komodo-wifibt.dtb (sha256 211be4ca...), = upstream PR #454 board file (variant A2, passed)
+ Wi-Fi (pcie_1, BCM4390) + Bluetooth (uart18). Branch marksikorsky/linux-omamobile
claude/project-thread-e9z32x-wifi-bt (e453af137). Also in marksikorsky/omamobile
claude/project-thread-m7ssim test-artifacts/komodo-wifi-bt/.

Same procedure as variant A2 (TEST-RESULTS.md in ../komodo-board/):
1. Add the live /memory@* nodes to the DTB (as for A2), keep chosen bootargs (gs_decon.stage=1).
2. Mask for the kexec boot: AoC, modem, fp, idle-power (as A2). Leave NetworkManager/bluetooth on.
3. kexec the running kernel's Image (it has the same brcmfmac/hci_bcm BCM4390 code) with this DTB.
4. Keep USB networking as the way back in; Wi-Fi is under test.

Checks (save dmesg + journal):
- W1 lspci shows 14e4:4438; brcmfmac loads brcmfmac4390b1-pcie firmware, wlan0 exists
- W2 Wi-Fi associates to the home network and SSH over Wi-Fi works; ping/iperf or a download for ~1 min
- B1 hci0 present, `bluetoothctl power on` ok, `bluetoothctl scan on` sees devices
- S1 up >= 15 min, no watchdog reset, no oops (dmesg)
- S2 `tools/phone-smoke` report (save as phone-smoke-wifibt.txt, no identifiers)
- R  reboot back to the normal slot-B boot; unmask services

If it hangs (watchdog reset like tries 2/5): the bootreason + pstore/journal of the try. Next bisect step
would be Bluetooth-only (pcie_1 disabled) vs Wi-Fi-only.
