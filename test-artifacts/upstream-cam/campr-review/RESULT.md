# K1: camera PR kernel (#465 head 4069934bd) on komodo, kexec boot, 2026-12-24

Kernel `7.3.0-rc6-omamobile-komodo-campr3` = `git archive 4069934bd` (fork branch
`claude/project-thread-pulvj0-cameras`), Image sha256 bfa9f621…, kexec DTB `X-sec3.dtb`
(db36d6c3…: the build's zumapro-komodo.dtb + secure regions + live memory nodes).
Booted with `kexec -c` from tfp #2 (modem, fingerprint, AoC and idle-power masked);
`k-autorun` ran `runcr.sh` once (no network), then rebooted. CMA: 384 MiB default pool.

Files: `run.txt` (the run), `samples.txt` (all zones every 2 s), `kmsg-camera.txt`,
`phone-smoke.txt`, `boot.txt`, `runcr.sh` (the script).

## Results

| Check | Result |
| --- | --- |
| `cam -l` | 4 cameras: back @3d (main), back @1a, back @33, front @1a |
| cam 1 (main, @3d) × 3 starts | **not ok**: `DmaBufAllocator: Unable to create buffer`, rc=1 each time |
| cam 2 × 3 | ok: 60 frames each, ~29.7 fps, rc=0 |
| cam 3 × 3 | ok: 60 frames each, ~29.7 fps, rc=0 |
| cam 4 (front) × 3 | ok: 60 frames each, ~29.7 fps, rc=0 |
| AF lens `ak7375 4-000c` | 0/1023/2048/3071/4095/2048 written and read back, both rounds |
| AF lens `ak7375 1-000f` | same, both rounds |
| AF while camera 2 streams | ok (stream rc=0) |
| AF while camera 1 streams | camera 1 did not stream (same buffer error), lens moves still read back |
| phone-smoke | rc=0; display, GPU, session, touch, cameras (4) ok; Wi-Fi/BT/sound skip (masked or off in this boot) |
| temperatures | peak big 53, mid 49–51, little 51, GPU 57 °C; battery 30.7–31.9 °C; the 70 °C stop never hit |

dmesg: no oops, BUG or hung task. Each stop prints the CSIS summary with
`link errors` (last 0x00000008, INT0 error bits b3) and a few dropped frames, with
`WDMA … errors 0` and `AXI response errors 0`, on every camera that streamed.

## Notes

- The main camera failure is in buffer allocation, before any frame: `cam`'s
  viewfinder role on @3d asks for buffers the 384 MiB CMA pool can't give (cam 2 and 3
  already use 48.8 MB frames). Earlier kexec runs (`kexec-sec`, `cma98`) drove the main
  sensor through `run8160.sh` (v4l2) and omacam, not `cam`, so this is the first `cam -c 1`
  result; it says nothing yet about the PR's streaming path on the main sensor. Next: the
  same start with a smaller `-s width=…,height=…` or a larger CMA (`cma=`), to separate a
  pool limit from a driver issue.
- The reboot out of the kexec boot came back as bootreason "watchdog" (seen in the next
  boot's bootconfig), as before after kexec boots.
- Short starts only (10 s each), with a cool-down to ≤50 °C before every start.
