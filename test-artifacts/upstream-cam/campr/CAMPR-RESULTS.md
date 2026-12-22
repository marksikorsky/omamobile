# CAMPR: the upstream camera PR kernel on komodo, kexec, 2026-12-21

Kernel: marksikorsky/linux-omamobile claude/project-thread-pulvj0-cameras 222688223 (tree =
8d7df9d52), the phone's tfp config, localversion -omamobile-komodo-campr; its own
zumapro-komodo.dtb + live /memory; build-11 vendor ramdisk; kexec from tfp #2 with the
fingerprint service masked; modem, AoC, idle-power masked; userspace libcamera 0.7.2-4.25,
omacam e695abf.

- cam -l: all four cameras (main 4-003d, UW 1-001a, tele 0-0033, front 2-001a).
- `cam -c N -s role=viewfinder,width=2016,height=1512 --capture=3`, 10 starts per camera: 40/40.
- HANG 1: `cam -c 1 --capture=3` with cam's default configuration (full 8160x6144 frame):
  CMA allocation of 49152 pages fails (-16) and within a few starts the phone hangs and the
  watchdog resets it (dmesg-campr-cam-default-hang.txt; the last lines are the CMA failures).
- HANG 2: omacam script (0.5x, 1x, 2x, ...): the UW and main previews start, main 2032x1536
  then 4080x3072 (the zoomed preview) stream; at the stop of the 4080x3072 stream the LoCH
  reports activity 0x3 (0x1 at the clean stops), 31 dropped frames and one missing frame end,
  and the next start (the 50 MP still at 2x) hangs the phone: watchdog reset
  (dmesg-campr-omacam-hang.txt). The same sequence runs without a hang on the tfp kernel (the
  camera stack of 2026-12-21, which carries the LoCH stop fix as it is on the phone).
- After the resets: normal tfp #2 boot, fingerprint unmasked, 4 cameras, modem ONLINE, GPU.
So the PR kernel streams all four cameras, but its LoCH stop handling does not cover the
zoomed-preview -> 50 MP still switch, and a full-frame request that fails in CMA wedges it too.
