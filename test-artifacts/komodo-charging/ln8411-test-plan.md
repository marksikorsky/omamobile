# LN8411 (PPS fast charging) on komodo: what was built and how to test it

Branch: `marksikorsky/linux-omamobile` `claude/project-thread-34o28e` (4 commits on top of upstream `omamobile` 03ca262b0).
Patches: `/mnt/project-files/komodo-charging/ln8411-patches/` (0001 to 0004).
No Signed-off-by, no upstream PR. Build-tested only (arm64, LLVM, W=1, checkpatch --strict, dt_binding_check, dtbs_check). Nothing has run on a phone yet.

## What is in it

1. **max77779_charger: force-discharge.** New charge behaviour `force-discharge` = CHG_CNFG_00 mode 0 with CP_EN (bit 5), as Google's `dc_on` use case does on komodo (`reverse_12-en`). Status reads "Not charging" while it holds, OTG is refused, `auto` and `inhibit-charge` clear CP_EN. **Contract for the local max77779 driver on the phone (JEITA/step CC):** while force-discharge holds, it must not write CHG_CNFG_00 (no mode or CC/CV writes that change the mode); on `auto` it goes back to its normal charging mode with CP_EN clear.
2. **Binding** `cirrus,ln8411`.
3. **Driver** `ln8411_charger` (`CONFIG_CHARGER_LN8411=m`). Power supply `ln8411-charger`.
4. **DT fragment** `zumapro-komodo-charge-pump.dtsi`: hsi2c10 + usi10 on (pins gpp20-0/1, func 2), `charger@6e` **disabled**. It uses the labels `usb_tcpc`, `charger`, `fuel_gauge`.

## How the driver works (short)

