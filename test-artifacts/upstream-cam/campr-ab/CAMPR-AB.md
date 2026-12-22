# CAMPR-AB / CAMPR-MIF: where the camera PR kernel hangs, 2026-12-21/22

Kernels: tfp #2 (the phone's kernel) and campr (camera PR branch 222688223), both started the
same way where noted (kexec, fingerprint/modem/AoC/idle-power masked, gs_decon.stage=1).
omacam e695abf, libcamera 0.7.2-4.25.

| test | kernel | how | result |
|---|---|---|---|
| D | tfp, normal boot | `cam -c 1 --capture=3` (default 8160x6144) x5 | 5x CMA alloc failed, "Failed to start camera session", no hang |
| - | tfp, normal boot | omacam 0.5x -> 1x -> 2x (photo at each) x3 | 9 photos, no hang |
| A | tfp via kexec (DT with Wi-Fi PCIe and BT UART disabled) | same omacam script x3 | 9 photos, no hang |
| A (1st try) | tfp via kexec, its full DT | - | watchdog reset early in boot (BCM4390 Wi-Fi after kexec, as seen before for every kernel) |
| B | campr via kexec | omacam straight to 2x, photo | hang on run 1: watchdog reset |
| MIF | campr via kexec, idle-power stopped and MIF 2028 MHz set on tfp with the screen on before kexec (campr clk_summary: mif 2028 MHz, int 356 MHz) | same as B x3 | hang on run 1: watchdog reset |

- So kexec itself is not the cause (A), and neither a low MIF (MIF).
- In B and MIF the main camera's zoomed preview (4080x3072) stops cleanly (LoCH activity 0x1,
  AXI errors 0, FS/FE 125/125); the hang comes after that and before the next stream's
  "LoCH 0 on", i.e. while the 8160x6144 still is being set up. CmaFree stayed ~437 of 448 MiB
  up to the hang (B-campr-cma.txt). pstore is empty after the reset.
- D: on tfp a full-frame request that cannot get CMA fails cleanly; on campr the same request
  (CAMPR report, hang 1) hangs.
