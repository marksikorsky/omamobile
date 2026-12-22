# Why the camera PR kernel hung only after kexec: the bootloader's secure-memory nodes, 2026-12-22

On a normal tfp boot the live device tree has reserved-memory nodes that are in neither built
DTB (tfp's zumapro-komodo.dtb nor campr's): the bootloader adds them.

    sec_dram              0xb6200000..0xbfffffff (158 MiB) no-map   <- secure DRAM
    sec_pt                0xe0000000..0xe37fffff (56 MiB)  no-map
    pkvm_guest_firmware   0xb5000000..0xb50affff (704 KiB) no-map

(/proc/device-tree/reserved-memory/*/reg on tfp; "OF: reserved mem: ... sec_dram" in its dmesg;
/proc/iomem shows b6200000-bfffffff as reserved.)

The kexec DTBs used for every test (the built DTB plus the live /memory nodes) did not carry
them. So in a kexec boot the kernel treated secure DRAM as ordinary RAM:
- campr (no wifi-dma-pool node) put its 384 MiB CMA at 0xab000000..0xc3000000, which covers
  all of sec_dram. 2016x1512 and 4080x3072 buffers stay below 0xb6200000; the 62.9 MB buffers
  for 8160x6144 reach into it (scratch at 0xb6900000) and the first CPU access (zeroing in
  dma_alloc_coherent, or vb2's buffer allocation) hangs the SoC.
- cma=384M@0x98000000, or a 16 MiB no-map node that pushed CMA down to 0x9d200000: CMA ends
  below 0xb6200000, no hang.
- cma=384M@0xb7000000: CMA entirely in sec_dram; the boot hung before journald.
- Wi-Fi powered off made no difference.
- tfp kexec'd into itself kept CMA at 0x98000000 (its wifi-dma-pool sits below) and passed.

So the 50 MP hang is a kexec test artifact, not a bug of the camera PR: a normal boot of
campr gets the bootloader's nodes and keeps CMA out of sec_dram. dbg_scratch_mode 2
(dma_alloc_pages) "worked" at 0xb6900000 only because nothing on the CPU touched the pages
(and its WDMA errors 2374 fit writes into secure memory being refused).

For any kexec test: copy the live /proc/device-tree/reserved-memory/{sec_dram,sec_pt,
pkvm_guest_firmware} into the kexec DTB (and keep cma=384M@0x98000000 if in doubt). The earlier
kexec Wi-Fi failures (watchdog during BCM4390 bring-up) may have the same cause if the
restricted DMA pool landed in sec_dram; not checked.
