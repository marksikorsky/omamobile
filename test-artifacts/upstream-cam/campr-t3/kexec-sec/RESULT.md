# campr by kexec with the bootloader's secure-memory nodes, 2026-12-22

Same campr kernel and original gs201-csis module; kexec DTB = campr DTB + live /memory +
sec_dram (0xb6200000+0x9e00000), sec_pt (0xe0000000+0x3800000), pkvm_guest_firmware
(0xb5000000+0xb0000), all no-map; default CMA (no cma= on the cmdline).

- "cma: Reserved 384 MiB at 0x9d000000": the kernel keeps CMA below the secure memory itself.
- v4l2-ctl 8160x6144 --stream-mmap=3 --stream-count=10: 3/3.
- omacam 0.5x -> 1x -> 2x -> 3x -> 5x -> front, a photo at each: 3/3 runs, 6 JPEGs each.
- phone-smoke: display ok, GPU ok, 4 cameras (phone-smoke-campr-kexec.txt).
So with the bootloader's reserved memory present, the camera PR kernel has no 50 MP hang.
