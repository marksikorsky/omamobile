# CAMPR-GPU: the 50 MP hang without libcamera and without the GPU, 2026-12-22

Same setup as CAMPR-AB (campr kernel by kexec, modem/fingerprint/AoC/idle-power masked), plus a
test-only reboot guard (a unit that rebooted a campr boot after 20 min without a keep-alive;
removed afterwards).

1. Plain V4L2 on campr, no libcamera, no GPU: media-ctl sets "s5kgnk 4-003d":0 and
   "gs201-csis link 0":0 to SGRBG10_1X10/8160x6144, then
   `v4l2-ctl -d /dev/video0 --set-fmt-video=width=8160,height=6144,pixelformat=pgAA --stream-mmap=3 --stream-count=10`:
   hang on the first try (watchdog reset). T1-run.txt.
1b. The same on the normal tfp kernel (normal boot): 3/3 stream 10 frames each (FS 11, WDMA done
   11, errors 0), and again after a 4080x3072 attempt. T1b-tfp-run.txt, T1b-tfp-dmesg-cam.txt.
1c. Again on campr under `strace -tt -e trace=ioctl` streamed to the Mac, with /dev/kmsg streamed
   too: REQBUFS 3 x 62914560 bytes, QBUF x3, G_FMT, then VIDIOC_STREAMON never returns. The
   kernel log has nothing from the camera after probe: no "LoCH 0 on", no sensor "streaming".
   T1c-campr-strace.txt, T1c-campr-kmsg-cam.txt.

So the GPU and libcamera are out: the campr kernel hangs inside VIDIOC_STREAMON for 8160x6144,
before zp_core_wdma_start's "LoCH on" message. In gs201_csis_start_streaming that leaves
gs201_csis_claim, the pipeline start, the INT (533 MHz) and ISP-FE DVFS votes, and
dma_alloc_coherent of the 62.9 MB scratch frame. 2016x1512 and 4080x3072 pass that point on
campr; only the scratch and buffer sizes change with the frame size.

gs201-csis.c tfp (wt-tele) vs campr: start_streaming is the same; campr lacks buf_init (the
cache write-back of new cached buffers), gs201_csis_buffer_done (the sync for DMABUF), the
"stopping" flag and the int0_mask error filter; it adds zuma. Full diff:
gs201-csis-tfp-vs-campr.diff. Test 2 (cam raw) was not run: test 1 already hangs below
libcamera.
