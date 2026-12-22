# ESIM-PREP (2026-12-22): a second eSIM profile on komodo, plan only

Nothing was downloaded, switched or stopped.

## What is on the phone

- `/usr/bin/omamobile-esim` (omamobile-modem-sit 0.3.55) and `/usr/bin/lpac` (lpac 2.3.0.r20261126) are installed: no lpac build needed.
- sitd runs the local overlay "Komodo sitd local 0.3.63 with existing eSIM support" (`/var/lib/k1214/ims063/komodo_overlay.py`).
- `sim_slot = auto` (`/usr/lib/omamobile/modem-sit.conf.d/50-komodo.conf`, nothing in /etc). Slot status at boot: physical 0 = eUICC with a profile, physical 1 = tray, empty. sitd mapped **the eUICC onto its own stack** (`/dev/umts_ipc0`, lock `/run/omamobile-sit/ipc0.lock`). The current profile is an eSIM, not plastic.
- So `omamobile-esim` needs sitd stopped (it refuses beside sitd on the same stack). `profile list` too: deferred to the download itself.
- Units: `omamobile-sitd` is `Requisite=`/`After=` `omamobile-komodo-modem`; stopping sitd does not stop the modem unit and does not touch the latch `/var/lib/omamobile/modem-bringup-started` (written by omamobile-komodo-modem-up). `omamobile-sit-data` depends on sitd and stops with it. Fingerprint (omamobile-fp) is unrelated.
- Internet now: Wi-Fi is **soft-blocked** (rfkill, "Wi-Fi now disabled by radio killswitch" at 14:56:34 -03, not from a test unit: probably the quick settings toggle); the only defaults are rmnet0 (no traffic) and usb0 (the Mac, no NAT): `curl https://example.com` gets nothing, DNS times out. The SM-DP+ download needs Wi-Fi with internet. Earlier today Wi-Fi associated fine (activated at 14:38); internet over it not re-tested here.

## Plan (when the owner has the activation code)

1. Wi-Fi on (`nmcli radio wifi on`), check `curl -sI https://example.com` and DNS. If rmnet0 still holds a default route at metric 700 it does not matter (Wi-Fi is 600).
2. `systemctl stop omamobile-sitd` (sit-data stops with it). Never stop `omamobile-komodo-modem`.
3. `omamobile-esim profile list`: note which profile is enabled (do not write ICCIDs anywhere).
4. `omamobile-esim profile download -p -a 'LPA:1$...$...'` in a terminal (`-p` asks y/N on /dev/tty, so `ssh -t`); the code is typed by the owner or pasted by him, not stored.
5. `omamobile-esim profile list` again, then `omamobile-esim profile enable <new ICCID> 1`. The old profile is **not** deleted (it may be topped up later; a deleted profile can't be downloaded again with the same code).
6. `omamobile-esim notification process -a -r` (sends the operator notices).
7. `systemctl reboot` (sitd doesn't start again on the same modem boot). After it: sitd log "this stack now uses the eUICC", `omamobile-sit status` registered, `omamobile-sit-data` "Bearer CID 1 carried by rmnet…", ping over rmnet 3/3.

## Pitfalls

- APN is `auto`: it is chosen by the SIM's home network code. A new carrier missing from the overrides/database leaves data "unavailable": then set `apn =` in /etc/omamobile/modem-sit.conf and reboot.
- `carrier_manifest` in /etc is pinned to the current carrier's modem profile. A different carrier may need it emptied or changed (IMS/attach may otherwise fail); data usually still comes up.
- The data overlay is pinned by sha256 to the installed sitd files; a package update makes it refuse ("package or overlay changed").
- Roaming: `[data] roaming = yes` is set; the new plan must allow data roaming if the network reports roaming.
- Do the switch in a normal boot, not with the modem-sleep enable file present.
