<!-- SPDX-License-Identifier: MIT -->
# omamobile-device-komodo

Experimental first-light support for the Google Pixel 9 Pro XL (`komodo`,
Tensor G4 / `zumapro`). This package and descriptor are for development only;
Komodo is not a supported installer or release target.

The descriptor follows the first-light metadata recorded in
[#567](https://github.com/derekross/omarchy-mobile/pull/567). Its selected
development overlays only enable touchscreen and GPU nodes described by the
matching kernel board DTS. They are for attended experimental images, not a
supported release. The GPU overlay is usable only with this package's guarded
GPU start service: it writes a persistent attempt marker before loading
Panthor, while a modprobe blacklist prevents an earlier modalias load, and
leaves the GPU disabled on the next boot if the probe does not complete.
Internal Wi-Fi is deliberately excluded from the selected overlays;
the observed vendor-driver probe failed and the proposed DMA pool is not
qualified.

The package installs the device descriptor, USB networking configuration,
and the guarded GPU/root-ready services used by the one-device bring-up. It
contains no firmware, raw captures, phone identifiers, or per-device data.
`device/komodo/NOTES.md` and `device/komodo/BRINGUP-M1.md` record hardware
evidence and remaining work. The descriptor's NV partitions are for read-only
backup/check tooling; they are never placed on Linux's write allow-list.

## Idle power

The idle power service sets `gs_decon.screen_off=1` when the built-in
display driver exposes the parameter and its current value is zero.
On the next DPMS off the controller stops sending black frames. DPMS on
restarts them. This leaves the panel initialized, the modem online and
Wi-Fi connected. It does not enable system suspend.

To opt out, set `OMAMOBILE_KOMODO_STOP_FRAMES=0` in
`/etc/omamobile/komodo-idle-power.conf` and restart
`omamobile-komodo-idle-power.service`. Stopping the service restores the
default if the service changed it. The setting applies on the next blank.

## Haptics

The udev rule marks the `cs40l26_vibra` input event device for feedbackd
and gives the active seat access. It only takes effect when the kernel
registers that device. The board description and the `cs40l26.wmfw` DSP
firmware are separate prerequisites.

The current driver holds the DSP awake while bound. The package blocks
automatic module loading through udev pending idle power tests. For an
explicit load during bring-up, the module option caps each hardware
effect at 100 ms in case the stop event is lost.

## Offline package checks

```sh
./test/all
```

The test does not access a phone or load a driver.
