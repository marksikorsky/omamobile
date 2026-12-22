# Review tests for Derek, 2026-12-21

## #454: the board file as in the PR, normal slot-B boot
vendor_kernel_boot_b = tfp #2's image with only the DTB replaced by zumapro-komodo-454.dtb
(21a8a66f...); image 746a7219..., AVB verified (a repack of tfp #2's own image with its own DTB is
byte-identical). Kernel 7.3.0-rc6-omamobile-komodo-tfp #2, booted by the bootloader.
- /proc/device-tree/compatible: google,zumapro-komodo google,zumapro; model Google Pixel 9 Pro XL.
- chosen: the DT's bootargs come first in /proc/device-tree/chosen/bootargs, the bootloader
  appended its own (bootconfig, reboot=warm, panel name...); slot_suffix arrived via bootconfig.
- reserved-memory: 37 nodes with addresses, 42 "OF: reserved mem" lines.
- phone-smoke-454.txt: required checks ok; touch, keys, display, GPU, battery/charging ok;
  Wi-Fi, BT, sound, sensors, cameras absent as expected for the board alone; omamobile-aoc fails
  (no AoC in this DT). The screen kept the bootloader's Google logo (stage-1 display), the
  system ran normally underneath. Rolled back to tfp #2 (018b9d08) afterwards, checked.

## #450: missed-reading hold and 2 C hysteresis (TESTONLY module, test_temp_offset)
Run in the #454 boot (the tfp #2 DT's battery node has no constant-charge-current-max-microamp,
so the fixed driver leaves the charge voltage alone there: "monitored battery incomplete").
Battery really at 30-31 C, nothing heated. PD source (5 V, PD/PPS). See 450-test-steps.txt, 450-test-dmesg.txt.
1. offset 0: Charging, 4.48 V.
2. 46.4 C: "charge voltage 4200000 uV" (Not charging: the cell was already at 4.39 V).
3. 45.0 C: stays 4.2 V, no log; 43.5 C: "charge voltage 4480000 uV", Charging.
4. 48.5 C: "charging stopped", Not charging; 46.5 C: still stopped; 45.5 C: "charging allowed", 4.2 V.
5. offset 0 -> 4.48 V; gauge unbound: ONE "no battery temperature: charging stopped until it is
   back", Not charging, CV stays 4.48 V, no repeats over 4 polls; gauge rebound: "battery
   temperature back: 30.4 C", "charging allowed".
6. Normal updates/ module put back.
7. input_current_limit 1500000 on PD: ILIM 1500000, charging continued; after the cable was
   unplugged and plugged back into the same PD port, ILIM was 3000000 again.
8. Skipped (optional; the PD/default-Rp replug was run earlier, when PPS charging was set up).

Note: rmmod max77779_charger warns in power_supply_unregister (power_supply_core.c:1916, via
devm_power_supply_release), with the old and the new module alike.
