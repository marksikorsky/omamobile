# LN8411: pump stays in standby (SYS_STS 0xc2), fix 0007 and how to test

## What matches Google (ln8411_driver.c, bms 15-qpr2; 16 and 16-kernel-3 unchanged)
Byte for byte the same: hw_init (reset, TSBAT_EN_PIN, CTRL2 0x9a, dither, si-fet, VBAT_OVP, UCP 0x10, PMID2OUT_OVP 0x5 for rev != 1), the B0 mode tables (Google also uses them for every rev except 1, so rev 3 is right), set_mode, the CTRL1 order (OVPGATE_EN, QB_EN, 30 ms, CP_EN), the SYS_STS check. MAX77779 with reverse_12-en goes to mode 0 + CP_EN in Google's driver too.

## The one difference that matters
Preset = ratio x VBAT + 0.5 V (Google's too): +3 % over the ratio at 4:1 but +6 % at 2:1 (8.94/4.22 = 2.12). CONVERTER 0x09 has the bq25980 layout: VBUS_ERRORHI (bit 3) / VBUS_ERRORLO (bit 4) = the start window; outside it the pump sits in standby with no safety flag. Most likely cause; not proven without registers.

## Patches (linux-omamobile branch claude/project-thread-34o28e, HEAD 855ab9416)
- 0006-power-supply-ln8411-Give-the-pump-its-enable-delay-a.patch: your delay fix, unchanged (do not also apply the old 0006-...diff).
- 0007-power-supply-ln8411-Find-the-pump-s-start-window-dum.patch:
  1. preset from the LN8411's own VBAT ADC, as Google ("VBAT X mV (gauge Y mV)");
  2. standby at the first check + ERRORHI/LO: adapter 40 mV towards the window (never < ratio x VBAT, never > APDO), pump off/on, check again, up to 15 times ("start window: CONVERTER .., VBAT .., adapter A -> B mV");
  3. still not switching: one dump a session like Google's dump_all_regs ("register dump (...)", lines 00: .. 90:, bc:).
- Or ln8411-0006-0007-combined.diff on top of 0005.
Checked: W=1 LLVM arm64 clean, checkpatch --strict only the 2 old CHECKs.

## Test (50-60 %, Samsung, like step 5)
1. Build ln8411_charger.ko on 0001-0005 + 0006 + 0007 against build-tfp-ext; rmmod ln8411_charger; insmod the new one. Do not unload komodo_ln8411_ov.
2. echo auto > /sys/class/power_supply/ln8411-charger/charge_behaviour; dmesg -w | grep ln8411
3. Good: "start window" lines, then check-active -> adjust-cc, IBUS rises, battery current over 2.4 A. Run 2-3 min, watch tdie and tcpm hard resets, then inhibit-charge.
4. Bad: send the whole ln8411 dmesg with the dump + the tcpm log. CONVERTER, FLT_FLAG 0x12, COMP_FLAG 0x2a-0x2c, SAFETY 0x99-0x9c will say which (PIN_DIAG, TSBAT, PMID2OUT, VOUT). If ERRORHI persists after 15 steps, send the dump too: I will widen the step.
