# T3: the camera PR kernel booted normally from slot B, 2026-12-22

boot_b = campr Image (marksikorsky/linux-omamobile pulvj0-cameras 222688223, the phone's
config), 3a1f4050; vendor_kernel_boot_b = campr's own zumapro-komodo.dtb + the build-11 vendor
ramdisk, 4b33db10; vendor_boot_b unchanged. No kexec. Modem and fingerprint services masked for
the test; a test-only guard would have written the tfp images back after 20 min without contact.
Afterwards boot_b 82cad59b and vendor_kernel_boot_b 018b9d08 written back; tfp #2 verified.

- The bootloader's reserved memory is present: sec_dram 0xb6200000..0xbfffffff, sec_pt,
  pkvm_guest_firmware; "cma: Reserved 384 MiB at 0x98000000".
- v4l2-ctl 8160x6144 --stream-mmap=3 --stream-count=10: 3/3 (FS 11, WDMA done 11, errors 0).
- omacam 0.5x -> 1x -> 2x -> 3x -> 5x -> front with a photo at each: 3/3 runs, 6 JPEGs each.
- phone-smoke (phone-smoke-campr.txt): display ok, GPU ok, 4 cameras; no Wi-Fi, sound or AoC
  (not in this board file), failed unit omamobile-aoc only.
