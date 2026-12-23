# Camera start kill hang: no reproduction in 26 runs (2026-12-23, 23:18-23:20Z)

tfp #2 (7.3.0-rc6-omamobile-komodo-tfp #2), normal boot after a clean reboot. The modem units and omamobile-fp were masked and never started in this boot, and there was no storageproxyd. libcamera 0.7.2-4.25 (4dd5e2bb, with the preview crop), omacam e5c5077. Every run went through k-guard (`--soc 70 --soc-hold 3 --burst-cap 85 --bat 39.5`); the guard stopped none. SoC stayed at 41-47 °C, battery 34.6-34.7 °C. sysrq=1. A Mac SSH session read /dev/kmsg throughout (kmsg-camera.txt has its camera lines).
Change from the plan: systemd's RuntimeWatchdog (20 s) stayed on, so that a hard hang still resets the phone by itself. Each capture ends within 10 s, inside that window.

| Runs | Tool | Stop | Result |
| --- | --- | --- | --- |
| 1-5 | `cam -c 1 -s role=viewfinder,width=2032,height=1536 --capture=300` | TERM on `LoCH 0 on` (0.23-0.31 s after the start), KILL 2 s later | 5/5: cam left by itself 0.8 s after TERM, KILL was not needed |
| 6-10 | omacam (`--script 'wait 20; quit'`) | TERM on `LoCH 0 on` (0.29-0.71 s) | 5/5: gone 0.6-0.8 s after TERM |
| 11-15 | omacam | TERM at a random 0.85-2.42 s | 5/5: gone 0.4-0.6 s after TERM |
| 16-20 | cam | TERM at a random 1.28-1.80 s | 5/5: gone 0.4 s after TERM |
| 24-26 | omacam, `wait 1; zoom 2`, in its own unit | SIGKILL + blocking stop on the second `LoCH 0 on` (the 2× crop stream, `asked=2040x1536 crop_of=4080x3072`), 1.4-1.6 s after the start | 3/3: stop in 0.8 s, gone |
| 21-23 | omacam in its own unit in k-guard.slice | as the first k-guard did on 20:53Z: SIGKILL to the unit on `LoCH 0 on`, then a blocking `systemctl stop` | 3/3: stop returned in 0.8 s, process gone |

- Every run logged `link 0 after soft reset` right after `LoCH 0 on`, and `LoCH 0 at stop: … AXI response errors 0x00000000` at the stop.
- During the 0.4-0.8 s the stop takes, the camera's CameraManager thread is briefly in D state in `exynos5_i2c_xfer` (sensor register writes over regmap/i2c) and once in `msleep`. It finishes and exits.
- Other short D-state threads were kworkers of panthor (GPU scheduling) and drm `wait_for_flip_done` (the panel switching on), plus the brcmf Wi-Fi IRQ thread.
- No BUG, Oops, hung_task or warning beyond the usual boot-time trace_events self-test warning. No task was left stuck, so sysrq w/l was never triggered.

## Differences from the 20:53Z hang
- That boot had the modem running. It used libcamera 93d0cfad (before the crop) and omacam 702501b, and it was a R4 preview start at 2× (crop of the 50 MP mode, a larger stream).
- Its stop came 1.5 s after the start, from the first k-guard: SIGKILL plus a blocking stop of the whole slice while other k-guard work ran.
- The stall may need one of these: the larger 2×/50 MP mode, the old libcamera stream setup, or concurrent modem/Wi-Fi traffic on the same buses. Runs 24-26 covered the 2× start (crop stream) at 1.5 s; still clean. What is left is the modem-up boot and the old libcamera/omacam.

Files: runs/kill-hang-N.txt (per run: timeline, D-state tasks with stacks, camera kmsg), kh.sh, kh2.sh, kh3.sh.
