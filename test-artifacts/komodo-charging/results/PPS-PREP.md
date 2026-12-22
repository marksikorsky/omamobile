# PPS-PREP: LN8411 bring-up without charging (2026-12-22, tfp #2, Mac USB cable)

Kernel `7.3.0-rc6-omamobile-komodo-tfp`, no slot writes, no kexec. Battery 100 %, 4.46 V, source = Mac USB-C (PD fixed 5 V, 3 A). Step 3 (PPS) and step 5 (fast charge) not run.

## 1. Modules

- `max77779_charger.ko` in `updates/` **already contains 0001** (strings "found handed to the charge pump", `charge_behaviour` lists `force-discharge`). Not rebuilt; a copy is kept in `/var/lib/k-pps/max77779_charger.ko.installed` (md5 745479d4…).
- `ln8411_charger.ko` = 0003 + 0005, built against `/work/build-tfp-ext` (vermagic tfp). `/var/lib/k-pps/ln8411_charger.ko`, sha256 82d910b1….
- Not in `updates/`, not in modules-load.d; `auto_start` = N (default).

## 2. DT

HSI2C10 (`/soc/usi@10ca00c0/i2c@10ca0000`, i2c-7) is already okay in the tfp tree with its pins. The charger node goes in with the trial module `komodo_ln8411_ov.ko` (live overlay from the 21.12 build, rebuilt for tfp, sha256 222c44e7…): `charger@6e` as in 0004, `power-supplies` = tcpc@25 (phandle 0x122), `cirrus,main-charger` = charger@69 (0x40), fuel gauge linked at runtime (it has no phandle; the module gives it 0x7ffffff4).

## 3. Plan steps

| Step | Result |
| --- | --- |
| 1. Chip on 0x6e | ok: `i2cdetect -y -r 7` shows 6e; DEVICE_ID 0x00 = 0xa0; reg 0x62 = 0x39 (revision 3) |
| 2. MAX77779 force-discharge | ok: Charging → `[force-discharge]`, status "Not charging", battery +286 mA → −467 mA; `auto` → Charging, +316 mA |
| 3. PPS | skipped (Mac has no PPS) |
| 4. Driver loaded, inhibited | ok: "device ID 0xa0, revision 3"; `charge_behaviour` `[inhibit-charge]`, status Not charging, online 0; die temp 375 (37.5 °C, battery 32.5 °C), plausible; `voltage_now` 0–6 mV: the VBUS ADC is behind the OVP gate, CTRL1 (0x0a) = 0x00 (gates and pump off), INT_STAT (0x0f) = 0x01 (VUSB inserted). "not starting: inhibited" every 10 s. |

## 4. Back to normal

`rmmod ln8411_charger` was clean. **`rmmod komodo_ln8411_ov` then caused an oops 7 s later** (`of_get_property` ← `of_device_uevent` ← `power_supply_changed_work`), and with panic=10 the phone rebooted itself. Cause: the trial module adds the `phandle` property to the fuel-gauge node from a static `struct property` in module memory; unloading frees that memory while the node still points at it. Also "OF: ERROR: memory leak … charger@6e" on overlay removal.

**Rule for step 5:** do not unload `komodo_ln8411_ov`; end a session with `rmmod ln8411_charger` or a reboot. Fix before any further use: allocate the fuel-gauge properties with kmalloc and remove them in exit (or make the module non-removable).

After the reboot (tfp #2): max77779 Charging, `[auto]`, battery Charging 100 %; ln8411 not loaded; fp (one storageproxyd), CP ONLINE, 4 cameras, GPU, idle-power, AoC, no failed units.

## 5. Wi-Fi without USB

`wlp1s0` 192.168.0.103 up; from the Mac: ping 3/3 (53–100 ms), ssh ok. After the oops one ssh stalled at the banner for about a minute, then worked.

## When the driver will start

PPS adapter online (`usb_type` PD_PPS), battery 3.5–4.25 V (gauge), battery 20–42 °C (gauge `temp`), charge-current limit ≥ 1 A, `charge_behaviour` = `auto`. After a handover, not again until the battery is under 4.0 V or the cable is replugged. Now: 4.46 V, so step 5 needs the battery run down to ≤ 4.1 V (about 75–80 %).
