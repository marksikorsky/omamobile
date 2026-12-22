# CAMPR-CMA: the 50 MP hang follows where CMA sits, 2026-12-22

camera PR kernel (campr) + the dbg2 gs201-csis module (dbg_scratch_mode 0 = the normal
dma_alloc_coherent), kexec from tfp #2, modem/fingerprint/AoC/idle-power masked. The Mac's USB
network stopped coming up, so each test ran unattended inside the campr boot (a one-shot unit
read the test from a file, logged to disk, then rebooted), driven over Wi-Fi from tfp.
Test: plain v4l2-ctl 8160x6144 --stream-mmap=3 --stream-count=10, or omacam.

| test | CMA | result |
|---|---|---|
| cma98: cmdline cma=384M@0x98000000 (tfp's place) | 0x98000000 | 3/3: scratch 0xa3900000, FS 11 FE 10, WDMA done 11, errors 0 |
| cma98-omacam: same, omacam 0.5x->1x->2x photo x3, then straight to 2x photo x3 | 0x98000000 | 6/6 runs, no hang (one JPEG per run saved, not yet looked into) |
| t1-wifioff: default CMA; before kexec Wi-Fi off the bus, RC unbound, WL_REG_ON (gpio-4) low | 0xab000000 | hang on run 1 (before "DBG start"), watchdog reset |
| t2-nomap: kexec DTB + no-map node 0xb5200000/16 MiB (tfp's Wi-Fi pool) | moved by the kernel to 0x9d200000 | 3/3: scratch 0xa8b00000, errors 0 (does not separate the two ideas: CMA moved) |
| cmab7: cma=384M@0xb7000000 | - | the boot hung so early that the journal has nothing from it; no watchdog reset; the phone needed a long press |

So with Wi-Fi fully off the hang stays (not the Wi-Fi chip's DMA after kexec), and every run
with CMA below 0xab000000 passes. t2-nomap-badreg: a first try with a wrong reg (4 cells for a
2+1 node), ignore.
