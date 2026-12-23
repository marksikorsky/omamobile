# #460 clock change: one normal slot-B boot (with rollback)

Derek (12-23): the HSI0 USI1 gates must not switch on the Pixel 9a, so they are now read-only gates (like USI4), trusting that the bootloader leaves them on. A boot answers whether they are on: if one is off, the clock won't enable and the amplifiers won't probe.

Branch: marksikorsky/linux-omamobile claude/project-thread-e9z32x-sound-v2 (ee051be48) = #454 (497a8b8cd) + the four #460 commits. The clock driver is built in, so this needs a kernel built from it. DTB: from the same tree (zumapro-komodo.dtb has the amps), plus device/komodo's aoc-sound overlay as usual, or the combo-style DTB if easier; normal bootloader boot from slot B, vendor_boot cmdline as the phone's own is fine (say which).

Collect (into this folder, results/):
1. uname -r; /sys/kernel/debug/clk/clk_summary lines for zumapro_gout_hsi0_usi1_source/_ip/_pclk and zumapro_dout_hsi0_usi1 (enable count, rate).
2. dmesg | grep -i -e cs35l41 -e spi19 -e 111c0000 -e usi1: both amps (amp_top, amp_bottom) probed, protection firmware loaded.
3. Sound card present (/proc/asound/cards) if the overlay is applied; a short quiet tone only if people are awake (otherwise skip, say so).
4. tools/phone-smoke report.
Roll back to tfp #2 afterwards as usual.
