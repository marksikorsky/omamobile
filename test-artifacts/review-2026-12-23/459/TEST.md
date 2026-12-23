# #459 + #460 review changes: ONE normal slot-B boot (with rollback)

This replaces the separate #460 boot (../460/TEST.md): the same boot also checks #459.

Branch (TEST ONLY, never a PR): marksikorsky/linux-omamobile `claude/project-thread-e9z32x-wifi-sound-test`
= #454 (497a8b8cd) + #459 v2 (WL_REG_ON drive strength 2 -> 0, as Google's zuma-caimito-wlan.dtsi)
+ #460 v2 (HSI0 USI1 gates read-only, trusting the bootloader leaves them on).
The clock driver is built in, so build Image + modules + zumapro-komodo.dtb from this branch
(same config as the earlier combo test). Add device/komodo's aoc-sound overlay as usual.
Normal bootloader boot from slot B; say which vendor_boot cmdline was used.

Collect into ./results/:
1. uname -r.
2. Wi-Fi (#459): lspci shows 14e4:4438; dmesg | grep -i brcmf (b1 firmware loaded);
   wlan0 associates; 20 pings to the router; /sys/kernel/debug/pinctrl/*/pinconf-pins or
   pinmux line for gph3-4 if available. Bluetooth: hci0 up, `bluetoothctl --timeout 10 scan on` finds devices.
3. Sound (#460): /sys/kernel/debug/clk/clk_summary lines for zumapro_gout_hsi0_usi1_source/_ip/_pclk
   and zumapro_dout_hsi0_usi1 (enable count, rate); dmesg | grep -i -e cs35l41 -e spi19 -e 111c0000 -e usi1
   (both amps probe, protection firmware loads); /proc/asound/cards. Short quiet tone only if people are awake.
4. tools/phone-smoke report.
Roll back to tfp #2 afterwards as usual. No thermal/load work here.
