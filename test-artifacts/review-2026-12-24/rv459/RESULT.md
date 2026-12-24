# #459 + #460 review boot (rv459, slot B, with rollback), 2026-12-24

Kernel `7.3.0-rc6-omamobile-komodo-rv459+` from the review merge (d76dc70d4), images
boot_b 68206b3b…, vendor_kernel_boot_b 898561ef… (DTB rv.dtb = build DTB + device/komodo
modem-cpif and aoc-sound overlays; vendor_boot_b untouched, d58f42e1…). Normal bootloader
boot from slot B; `k-rvrun` ran every step with a sync, then `k-rbguard` wrote tfp #2 back
(boot_b 82cad59b…, vendor_kernel_boot_b 018b9d08…, read back and checked) and rebooted.
Modem and fingerprint were masked for this boot. MACs, SSID and global IPv6 are redacted.

Steps (`steps.txt`): start 23:24:13, zones ok, Wi-Fi/BT 23:25:09, sound, thermal 23:26:38,
#450b 23:29:04, smoke 23:29:05, end 23:29:06 (phone time, UTC−3).

## #459 Wi-Fi / Bluetooth (`2-wifi-bt.txt`, `dmesg-wifi-bt-sound.txt`)

- lspci 14e4:4438; BCM4390 rev 5, `brcm/brcmfmac4390b1-pcie` loaded, firmware 27.10.1121.57.30.
- wlp1s0 associated (5 GHz, 160 MHz), 20/20 pings to the router, avg 2.9 ms.
- NetworkManager active at 23:24:06, wpa_supplicant at 23:24:09 (3 s later), about 6 s after
  the kernel started.
- `iw list` in the file (first 60 lines).
- gph3-4: pinmux `regulator-wlan-reg-on (GPIO UNCLAIMED) function wlan-reg-on-pins`; the
  pinconf line prints no values on this kernel, so the drive strength can't be read here.
- Bluetooth: hci0 powered; the 10 s scan listed 0 new devices (night, nothing advertising
  nearby is plausible, not checked further). `Failed to read codec capabilities (-22)` ×6 at probe.
- Known brcmfmac lines: `Set join_pref error (-52)`, p2p-dev add timeout (err -5),
  `Received unexpected monitor pkt` bursts.

## #460 sound (`3-sound.txt`)

- `zumapro_gout_hsi0_usi1_pclk`, `_source`, `_ip`, `zumapro_dout_hsi0_usi1` present
  (enable count 0 in Linux, hardware state Y, as #460 v2 expects with the bootloader leaving them on; rates 213 / 399.36 / 399.36 / 24.96 MHz).
- Both CS35L41 amps probe (spi1.0, spi1.1, B2), protection firmware v0.66.0 loads on both.
- **No `SPI transfer failed: -110`** anywhere in this boot's dmesg (0 lines).
- `/proc/asound/cards`: googlekomodoaoc. No sound was played (night).

## phone-smoke (`6-phone-smoke.txt`)

All required rows ok; Wi-Fi, Bluetooth, sound card, sensors ok. Not ok: "cameras: libcamera
lists none" (this kernel has no camera nodes) and "new dmesg errors" (aoc_incall alloc ×2,
brcmfmac SYSMEM ×2). 1 WARN: the known `power_supply_unregister` one from the #450b rmmod.
