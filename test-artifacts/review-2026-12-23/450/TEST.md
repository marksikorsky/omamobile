# #450 second review fix: phone test (slot B kernel, module swap only)

Head 86ecea9ed (not pushed yet). Code changes vs the tested c52b990f9:
1. probe: when the CV found equals the battery's full voltage (4.48 V on komodo), temp_range starts at NORMAL, so a gauge that never answers holds charging off (Derek's snippet).
2. update_cv: when charging is allowed, cap CC and write CV first, then change the mode (a hold that ends never charges at the old range's voltage).

Use max77779_charger-TESTONLY.c (module param test_temp_offset, tenths of °C, as last time) built as the phone's charger module; keep the current updates/ module as rollback. Don't heat or cool the battery. PD charger plugged in. Save dmesg as 450b-dmesg.txt and steps as 450b-steps.txt in this folder.

1. Load the TESTONLY module, offset 0: Charging, CV 4.48 V.
2. Hold end order: set offset so the battery reads ~48.5 °C -> "charging stopped". Then set it to ~45.5 °C (WARM). Expect in dmesg, in this order: "charge voltage 4200000 uV" THEN "charging allowed". Read CHG_CNFG_04 / constant_charge_voltage if exposed: 4.2 V. Then offset 0 -> 4.48 V again.
3. Probe with 4.48 V already set: with CV at 4.48 V (step 1), unbind the gauge (1-0036 as last time), then rmmod + insmod the TESTONLY module (rmmod WARN in power_supply_unregister is known and old). Expect at the first poll one "no battery temperature: charging stopped until it is back", status Not charging. Rebind the gauge -> "battery temperature back", "charging allowed".
4. Put the normal module back; one normal reboot or reload with the gauge bound: at most one warning, charging resumes within seconds.
