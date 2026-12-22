# MIF-PR: normal slot B boot (2026-12-22)

Kernel `7.3.0-rc6-omamobile-komodo-mif+` (branch mif-pr, upstream 65a31966a + clk-acpm `mif_khz`/`int_khz`), DTB from #454 (no Wi-Fi, sound, AoC or cameras in that tree). Booted from slot B through the bootloader, reached over USB. A rollback guard was armed; fingerprint and modem units were masked for the test.

## Results

- `/sys/module/clk_acpm/parameters/` has `mif_khz`, `int_khz` (plus the GPU max params). Boot values: mif 421000, int 356000.
- omamobile-komodo-idle-power starts and logs "memory interface: 421000 kHz while every panel is off, 2028000 kHz otherwise".
- DPMS toggle: off → mif 421000; on → 2028000; off again → 421000. Read back each time.
- Screen-off battery current, 40 s average, **on USB power, battery Full** (not a power comparison): mif 421 MHz −223 mA, mif 2028 MHz −214 mA. The difference is inside the noise of USB charging.
- phone-smoke (phone-smoke-mif.txt): boot, storage guard, root, kernel health (no oops/BUG), USB gadget, display, GPU, session, touch, buttons, battery, thermal ok. Not ok/skip only for things absent from the #454 tree: omamobile-aoc (no sound card), cameras, Wi-Fi, Bluetooth, sound, sensors. New dmesg lines: gs-decon "unexpected scanout size" and systemd bpf-restrict-fs (both unrelated to clk-acpm).

## Rollback

boot_b 82cad59b and vendor_kernel_boot_b 018b9d08 written back, guard disabled and moved aside, units unmasked. tfp #2 verified after reboot: fp bridge active with one storageproxyd, CP ONLINE, 4 video nodes, GPU, idle-power (mif 421000), AoC, Wi-Fi, no failed units.
