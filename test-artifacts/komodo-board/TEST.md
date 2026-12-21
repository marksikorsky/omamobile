# komodo board DTB test (for the upstream board PR)

Files here:
- `zumapro-komodo.dtb`: the board file proposed for upstream (patches/0001-0002, on upstream omamobile 03ca262b0).
- `zumapro-komodo-test-wifi.dtb`: the same DTB + `komodo-test-wifi.dtbo` (TEST ONLY: Wi-Fi node as in build 11, so SSH over Wi-Fi keeps working). Use this one on the phone.

## How
Kernel: the running build 11 Image (7.3.0-rc6-omamobile-komodo+ #11), same initramfs and cmdline.
kexec with `zumapro-komodo-test-wifi.dtb` (no flashing). If it does not come back in ~3 min, the phone reboots into slot B as now (or Mark's Power+Vol-down).
Note: kexec passes the DTB's own bootargs only if you use --reuse-cmdline / your usual cmdline; keep `gs_decon.stage=1` in it (the board's bootargs have it).

## What the PR claims (check each, write down yes/no + one line of evidence)
1. Boots to root on UFS; `cat /proc/device-tree/model` = Google Pixel 9 Pro XL; survives >= 120 s (watchdogs).
2. Screen: console/desktop updates on the panel (simpledrm + gs_decon stage 1).
3. Touch works (syna,s3908 on spi20; reset held via usi2_hsi0 pinctrl, new vs build 11).
4. Keys: power, vol up/down events (evtest).
5. USB gadget networking up after boot.
6. GPU: panthor probes, devfreq lists 150..723 MHz.
7. AoC boots (aoc-komodo.bin), sensors via USF as before.
8. Torch: /sys/class/leds/*torch* brightness 1 lights it.
9. Haptics: cs40l26 probes, a short FF rumble works (values now in the board file: f0 130 Hz, ReDC 13 ohm, boost 11 V/2.5 A).
10. USB-C: max77779-tcpc probes; with Samsung PD charger negotiates 9 V (tcpm log / input_current_limit 2200000).
11. Gauge: max77779-fg probes; model loaded only on POR (no POR expected → just "model present, not loaded" is fine); capacity reads sane.
12. Charger: probes, constant_charge_voltage 4480000 at room temp, constant_charge_current <= 2471000.
Not in this DTB on purpose (expect missing): BT, modem/data, GNSS, cameras, speakers/AoC sound card, NFC, fingerprint.

Then reboot back to the normal slot-B boot.
