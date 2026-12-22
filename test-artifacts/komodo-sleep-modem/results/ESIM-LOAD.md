# ESIM-LOAD (2026-12-22): second Bondio profile on komodo

Code: LPA:1$… (not stored). No ICCID, IMSI, EID or number recorded.

- Link: USB (NCM back up) and Wi-Fi; Wi-Fi was soft-blocked since 17:56Z, unblocked; SM-DP+ reachable over Wi-Fi. lpac 2.3.0.r20261126.2b8cfbc-2 (the fixed stdio driver).
- `systemctl stop omamobile-sitd` (modem untouched). Before: T-Mobile (disabled), CLARO BR (disabled), Bondio single_imsi_dynamic (enabled, the old one, plan used up). SGP.22 2.4.0, ~1 MB free.
- Attempt 1 ended with exit 120 and left the eUICC channel open (every later call: OPEN_SIM_CHANNEL modem error 2). Cause was mine: stderr piped into jq, jq stopped on a non-JSON line, the Python side died on a broken pipe mid-session. Nothing was installed (list after a reboot: the same three, notification list unchanged). A `systemctl reboot` reset the channel.
- Attempt 2 (output to a tmpfs file, then shredded): ES9+ authentication, metadata "Bondio / single_imsi_dynamic", BPP loaded, success (notification seq 106).
- `profile enable <new> 1`: success; the new profile enabled, the old Bondio disabled, **nothing deleted**. `notification process -a -r`: 4 notices sent and removed.
- `systemctl reboot`: sitd maps the eUICC, APN from the carrier database, packet registration roaming LTE (RAT 14), internet bearer CID 1 up on rmnet0, IMS bearer rejected (status 2253: data only, no SMS or calls, as before). `omamobile-sit-data`: "Bearer CID 1 carried by rmnet0", fallback ready. **Ping over rmnet0 3/3** (219-378 ms). `[data] roaming = yes` already.
- Health after the reboot: fp bridge with one storageproxyd, CP ONLINE, 4 video nodes, GPU, AoC, idle-power, Wi-Fi, no failed units, the modem's sleep inhibitor held, no modem-suspend-enable. USB power on, battery 100 %.
