# #466 item 3: panel lit at MIF 421 MHz for 30 s (2026-12-23 20:07-20:08Z, tfp #2, on the Mac's USB)

Panel on with `dpms enable` (lock screen, 60 Hz, `trigger_masked 0`: the DECON scans every TE). 30 s at the service's rate (2028000), then omamobile-komodo-idle-power stopped (it would put 2028000 back within a second), `mif_khz` 421000 for 30 s, back to 2028000, service started, panel off -> 421000 again by the service.

**gs-decon has no underrun counter** in this kernel: no underrun interrupt is enabled or counted, no debugfs dump at run time, and INT_PEND_EXTRA is printed only at probe in the debug stages (no devmem on the phone to read it). What it does count, from `/sys/devices/platform/soc/19470000.display-controller/stats`:

| window | mif_khz | frame_start / frame_done | flips | flip_timeouts | flips_late |
|---|---|---|---|---|---|
| 30 s, service | 2028000 | +1802 / +1802 | +4 | 0 | 0 |
| 30 s, forced | 421000 | +1802 / +1802 | +1 | 0 | 0 |

At 421 MHz every frame started was also done (60.07 Hz, same as at 2028), no flip timeouts or late flips, no decon/dsim/drm message in dmesg. The content was static (one flip), so this checks the panel scan at 421 MHz, not heavy composition. An underrun proper needs either the DECON's underrun interrupt counted in gs-decon or reading INT_PEND_EXTRA (0x74) during the window.

Temperatures during it: battery 35.7 °C, SoC 44-46 °C; charge 81 %.
