# #450 review fix test (Derek 2026-12-21): missed-reading hold + 2 C hysteresis

Files: max77779_charger.c (the fix, = fork branch after push) and
max77779_charger-TESTONLY.c (same + module param test_temp_offset, tenths of a degree,
added to the battery temperature; NEVER upstream). Build the TESTONLY one as the
phone's charger module (same way updates/max77779_charger.ko was built), keep the
current updates/ module as rollback. Do not heat or cool the battery (Derek).

On charger (PD ok), screen-on, watch `dmesg -w | grep max77779` and
/sys/class/power_supply/max77779-charger/{status,constant_charge_voltage}; poll is 10 s.
Battery ~T C now (read gauge temp). Let O = offset in tenths.
1. Load TESTONLY module, offset 0: "charge voltage 4480000 uV" (or already set), Charging.
2. WARM: set O so T+O = 46.5 C -> "charge voltage 4200000 uV".
3. Hysteresis: O so T+O = 45.0 C -> stays 4.2 V (no log); O so T+O = 43.5 C -> 4.48 V.
4. HOT: O so T+O = 48.5 C -> "charging stopped", status Not charging.
   O so T+O = 46.5 C -> still stopped; O so T+O = 45.5 C -> "charging allowed", 4.2 V.
5. Missed reading: O=0, wait for 4.48 V, then unbind the fuel gauge driver
   (echo <dev> > /sys/bus/i2c/drivers/<gauge>/unbind) -> ONE warning
   "no battery temperature: charging stopped until it is back", Not charging,
   CV stays 4.48 V, no repeated warnings over several polls. Rebind the gauge ->
   "battery temperature back", "charging allowed".
6. Unload; put back the normal updates/ module (or the fixed non-test one).
Save dmesg as 450-test-dmesg.txt.
7. (Derek asked) write input_current_limit (e.g. 1500000) on a PD charger: ILIM follows, until the port's supply changes.
8. (Derek asked) a default-Rp source after a PD source: unplug the PD charger, plug the Mac's USB-A port: the chip's own limit is left (log/ILIM), charging continues.
