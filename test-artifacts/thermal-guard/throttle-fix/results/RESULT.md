# Throttle fix (fae3c4d09 battery-thermal + max77779_battery) in the rv459 boot, 2026-12-24

Same slot-B review boot as `review-2026-12-23/459/results`. No load: temperatures were
emulated (`thermal-emul-test.sh all`, `emul_temp`), nothing was heated.

- Zones (`zones.txt`): big, mid, little, gpu, max77779-battery and **battery-thermal**
  (step_wise); cooling devices cpufreq-cpu0/4/7 and the GPU devfreq, all 0 at start.
- `max77779-battery 1-0036: Fuel gauge; firmware 3.8; device tree battery model present;
  temperature reported` (`dmesg-thermal.txt`).
- `4-thermal-emul.txt`: **RESULT: PASS**, 52 checks.
  - SoC zones: no step at 74 °C, steps from 76 °C up to the maximum at 96 °C, back to 0 at 45 °C,
    for big, mid, little and GPU.
  - battery-thermal: 35 °C nothing; 40.5 °C big 5, mid 4, little 2, GPU 3; 43.5 °C 8/7/5/5;
    46.5 °C 10/11/8/8; back to 40.5 °C the first row again; 37.5 °C all 0 (below 40 − 2 hysteresis).
- After the test (`zones-after.txt`): all zones 39 °C / battery 32.1 °C, every cooling device 0.
