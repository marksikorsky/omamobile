# DEEP second run (2026-12-23 00:36–00:39Z): module f8ded621 (ACPM TMU back after the wake); cs35l41 IRQ storm after SYS_SLEEP

Same setup as RESULT.md: tfp #2, cable out, k-therm on all zones (auto-stop 40/55/80 °C; it did not fire), normal sleep blocked by an inhibitor, no artificial load. Module sha 1a3d295d…, built with build.sh (KBUILD_MODPOST_WARN=1 now in it).

- **D2**: `tmu: suspends 0 resumes 0 errors 0 (last 0) reinits 0`, `deep: ready`.
- **D3** core ×3: PASS 3/3. The first try of cycle 1 was refused before the module (-16, logged and retried by the new deep-run). `zuma-sleep: TMU back` each cycle: 37/37/36/37, 43/37/38/37, 42/37/38/37 °C (big mid little gpu), errors 0, reinits 0; modem ONLINE, data ok.
- **D4** rtc 1 30: **the SoC slept 31.1 s**, pins restored 4, `TMU back 40 34 34 34 C` with **reinits 1** (one AP_RESUME was not enough; INIT fixed it), modem ONLINE, data ok, Wi-Fi back.

## Stop: speaker amplifier IRQ storm after the wake

Right after the D4 wake, IRQ 97 (gpa7-2, level, `cs35l41`) fired continuously: `irq/97-cs35l41` took 54 % of a CPU, big-thermal rose to 50–53 °C (k-therm-D4b.log, 21:37:57–21:38:25 -03). After 100001 interrupts the kernel printed `irq 97: nobody cared` and `Disabling IRQ #97` (D4b-dmesg.txt); big fell back to 39 °C. So after SYS_SLEEP the Cirrus amplifier's interrupt line stays asserted: the amplifier (or its reset/GPIO pad) is not restored, or it is held in an error the handler does not clear. D5 not started. Status after the wake: D4b-status.txt. The amplifier's registers and pad state were not read before the reboot.

Rollback: rmmod zuma_sleep, `systemctl reboot` at 00:38:50Z.

## After the reboot

The phone did not appear on the network again (hotspot polled every 3–5 s until ~01:35Z, whole subnet scanned); on 2026-12-23 ~19:45Z it was not on the home network either (see the PHONE note). What happened after that reboot is unknown until it is reachable.

Files: D3b-D4b-runs.log, D4b-dmesg.txt (the nobody-cared trace + zuma-sleep/cs35l41 lines), D4b-status.txt, k-therm-D4b.log.
