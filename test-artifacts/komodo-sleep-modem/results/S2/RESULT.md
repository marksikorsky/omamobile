# S2 attempt 1 (2026-12-22): not run, mobile data carries no traffic

tfp #2, package 0.0.13. USB networking to the Mac did not come up (the phone's gadget is configured, the Mac made no NCM interface, also after a replug), so the phone was reached over Wi-Fi and the series was started by a runner unit (`/var/lib/k-sleep/s2-run.sh`) that turns Wi-Fi off, waits up to 90 s for a working rmnet default route, turns auto-sleep on, starts `modem-sleep-capture`, waits for it, then turns auto-sleep off and Wi-Fi on. A realtime timer would also have turned Wi-Fi on 45 min after the start. Dry run with `sleep 20` in place of the capture passed.

- Step 1: enable file created, `systemctl reboot`.
- Step 2: boot log "sleep with the modem up allowed by the sleep policy (attended test): no inhibitor this boot"; policy check rc 0; no block inhibitor; CP ONLINE. **Ping over the bearer 0/3** (bearer on rmnet7, then rmnet0).
- Step 3 (17:35Z): Wi-Fi off; no rmnet default route in 150 s; the capture script refused at once: "no bearer (rmnet) on a default route: mobile data is not up". Its exit handler took the inhibitor back and removed the enable file. 0 suspends.
- Cause: `omamobile-sit-data` (the data overlay in /var/lib/k1214/data064) fails every minute with "No rmnet device carries the internet bearer (no ping answered)", and when it does start it logs "Cellular bearer carries nothing; its default route is removed". The modem registers (roaming LTE, data bearer up, IMS failed) but no packet comes back. The same failures are in earlier boots today (10:32, 10:59, 14:16).
- 17:28–17:32Z (cable briefly out): the phone was in the runner dry run and then the step 1 reboot; the series never ran, so nothing of it was affected.
- End: `systemctl reboot`; after it the modem inhibitor holds, no enable file, fp bridge with one storageproxyd, CP ONLINE, 4 video nodes, GPU, AoC, idle-power, Wi-Fi, no failed units. Auto-sleep toggle back off (as before).

S2 needs working mobile data first (eSIM roaming data, APN, or the data overlay).
