# #450b in the rv459 slot-B boot, 2026-12-24: only partly run (my script bug)

Files: `450b-rv459-steps.txt`, `450b-rv459-dmesg.txt`. Same boot as `../459/results`.
The rv459 DT battery node is complete, so the normal module set 4.48 V at probe
(`battery at 32.1 C: charge voltage 4480000 uV`), unlike tfp #2 (see 450b-steps.txt).

What happened:
- `rmmod max77779_charger` printed the known, old `power_supply_unregister` WARN
  (power_supply_core.c:1916, via device_links_unbind_consumers on the gauge).
- The TESTONLY module loaded and probed: `charge voltage 4350000 uV as found, JEITA on`,
  then `battery at 32.1 C: charge voltage 4480000 uV`. **Step 1 ok** (Charging, CV 4.48 V).
- **Steps 2a–2c did not run.** The TESTONLY module is named `max77779_charger_testonly`,
  so its parameter is `/sys/module/max77779_charger_testonly/parameters/test_temp_offset`;
  my script wrote `/sys/module/max77779_charger/...` and failed ("No such file"). The
  hold-end order (4.2 V before "charging allowed") is still untested.
- Step 3 ran differently from TEST.md: the later `rmmod max77779_charger` failed for the
  same name reason, so the gauge was unbound under the running TESTONLY module instead of
  before a fresh probe. Result: `no battery temperature: charging stopped until it is back`
  once, status Not charging, T=NA; after rebinding the gauge `battery temperature back: 31.7 C`,
  `charging allowed`, status Charging. The "probe at 4.48 V without gauge" case is untested.
- Step 4: `modprobe max77779_charger` was refused (`Driver 'max77779-charger' is already
  registered`), as the TESTONLY module was still loaded; the guard's rollback reboot then
  brought back tfp #2 with its normal module.

Next run: use the TESTONLY module's own name for rmmod and the parameter path.
