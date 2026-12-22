# PPS-STEP5 (2026-12-22 ~23:18-23:25Z): first LN8411 start, Samsung adapter; no fast charge yet

tfp #2, overlay `komodo_ln8411_ov` + `ln8411_charger` (0003+0005, then 0006 below) from /var/lib/k-pps, nothing in autoload. Phone on a hotspot, out of its case.

## Adapter

Samsung, source caps: fixed 5 V 3 A, fixed 9 V 2.77 A, PPS 3.3-5.9 V 3 A, PPS 3.3-11 V 2.75 A. No 21 V APDO: 2:1 only ("no APDO for 4:1 (-95), trying 2:1"). At most ~2.7 A IBUS, so ~5.4 A into the battery at best.

## What happened

Battery at the start: 76 %, 4.16 V resting, 33 °C. With the MAX77779 charging at 2.4 A from the 9 V contract the gauge read 4.36-4.39 V, above the driver's 4.25 V start limit, so for each try the MAX77779 was set to `inhibit-charge` for 25 s (VBAT relaxed to 4.22-4.25 V), then the LN8411 to `auto` with `constant_charge_current_max` 3000000.

Three tries, the same result each time:
- `starting at 4218 mV, cc_max 3000 mA`; PPS works: TCPM "Requesting APDO 3: 8940 mV, 2200 mA" then 1700 mA, `pps_active:y`, no hard reset; MAX77779 put in force-discharge by the driver.
- `idle -> check-active: ratio 2:1, adapter 8940 mV 1700 mA` then **`not switching: SYS_STS 0xc2 SAFETY_STS 0x00`** and `stop (the pump is not switching)`: PMID switch OK, input FET OK, but **standby**, no 2:1 switching; no safety flag. The driver stopped cleanly each time: adapter back to fixed 9 V, MAX77779 back to `auto` and charging. No oops or warning.
- Battery and die temperatures stayed 33-34 °C and 36-39 °C. No battery current from the pump (IBUS 0).

## Bug found and fixed (0006)

In the first two tries the check ran **3 ms** after CP_EN (log: check-active 1460.971, not switching 1460.974), not after the 250 ms enable delay. Cause: during `ln8411_start()` the state is still IDLE, so each PD contract change calls `external_power_changed()` → `mod_delayed_work(250 ms)`; when the start returns, its `queue_delayed_work(ENABLE_DELAY)` is a no-op because the work is already pending, and the pending work runs as soon as the mutex is free. Fix: `ln8411_kick(ln, LN8411_ENABLE_DELAY_T)` (mod) after a good start (ln8411-patches/0006-ln8411-enable-delay-after-start.diff). With it the third try checked at +256 ms: **still 0xc2**. So the timing was a real bug but not the reason the pump stays in standby.

## Still open: the pump stays in standby with CP_EN set

Register snapshot before a start: CTRL1 0x00, CTRL2 0x9a, CTRL4 0x08 (TSBAT_EN_PIN), VUSB_OVP 0xab, VWPC_OVP 0x8b, IBUS_OCP 0x0e, UCP 0x10, PMID2OUT OVP/UVP 0x25/0x24, ADC_CTRL 0x80, OVPGATE_CTRL_0 0x40 (Si FET drive), INT_STAT 0x01 (VUSB in), rev reg 0x62 = 0x39 (the driver uses the B0 tables for rev 3). Candidates to check against Google's driver and the integration guide: the mode register set for this revision (rev 3 is neither A1 nor plain B0?), whether the chip needs the TSBAT pin or a battery-temperature input before switching, the PMID-to-VOUT window at VBAT 4.25 V (9.0 V / 4.25 V = 2.12 with no current), and whether a 4.25 V battery is simply too full for the 2:1 start (stock starts direct charging well below that). A retest at ≤ 4.0 V is worth doing before changing registers.

## End state

`ln8411-charger` `[inhibit-charge]`, overlay module still loaded (must not be unloaded), MAX77779 `[auto]` Charging on the Samsung's 9 V contract. Monitor stopped. Nothing in autoload. Files: step5/step5-dmesg.txt, step5-tcpm.txt (TCPM log), step5-mon.log (2 s samples; its two STOP lines at 20:19:49 are false: they fired on the MAX77779's own charge after the LN8411 had already stopped, and only re-inhibited the idle LN8411).
