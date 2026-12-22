# CAMPR-DBG: the 50 MP hang is the 62.9 MB scratch dma_alloc_coherent, 2026-12-22

gs201-csis.ko built from campr (8d7df9d52 tree) + dd83b63ee (DBG line and msleep(300) after each
step of start_streaming), put into the campr modules (original kept, restored afterwards);
campr by kexec with the test-only reboot guard, modem/fingerprint/AoC/idle-power masked;
`v4l2-ctl -d /dev/video0 ... pgAA --stream-mmap=3 --stream-count=10`, /dev/kmsg streamed to the Mac.

| frame | sizeimage | result |
|---|---|---|
| 4080x3072 | 15728640 | all DBG steps; scratch at 0xae200000, ~2 ms after the line before (minus the 300 ms sleep); LoCH on; 10 frames |
| 2032x1536 | 3932160 | same; scratch at 0xac100000; 10 frames |
| 8160x6144 | 62914560 | last line "DBG ISP-FE voted, scratch 62914560"; "DBG scratch ..." never comes: hang, watchdog reset |

CmaTotal 458752 kB, CmaFree 454120 kB before the 8160x6144 try (the three 62.9 MB MMAP buffers
come after that). So the hang is inside dma_alloc_coherent(csis->dev, 62914560, ...) for the
scratch frame, after REQBUFS has taken 3 x 62.9 MB. The same call in tfp returns.
(The first 8160x6144 and 4080x3072 tries gave -EPIPE from pipeline start: the csis pad's
colorspace did not match the sensor's until set to raw explicitly.)