- It does nothing until `charge_behaviour` is `auto`. The default is `inhibit-charge` (module parameter `auto_start=1` changes that).
- Start conditions: TCPM online with `usb_type` PD_PPS, battery 3.5 to 4.25 V (gauge), battery temperature 20 to 42 °C (gauge `temp`, 1 °C hysteresis to start), charge-current limit at least 1 A.
- Start: TCPM PPS on (`online=2`), MAX77779 to force-discharge, adapter to 4×VBAT+0.5 V (picks the 21 V APDO; if none, 2:1 at 2×VBAT+0.5 V with an 11 V APDO), chip set for the ratio, OVP gate on, 1 s settle, pump on, 250 ms, check SYS_STS is switching.
- Loop (Google's): ramp voltage then current until IBUS = cc_max/4 + 25 mA (7.413 A → ~1.85 A from the adapter at about 15 to 17 V), hold in CC, lower voltage in CV at 4.35 V. Hands back to the MAX77779 when IBUS×4 < 2.47 A in CV, and not again until the battery is under 4.0 V or the cable is replugged.
- Stops on: unplug / adapter leaves PPS, pump not switching (10 UCP retries first), VBAT ADC > 4.40 V, die > 90 °C, battery out of 20 to 42 °C, `inhibit-charge`, `rmmod`, shutdown. Stop order: pump off, chip reset, adapter back to fixed PDO (`online=1`), MAX77779 back to `auto`.
- Failed start: retry after 60 s, gives up after 3 per plug (writing `auto` again forgives).
- Cooling device `ln8411` (8 states, an eighth of the current each) for a thermal zone, not bound yet. `constant_charge_current_max` caps the battery current.
- Debug log: `echo 'module ln8411_charger +p' > /sys/kernel/debug/dynamic_debug/control`.

## Test plan (stop at the first surprise)

Before you start: a PPS adapter with a 3.3/5 to 21 V APDO (Google 45 W or similar), phone on a table out of its case, battery 3.6 to 4.1 V, `cat /sys/class/power_supply/max77779-battery/temp` gives a number (if it is ENODATA the driver will never start: that is by design).

**Kill switch at every step:** `echo inhibit-charge > /sys/class/power_supply/ln8411-charger/charge_behaviour` or unplug the cable. Last resort `rmmod ln8411_charger` (it hands back on removal).

### 0. Build
- Apply 0001 into the local max77779 driver (or merge by hand, see the contract above), 0003 as a module, `CONFIG_CHARGER_LN8411=m`.
- Phone DT: add the hsi2c10/usi10/pinctrl part of 0004 to the komodo DT or overlay, with `charger@6e` still disabled.

### 1. The chip is there (no driver)
```
i2cdetect -l                       # find the bus of i2c@10ca0000 (was i2c-6 with the HSI2C10 overlay)
i2cdetect -y -r BUS 0x6e 0x6e      # expect 6e
i2cget -y BUS 0x6e 0x00            # DEVICE_ID
i2cget -y BUS 0x6e 0x62            # high nibble = revision (1 = A1)
```

### 2. MAX77779 force-discharge alone (adapter at 5 or 9 V fixed, no PPS)
```
P=/sys/class/power_supply/max77779-charger
echo force-discharge > $P/charge_behaviour
cat $P/status $P/charge_behaviour  # Not charging, [force-discharge]
cat /sys/class/power_supply/max77779-battery/current_now   # now discharging
echo auto > $P/charge_behaviour    # charging comes back
```

### 3. PPS alone, MAX77779 still charging, voltage kept at 9 V or less
```
T=$(ls -d /sys/class/power_supply/tcpm-source-psy-*)
cat $T/usb_type                    # [PD_PPS]
echo 2 > $T/online; cat $T/online $T/voltage_min $T/voltage_max $T/current_max
echo 9000000 > $T/voltage_now; echo 2000000 > $T/current_now; cat $T/voltage_now $T/current_now
echo 1 > $T/online                 # back to fixed
```
Do not set more than 9 V here: the MAX77779 is still charging from VBUS.

### 4. Driver loaded, inhibited
Enable `charger@6e` in the DT, load the module.
```
dmesg | grep ln8411                # "device ID 0x.., revision N"
L=/sys/class/power_supply/ln8411-charger
cat $L/charge_behaviour $L/temp $L/voltage_now   # inhibit; die temp in tenths of °C (expect 200-400); VBUS
```
If `temp` is far off, stop: the TDIE scale is unverified and the 90 °C stop depends on it.

### 5. First fast charge, capped low
```
echo 'module ln8411_charger +p' > /sys/kernel/debug/dynamic_debug/control
echo 3000000 > $L/constant_charge_current_max
echo auto > $L/charge_behaviour
dmesg -w | grep ln8411             # starting -> check-active -> adjust-cc -> cc
```
Watch every 2 s: `$L/current_now` (IBUS), `$T/voltage_now` (adapter), battery `current_now`, `voltage_now`, `temp`, `$L/temp`.
Expect at 3 A: IBUS ~0.8 A, adapter ~15-16 V, battery ~+3 A. Then 5000000, then 7413000 (IBUS ~1.85 A, adapter about 33 W).
Stop if the battery passes 40 °C, the die passes 80 °C, the adapter or the port is hot to the touch, or the battery current is over the cap by more than 10 %.

### 6. Edge cases
- Unplug in CC: dmesg "stop (the adapter left PPS)", MAX77779 `charge_behaviour` back to `auto`.
- `inhibit-charge` in CC: stops within one step, adapter back to fixed, MAX77779 auto.
- Non-PPS adapter: stays idle ("no PPS" in the debug log).
- Warm reboot in CC: after boot the MAX77779 is found in mode 0 and goes back to charging within 45 s.
- Let it reach CV (4.35 V) and the handover (IBUS×4 under 2.47 A): dmesg "handover", MAX77779 finishes to 4.48 V.

## Known gaps
- Battery `status` reads "Not charging" while the pump runs (the gauge takes status from the MAX77779). Cosmetic.
- No USB-port thermal zone yet (stock uses `usbc-therm-adc`); the cooling device is ready for one.
- Constant-power PPS adapters (Google's comp2 path) are not handled specially: the loop just holds at what the adapter gives.
- `si-fet-ovp-drive` is set as stock komodo does.
