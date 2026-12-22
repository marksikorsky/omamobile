# S3 (2026-12-22): drain with the modem up, cable out, one hour each

tfp #2, package 0.0.13, new Bondio eSIM (roaming LTE, data only). Run by `/var/lib/k-sleep/s3-orch.sh` (unit k-s3, now disabled): Wi-Fi off, screen off and locked, auto-sleep on in both runs, `modem-sleep-power.sh` unchanged. The gauge has no `charge_counter`, so the script's "charge used" line is empty; the mean current below is from `charge_now` (the coulomb counter, µAh) at the start and end of each run.

| | A: inhibitor held | B: sleep allowed |
| --- | --- | --- |
| start (-03) | 16:40 | 17:50 (second try, see below) |
| charge at start | 99 %, 4.412 V | 90 %, 4.309 V |
| signal start / end (sitd scale) | 28 LTE / 26 LTE | 35 LTE / 35 LTE, roaming |
| length | 3602 s | 4353 s (the script's realtime check runs only while awake) |
| charge_now used | 372 mAh | 325 mAh |
| **mean current** | **372 mA** | **268 mA** |
| per hour | 372 mAh/h | 269 mAh/h |
| suspends | 0 | 28 by suspend_stats (36 entry/exit pairs), 8 refused |
| time asleep | 0 | **4037 s of 4353 (93 %)**; longest 2221 s, then 1107 and 461; median 5 s |
| wake sources | none | cp2ap_wakeup 27 (the modem) |
| cp2ap_wakeup interrupts | 1844 | 464 |
| link power-ons (cpbc) | 451 | 119 |
| early refusals | n/a | 8 ("link up") |
| D0 / UFS | 0 / 0 | 0 / 0 |
| bearer | up at both ends | up at both ends; sit-data switched "Default internet path cellular" / "none" 4 times each |

B saves about 104 mA (28 %) against A, with the modem up and data on.

## The reset in the first B try

17:45:57 B started (Wi-Fi off at 17:45:52). From 17:46:31 brcmfmac logged "Timeout on response for query command" four times (the Wi-Fi chip after the radio went off), then `PM: suspend entry (s2idle)` at 17:46:38.415 is the last line of that boot. The phone came back by itself at 17:47:46 (no oops in the journal, no pstore). The runner started B again at 17:49 and that run slept normally. One silent reset in the first sleep of a boot, with the Wi-Fi chip just turned off and not answering: worth a repeat before the sleep policy goes on by default. Kernel tail: boot-2-kernel-tail.txt.

## End

After B: Wi-Fi on, enable file removed, auto-sleep off as before, unit disabled, state finished, `systemctl reboot` (19:56 -03; the 3 min wait before it ran 54 min because the phone slept through it). After the reboot: modem inhibitor held, fp bridge with one storageproxyd, CP ONLINE, roaming LTE, ping over rmnet 3/3, 4 video nodes, GPU, AoC, idle-power, sitd and sit-data, Wi-Fi, no failed units.

Files: power-inhibitor.log, power-sleep.log, k-s3.log (runner), B-data.txt (sit-data path changes), boot-2-kernel-tail.txt. Addresses redacted.

## Reset reason (added)

Kernel log of the reset boot from Wi-Fi off to its last line: reboot-boot-kernel.txt. Next boot: the watchdogs report "inactive, reset disabled"; the command line has only `reboot=warm` and `bootconfig` (the bootloader's reason is in bootconfig, which the journal does not keep for an earlier boot); `last -x` marks that boot "crash"; /sys/fs/pstore is empty. No reset reason is recorded anywhere on the phone for it. See reboot-next-boot.txt.
