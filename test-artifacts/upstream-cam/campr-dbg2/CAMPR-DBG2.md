# CAMPR-DBG2: how the 62.9 MB scratch allocation hangs, 2026-12-22

gs201-csis.ko from campr + a03c35543 (dbg_scratch_mode), same kexec setup and guard as before,
the same plain V4L2 8160x6144 stream (`run8160.sh`, which prints /proc/meminfo CMA lines and
/proc/pagetypeinfo first). One kexec per mode.

| run | result |
|---|---|
| tfp, normal boot | streams: FS 11, WDMA done 11, errors 0 (tfp-run.txt) |
| campr, mode 3 (cma_alloc, release, then dma_alloc_coherent) | "DBG mode 3: cma_alloc only, 15360 pages", "DBG cma page ... (pfn 0xb6900)", "DBG freed"; then nothing: hang in dma_alloc_coherent, watchdog reset |
| campr, mode 1 (DMA_ATTR_NO_KERNEL_MAPPING) | hang before "DBG start": during REQBUFS/QBUF (vb2 allocating the three 62.9 MB buffers), watchdog reset |
| campr, mode 2 (dma_alloc_pages) | passes: scratch at 0xb6900000, LoCH on, 15 frames, "stopped: FS 15 FE 14 link errors 27, WDMA done 15 errors 2374 (last 0x20)"; no hang |

- So CMA itself (cma_alloc of the same 15360 pages at 0xb6900000) does not hang, and the WDMA
  can write that memory (mode 2). dma_alloc_coherent of the same range hangs, and in mode 1 the
  vb2 buffer allocation hung before start_streaming.
- Where CMA sits: tfp "cma: Reserved 384 MiB at 0x98000000" (and the wifi restricted DMA pool
  at 0xb5200000); campr "cma: Reserved 384 MiB at 0xab000000" (no wifi-dma-pool node in the campr
  DT, so CMA lands 304 MiB higher and covers 0xab000000-0xc3000000). The reserved-memory nodes
  otherwise match (reserved-memory-tfp-vs-campr.txt: campr has abl@f8800000 and splash@ for
  framebuffer@, and lacks wifi-dma-pool). On tfp the 62.9 MB buffers come from 0x98000000 up.
