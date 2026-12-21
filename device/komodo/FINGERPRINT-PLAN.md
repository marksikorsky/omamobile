<!-- SPDX-License-Identifier: MIT -->
# Fingerprint plan (komodo / zumapro): Qualcomm ultrasonic sensor

Status (2026-12-21): **research and plan; F0 (read-only) done on
`7.3.0-rc6-omamobile-komodo+ #11`; F2 (kernel side) passed by kexec on #13: the sensor's
rail, IPC interrupt and `/dev/qbt_*` work.** A draft AP-side kernel driver (`qcom,qbt-handler`), checked
against Google's GPL driver, builds `W=1 -Werror` clean and passes
`checkpatch --strict`, on the fork's linux-omamobile branch
`claude/project-thread-s6sojn`; it is untested on hardware. `[V]` is verified from a source named in the row, `[I]` is an
inference still to test.

The Pixel 9 Pro XL is **not** a Goodix phone. The Pixel 9a (`tegu`) stack
works end to end on the same SoC ([tegu FINGERPRINT-PLAN](../tegu/FINGERPRINT-PLAN.md)),
so Trusty, storageproxyd/RPMB, KeyMint, the chroot, the bridge and fprintd
carry over. What is new is the sensor side: Qualcomm's AP driver, TA and
vendor service. [kodiak's plan](../kodiak/FINGERPRINT-PLAN.md) is the
closest written plan for an ultrasonic Pixel, but its touch section is off:
the vendor driver does not go through `goog_touch_interface` (see 1.2).

## 1. Facts

### 1.1 The sensor

| What | Value | Source |
|---|---|---|
| Sensor | Qualcomm 3D Sonic (gen 2) ultrasonic UDFPS, on Pixel 9, 9 Pro, 9 Pro XL [V] | press; `device/google/caimito/fingerprint/ultrasonic_udfps.mk` |
| Bus | SPI owned by the secure world: the node sits under `/odm`, not under an SPI controller; `spi-max-frequency = 40 MHz` is for the TA [V] | GPL `zuma/zuma-board-ultrasonic-udfps.dtsi` (included by `zuma-caimito-common.dtsi`) |
| AP lines | `qcom,ipc-gpio = <&gpa7 6 active-high>`, pin `gpa7-6` EINT, pull-up; no finger-detect line in the shared dtsi [V]. Same pin as tegu's Goodix IRQ | same dtsi |
| Supply | S2MPG15 **LDO22S**, 1.85 V, `regulator-always-on` [V]. Must be on before the TA probes, as LDO15S on tegu [I] | same dtsi |
| AP driver | `qbt_handler.ko`, GPL-2.0, `google-modules/fingerprint/qcom/qfs4008` [V] | `kernel/devices/google/caimito` `BUILD.bazel` |
| TA | `qfs.app` in Trusty, TIPC port `com.android.trusty.qfs` [I: third-party notes, to confirm in F1 from the vendor image] | third-party notes |
| Vendor service | `qfp-daemon` + `libqfp*` from `vendor/qcom/fingerprint/qfp-service`, built with `biometric_suez_support` [V] | `ultrasonic_udfps.mk` |
| Light | none needed: ultrasonic, no LHBM (no panel work, unlike tegu) [V] | |
| AoC clock | an AoC sysfs knob `udfps_set_clock_source`; third-party notes say source 1 can wedge the AoC [I] | third-party notes |

### 1.2 The vendor driver's interface (what qfp-daemon expects)

From Google's `qbt_handler.{c,h}` (android-gs-akita-android16):

- Two char devices of class `qbt`: `/dev/qbt_fd` (minor 0) and `/dev/qbt_ipc` (minor 1).
- `qbt_ipc` read: one `int` (`FW_EVENT_FINGER_DOWN 1`, `_UP 2`, `_IPC 3`); IPC on the IPC line's falling edge.
- `qbt_fd` read: `struct { u32 num_events; struct { timespec64 ts; int x, y, id, state; bool touch_valid; } ev[128]; }`.
- ioctls are plain numbers 100-112 (`IS_WUHB_CONNECTED`, `SEND_KEY_EVENT`, `ENABLE/DISABLE_IPC`, `ENABLE/DISABLE_FD`, `CONFIGURE_TOUCH_FD` (refused), wakelock, `GET_TOUCH_FD_VERSION` (3), `CONFIGURE_TOUCH_FD_V2`, `INTR2_TEST`, `CONFIGURE_TOUCH_FD_V3`) and 1000 (`LPTW_TOUCH`).
- Touch: a generic `input_handler` on any `EV_ABS` device whose `uniq` starts with `google_touchscreen` (not GTI; GTI only feeds the lock-screen tap path). X and Y are both scaled by `(left + right) / (ABS_MT_POSITION_X max + 1)`; down needs the area, up is leaving the area grown by a quarter on each side.

- Finger-detect line (absent here) events go to `qbt_fd` with `touch_valid = false`; each node opens once (`-EBUSY`); a close drops the wakelock; a successful read returns **0**, not the byte count; the V2/V3 configure size follows the config's `version` field.

Our draft driver (`drivers/misc/qcom-qbt.c`) implements this, checked line
by line against the GPL source on 2026-12-21, with these differences: a
`touchscreen` phandle (or the first direct MT device) instead of the `uniq`
match (our touchscreen's `uniq` is empty, F0), no workqueue (touches handled
in the input callback), the large area for V2 configs too, and
`ipc-gpios`/`finger-detect-gpios`/`intr2-gpios`/`vdd-supply` bindings.

### 1.3 What already exists

| Piece | State |
|---|---|
| Trusty driver (`drivers/trusty`) and the disabled `trusty` node in `zumapro.dtsi` | in our kernel, used by tegu [V] |
| Trusty on Mark's komodo kernel (#11) | **already up**: `trusty/status = okay`, `/dev/trusty-ipc-dev0` exists, `CONFIG_TRUSTY=m`, `TRUSTY_VIRTIO_IPC=m`, `GOOGLE_GSA_TRUSTY=y` (the AoC needs it) [V, F0] |
| Komodo board DTS | upstream PR linux-omamobile#276 (others', open): has touch (`syna,s3908`), no trusty `okay`, no fingerprint, no S2MPG15 LDO22S [V] |
| Trusty on komodo under mainline | third-party notes report `/dev/trusty-ipc-dev0` and a KeyMint round trip on komodo (their kernel; ours untested) [I] |
| Chroot + bridge + `omamobile_udfps` + PAM | works on tegu; Goodix-specific bits: `TA`, HAL name, `/dev/goodix_fp`, panel/LHBM (`omamobile-fp-chroot`, `extract-fingerprint-vendor`) [V] |

### 1.4 Open unknowns

1. What `qfp-daemon` needs besides `/dev/qbt_*` and Trusty [U]. F1 shows it links `libqfpsuez.so`, `libsensorsuez.so` and `libsueznanoappclients.so`: "suez" looks like a client of a sensor nanoapp on the AoC, so it may need the AoC sensor stack (which runs on komodo through USF) [I]. Biggest unknown.
2. ~~Whether `qfs.app` is loaded by apploader~~: yes, `trusty_apploader /vendor/firmware/qfs.app`, on `ro.vendor.trusty.storage.fs_ready=1`, i.e. stock loads it only after storageproxyd is up [V, F1]. Whether the TA works, or even loads, without storage is untested.
3. Whether LDO22S is on at hand-off (it is not described in our DT: F0 shows no S2MPG15 regulator at all), and whether the AoC clock knob matters (no `udfps_set_clock_source` on our kernel).
4. Komodo-specific overrides of the shared udfps dtsi (finger-detect or intr2 lines).

### 1.5 Stock vendor files (F1, `CP4A.261105.040.A1`, vendor ext4)

- `bin/hw/qfp-daemon`: AIDL `IFingerprint/default`, `vendor.qti.hardware.fingerprint.IQfpExtendedFingerprint/default`, `com.google...IFingerprintDebug/default`; `user system`, groups `system drmrpc input wakelock`, `BLOCK_SUSPEND WAKE_ALARM`.
- Libraries: `libqfp-service.so`, `libqfpsuez.so`, `libqfputils.so`, `libqfstrusty_intf.so`, `libsensorsuez.so`, `libsueznanoappclients.so`, `aconfig_ultrasonic_udfps_flags_c_lib.so`, fingerprint AIDL V3 and the Google `fingerprint-ext-V3` and QTI AIDL NDK libs.
- `firmware/qfs.app`; Rust Trusty KeyMint, Trusty Gatekeeper, `storageproxyd`, `trusty_apploader`, `vndservicemanager` as on tegu (plus a Citadel KeyMint, not needed).
- rc: `/dev/qbt_fd`, `/dev/qbt_ipc` owned by `system`, 0660; data in `/data/vendor/misc/qti_fp` and **`/mnt/vendor/persist/qti_fp`** (per-phone sensor calibration on `persist`: read-only copy only, like cheetah's `persist:/ss`); `persist.vendor.qfp.enable_pv "12 0 0"`; factory builds poke the touchscreen's `int2` sysfs (INTR2 goes through the touch IC, not a qbt GPIO).

## 2. Plan (gates)

Same rules as tegu: nothing on the phone without Mark; no RPMB write without
his explicit go and a fresh NV backup.

- **F0, read-only on the phone. Done 2026-12-21** (section 4 commands): Trusty up (above); no `qbt`/`odm` node, no `CONFIG_QCOM_QBT`; `sg` built as a module, not loaded; touchscreen `Synaptics TouchComm Touchscreen` on `spi0.0` (`111d0000.spi`), full MT (slot, tracking id, X/Y), `uniq` empty; no S2MPG15 regulators in `regulator_summary`; `persist`, `trusty_persist`, `trusty_userdata`, `mfg_data` present; factory image on the Mac is `CP4A.261105.040.A1`.
- **F1, offline on the Mac.** From the komodo factory image matching the phone's last stock build: `qfp-daemon`, `libqfp*`, its init `.rc` and VINTF fragment, `qfs.app`, Rust Trusty KeyMint/Gatekeeper, `storageproxyd` (and its `-r/-p/-t` args in the rc), `trusty_apploader`. Read the rc and strings for the device nodes, props and services (unknown 1). Add a `komodo` case to `tools/extract-fingerprint-vendor`. Check `qcom-qbt.c` against the GPL driver.
- **F2, kernel, reversible (kexec or RAM boot).** On top of the phone's tree (Trusty already on): the S2MPG15 LDO22S 1.85 V always-on, the sensor node; `CONFIG_TRUSTY*`, `CONFIG_QCOM_QBT=m`, `CONFIG_CHR_DEV_SG=m`, `CONFIG_DMABUF_HEAPS_SYSTEM=y`. Pass: `/dev/trusty-ipc-dev0`, `/dev/qbt_ipc`, `/dev/qbt_fd`, no Trusty panic; keep CPU hotplug off (tegu's rule).
- **F3, chroot stages without RPMB. Done 2026-12-21: no.** `trusty_apploader qfs.app` with no storageproxyd printed only the linkerconfig warning and hung until `timeout` killed it (rc 124); afterwards the apploader port answered ETIMEDOUT and `qfs` ENOTCONN. No Trusty log, no panic, AoC alive; reboot restored it. The loader needs secure storage, as stock's `fs_ready` gate says: F4 comes first.
- **F4, IRREVERSIBLE: first storageproxyd/RPMB write. Mark chose it 2026-12-21 05:16 ("Сразу настоящий RPMB", as on the 9a; he accepts that stock on slot A may lose its fingerprints and keys).** Through the runner's komodo case (section 2c), never by hand: fresh NV backup first, Linux-owned TD/TDP images, one storage proxy per boot.
- **F5, service and unlock.** `qfp-daemon` in the chroot with `/dev/qbt_*`, bridge, `fprintd-enroll`, `fprintd-verify`, lock screen. The runner's `komodo` case (TA `qfs.app`, HAL `qfp-daemon`, `/dev/qbt_*`, module `qcom_qbt`, `props-komodo.conf`) exists, capped at the `keys` stage; F5 lifts the cap once qfp-daemon's props, the `persist:/qti_fp` copy and the panel values are in.

Sensor DT for F2, in the board file, `disabled` and turned on by an overlay (S2MPG15 node as in #276's PMIC layout):

```dts
fingerprint {
	compatible = "qcom,qbt-handler";
	status = "disabled";
	ipc-gpios = <&gpa7 6 GPIO_ACTIVE_HIGH>;
	touchscreen = <&touchscreen>;
	vdd-supply = <&udfps_1v85>;
	pinctrl-names = "default";
	pinctrl-0 = <&fp_ipc>;	/* gpa7-6, EINT, pull-up */
};
```

## 2a. F2 runbook (kernel, kexec; Mark approved preparing it 2026-12-21, each phone step still needs his go)

Kernel branch: marksikorsky/linux-omamobile `claude/project-thread-s6sojn`:
`1a2969884`, `a9b79f9bd` (qcom-qbt driver), `58463bace`, `08913cf11` (S2MPG15 LDO22S),
`87e99b585` (komodo DT, node `disabled`; the board commit under it is only
a base). Overlay for the live tree: `device/komodo/overlays/fingerprint-f2.dtso`.
`bin/omamobile kexec` takes `KEXEC_DTB=FILE`.

**F2.0, Mac, offline.** In the worktree that built `#11`: cherry-pick `1a2969884 a9b79f9bd 58463bace 08913cf11` (the DT commit is for a flashed DTB later, not needed for kexec); `scripts/config -m QCOM_QBT`; build with `KERNEL_DIR=… KERNEL_OUT=… bin/omamobile kernel`. Check `make -s kernelrelease` equals the phone's `uname -r`, so the phone's installed modules (Trusty, touch) load. Copy `drivers/misc/qcom-qbt.ko` aside.
- Stop if: the release differs (then the new boot has no modules: fix LOCALVERSION first).

**F2.1, read-only on the phone.** `ls /proc/device-tree/__symbols__ | grep -E '^(acpm_ipc|pinctrl_alive|gpa7)$'` (all three must be there); then on the Mac:
```sh
tools/phone-ssh 'cat /sys/firmware/fdt' > /tmp/live.dtb
cpp -nostdinc -undef -D__DTS__ -x assembler-with-cpp -I $KERNEL_DIR/include \
  device/komodo/overlays/fingerprint-f2.dtso | dtc -@ -q -I dts -O dtb -o /tmp/f2.dtbo -
fdtoverlay -i /tmp/live.dtb -o /tmp/f2.dtb /tmp/f2.dtbo
dtc -q -I dtb -O dts /tmp/f2.dtb | grep -A6 'fingerprint {'
```
- Stop if: a label is missing or fdtoverlay fails.

**F2.2, kexec (changes the running kernel; Mark's go).** Log stream first (`tools/phone-ssh 'dmesg -w' > logs/komodo-f2-kmsg.log &`), `systemctl stop omamobile-modem` (about 40 s), then `KEXEC_DTB=/tmp/f2.dtb KERNEL_OUT=… bin/omamobile kexec`. The new boot has no modem, AoC or GPU session (kexec's masks); USB may not come back, so use Wi-Fi SSH.
- Expect: the phone answers with a new boot id.
- Stop if: no answer in 2 min: wait for the watchdog, then ask Mark for Power held ~30 s. Rollback: `systemctl reboot` (slot B is untouched).

**F2 try 1 (2026-12-21, #12 by kexec):** LDO22S read failed with -EIO and took the whole `s2mpg15-regulator` probe down (cameras deferred, `qcom-qbt` without supply). Cause: the sub-PMIC's regmap in `sec-acpm.c` allowed registers only up to LDO15S; fixed in `08913cf11`. Also: `kexec_file_load` ignores `--dtb` silently, so `KEXEC_DTB` now uses `kexec -c`; read the live tree from `/sys/firmware/fdt` (a `tar` of `/proc/device-tree` after a removed test overlay oopsed); the Trusty modules don't load under kexec's masks, so `/dev/trusty-ipc-dev0` is absent in that boot (fine for F2).

**F2 try 2 (#13):** LDO22S readable, but the firmware hands it over at **1.80 V** and the driver can't set its voltage, so stock's 1.85 V as min = max was refused (-EINVAL) and the S2MPG15 probe failed again. The DT and overlay now take 1.80-1.85 V (nothing changes the voltage); the sensor runs 50 mV under stock's Android setting [I: within its tolerance].

**F2 try 3 (#13 + overlay 4b2d153): passed, 2026-12-21.** No S2MPG15 errors; `udfps-1v8` 1800 mV, 0 users before the module; `insmod qcom-qbt`: `touch from Synaptics TouchComm Touchscreen (width 13440)`, `IPC irq 89, finger-detect no, intr2 no`, `qbt_key_input`; `/dev/qbt_fd` (503,0) and `/dev/qbt_ipc` (503,1); rail on, 1 user (`fingerprint-vdd`), 1800000 uV; `89: gpa7 6 Edge qbt-ipc` 0; cameras probe (no deferred devices); no oops. Note for F3: under kexec's masks the Trusty modules don't load (komodo's audio modprobe config blacklists them; only the AoC start loads them), so F3 needs a normal boot or a manual `modprobe` of the Trusty modules.

**F2.3, read-only checks, then one module.** Copy the module after the jump (`/run` is new): `tools/phone-ssh 'cat > /run/qcom-qbt.ko' < qcom-qbt.ko`. As root on the phone:
```sh
cat /sys/kernel/debug/regulator/regulator_summary | grep -i udfps   # udfps-1v8, 0 users, off or on
insmod /run/qcom-qbt.ko && dmesg | tail -5      # "IPC irq N, finger-detect no, intr2 no"; "touch from Synaptics TouchComm Touchscreen"
ls -l /dev/qbt_fd /dev/qbt_ipc
cat /sys/kernel/debug/regulator/regulator_summary | grep -i udfps   # 1 user, 1800 mV, on
grep qbt /proc/interrupts
```
- Pass: both nodes, rail on at 1800 mV, the touchscreen connected, touch still works.
- Stop if: the regulator refuses (hand-off voltage outside 1.80-1.85 V: record it, don't widen further), or any oops. Rollback: reboot.
- Risk: low to medium (a new rail on; stock keeps it always on).

## 2b. F3 runbook: load qfs.app without storage (normal boot, no RPMB)

The runner (`omamobile-fp-chroot`) starts storageproxyd at every stage, so
F3 loads the TA by hand in a throwaway mount namespace instead. Nothing
starts storageproxyd and `/dev/sg*` stays out of the chroot, so nothing can
reach the RPMB. Stock loads `qfs.app` only after `fs_ready`; whether
Trusty's app loader accepts it without storage (it may check a rollback
version there) is what F3 finds out. Either answer is useful.

**F3.0, Mac, offline.** `tools/extract-fingerprint-vendor -d komodo -o ~/komodo-work/fp-komodo <factory zip>` (from this branch). Then stream only the tree to RAM on the phone: `tar -C ~/komodo-work/fp-komodo -cf - root | tools/phone-ssh 'mkdir -p /run/fp-test && tar -C /run/fp-test -xf -'`.

**F3.1, read-only, on a normal #11 boot (the AoC start loads Trusty).**
```sh
ls -l /dev/trusty-ipc-dev0 /dev/dma_heap/system   # modprobe system_heap if the heap is missing
python3 - apploader qfs < omamobile-tipc-probe     # from the Mac: tools/phone-ssh 'python3 - apploader qfs' < packages/omamobile-fingerprint/lib/omamobile-tipc-probe
```
- Expect: `com.android.trusty.apploader: open`, `com.android.trusty.qfs:` an error (not loaded).

**F3.2, load (reversible by reboot).** As root:
```sh
unshare -m sh -c '
  R=/run/fp-test/root
  mkdir -p $R/dev/dma_heap $R/proc
  mount -t tmpfs dev $R/dev && mkdir -p $R/dev/dma_heap
  for n in trusty-ipc-dev0 dma_heap/system null; do touch $R/dev/$n; mount --bind /dev/$n $R/dev/$n; done
  mount -t proc proc $R/proc
  env -i LD_LIBRARY_PATH=/vendor/lib64:/system/lib64 \
    timeout 60 chroot $R /vendor/bin/trusty_apploader /vendor/firmware/qfs.app
  echo rc=$?'
dmesg | tail -20      # trusty-log lines from the TA or the loader
```
then the probe of F3.1 again.
- Pass: `com.android.trusty.qfs: open`.
- Useful fail: the loader's error and Trusty's log (for example a storage or rollback refusal: then the TA needs F4 first).
- Stop if: a Trusty panic or an AoC crash in dmesg; do not retry in the same boot (a timed-out load may still finish: probe first). Rollback: reboot.

## 2c. F4 runbook: secure storage through the runner (IRREVERSIBLE)

Approved by Mark 2026-12-21 05:16. Everything below runs on a normal #11
boot with the F2 kernel bits (the AoC start loads Trusty; the qbt driver is
not needed before F5). One storage proxy per boot: if a step fails after
storageproxyd started, collect the logs and reboot, never start again in the
same boot.

**F4.0, before anything (stop if one fails).**
1. Fresh NV backup, taken after the last stock boot: `tools/nv-backup -d komodo ~/komodo-work/nv-<date>` from a tree that has `device/komodo/device.conf`, then `tools/nv-backup -d komodo --check` against it. Also a read-only `dd` of `trusty_persist` and `trusty_userdata` (found by `PARTNAME` in `/sys/class/block/*/uevent`, ro=1) to the Mac, hashed on both sides. These two are stock's Trusty stores: the only way back for stock on slot A.
2. The package: `omamobile-fingerprint` from the repo (shim, bridge, unit), then `systemctl mask omamobile-fp` so nothing starts at boot, then this branch's `omamobile-fp-chroot` and `props-komodo.conf` over the installed ones. Google's tree from F3.0 under `/usr/lib/omamobile-fp/root` (`MANIFEST`, `SOURCE` beside it).
3. The store images, as tegu F4b, in `/var/lib/omamobile-fp` (0700, never copied off the phone):
   ```sh
   install -d -m 0700 /var/lib/omamobile-fp
   truncate -s 128M /var/lib/omamobile-fp/td.img && chmod 600 /var/lib/omamobile-fp/td.img
   dd if=/dev/<trusty_persist node> of=/var/lib/omamobile-fp/tdp.img bs=1M && chmod 600 /var/lib/omamobile-fp/tdp.img
   ```
   `tdp.img` is the same size as the partition. Never map the real partitions.
4. Check the stock rc's storageproxyd line in the extracted tree (`grep -r storageproxyd /usr/lib/omamobile-fp/root/vendor/etc/init`): expect `-r` an sg node, `-p /data/vendor/ss -t ufs`, `-f 0:` trusty_userdata and `-f persist/0:` trusty_persist, as on the 9a. Stop if it differs (the runner copies the 9a's mapping).
5. `omamobile-fp-chroot check`: RPMB found (`modprobe sg` first), no missing image.

**F4.1, the write (once, this boot).**
```sh
systemd-run --unit=omamobile-fp-stage -p KillMode=mixed \
  /usr/lib/omamobile-fp/omamobile-fp-chroot start apploader
journalctl -u omamobile-fp-stage -f    # until "stage apploader running" or an error
python3 /usr/lib/omamobile-fp/omamobile-tipc-probe apploader qfs keymint gatekeeper
```
- Pass: "secure storage ready", "qfs.app loaded", `com.android.trusty.qfs: open`.
- Stop on: RPMB authentication/MAC/counter errors, no `fs_ready` in 60 s, a Trusty panic, an AoC crash. No retry loop; save `journalctl -u omamobile-fp-stage`, `dmesg`, `/dev/trusty-log0` if present.
- After: `systemctl stop omamobile-fp-stage` (storageproxyd stops last). Rollback: the RPMB can't be rolled back; for Linux, reboot and delete the two images.

**F4.1 result, 2026-12-21: passed.** NV backup of 10 partitions checked SAME; stock `trusty_persist`/`trusty_userdata` copied to the Mac with hashes. Stock's line (`init.zumapro.board.rc`) is the 9a's: `-r /dev/sg1 -p /data/vendor/ss -t ufs -f 0:trusty_userdata -f persist/0:trusty_persist -m trusty_userdata`. Log: one UNIT ATTENTION on the first RPMB access, backing files `ss-td`/`ss-tdp` found, `fs_ready`, "qfs.app loaded"; probe: apploader, qfs, keymaster, gatekeeper all open. No RPMB errors, panics or AoC crashes. The extractor now also takes `vendor/etc/init` for komodo.

**F4.2, next boot: KeyMint and Gatekeeper.** `start keys` the same way; pass: both HALs stay up and the probe opens `keymint` and `gatekeeper`.

**F4.2 result, 2026-12-21: passed.** Next boot, stock #11: storage up again cleanly, qfs.app loaded, KeyMint (IKeyMintDevice, IRemotelyProvisionedComponent, ISecureClock, ISharedSecret; HAL 500) and Gatekeeper registered, "stage keys running" in about 3 s. No RPMB errors, panics or AoC crashes.

## 2d. F5a: first run of qfp-daemon (by hand, inside a running `keys` stage)

The runner stops at `keys` on komodo; qfp-daemon is tried by hand first, to
learn what it needs, before it becomes the `hal` stage.

**F5a.0, Mac, offline (read-only).** In the extracted tree (`~/komodo-work/fp-komodo/root`, re-extracted with `vendor/etc/init`):
```sh
cd ~/komodo-work/fp-komodo/root/vendor
cat etc/init/qfp-daemon.rc; grep -rn -i 'qfp\|qbt\|udfps\|fingerprint\|suez' etc/init/ | grep -v '^etc/init/qfp-daemon.rc'
for f in bin/hw/qfp-daemon lib64/libqfp-service.so lib64/libqfputils.so lib64/libqfstrusty_intf.so \
         lib64/libqfpsuez.so lib64/libsensorsuez.so lib64/libsueznanoappclients.so; do
  echo "== $f"; strings -n 6 "$f" | grep -E '^/(dev|data|mnt|sys|vendor|proc)/|persist\.|vendor\.qfp|ro\.|qbt|suez|chre|aoc|socket|\.so$' | sort -u
done
```
Save the output to `/mnt/project-files/komodo-fingerprint/F5-strings.txt`. Nothing here touches the phone.

**F5a.1, phone, one boot, after F4.2 passed.** A boot that has both the sensor node (F2's kernel bits, the overlay or a DTB with `fingerprint` okay) and Trusty loaded. Then:
```sh
modprobe qcom_qbt && ls -l /dev/qbt_fd /dev/qbt_ipc    # before the stage, so the runner binds them
systemd-run --unit=omamobile-fp-stage -p KillMode=mixed /usr/lib/omamobile-fp/omamobile-fp-chroot start keys
# once "stage keys running":
timeout 30 /usr/lib/omamobile-fp/omamobile-fp-chroot run /vendor/bin/hw/qfp-daemon 2>&1 | tee /var/lib/omamobile-fp-f5a.log
```
- Expect a failure with a reason (a missing prop, file, service or the AoC "suez" link): that is the point. Pass would be qfp-daemon registering `IFingerprint/default`.
- Stop on a Trusty panic or an AoC crash. Calibration (`persist:/qti_fp`) is not given yet: never mount `persist`; a read-only copy comes in F5b once we know the daemon wants it.
- After: `systemctl stop omamobile-fp-stage`; reboot before the next storage start.

**F5a.1 result, 2026-12-21: the sensor answers.** Slot B #13 (rolled back to #11 afterwards), stage `keys`, then qfp-daemon by hand for 30 s: "Added Fingerprint AIDL service"; through qfs.app `getSensorPropsVer` status 0, QFS4008, fw 40, strength 3, 4 enrollments max. Then `qfp_init` fails -402: `openFrameworkVer` -402, `loadBGEBinsVer` -110, no `/mnt/vendor/persist/qti_fp/vfs_bge.dat`, no `/data/vendor/misc/qti_fp/vfs_calib.dat`, "Error data magic code 0/0, expect 424c4143" ("CALB"). Harmless for now: no Power HAL, no Suez client, no IStats, no `/sys/class/fts/touch_aoi/aoi_set`, `cbge_info_0..7` unset. No crash or panic; the daemon then waits for events.

## 2e. F5b: the factory calibration, read-only

`vfs_bge.dat` (background estimation) is per-phone factory data in `persist:/qti_fp`. `vfs_calib.dat` lived on stock's userdata, which Arch replaced; the daemon may rebuild it from the BGE (stock writes it to `/data`), so only `persist` is copied. `persist` is never mounted and never opened for writing.

**F5b.0, offline (preferred; nothing on the phone is read).** The NV backup already holds `persist` if it is among its 10 partitions. On the Mac, work on a copy of that image:
```sh
cp persist.img /tmp/persist-copy.img        # the backup itself is never opened
debugfs -R 'ls -l /qti_fp' /tmp/persist-copy.img
mkdir -p ~/komodo-work/qti_fp && debugfs -R 'rdump /qti_fp ~/komodo-work/qti_fp' /tmp/persist-copy.img
sha256sum ~/komodo-work/qti_fp/qti_fp/*
```
(debugfs opens read-only without `-w`.) If `persist` isn't in the backup: the same commands on the phone against the partition found by `PARTNAME=persist`, after checking `ro=1` and that it is not mounted, as the runner's `persist_dump` does.

**F5b.1, install (Linux-owned copy).** On the phone:
```sh
install -d -m 0700 /var/lib/omamobile-fp/persist-qti_fp /var/lib/omamobile-fp/persist-qti_fp.orig
# the files from F5b.0, mode 0600, into both; .orig is never bound and stays as copied
sha256sum /var/lib/omamobile-fp/persist-qti_fp.orig/* > /var/lib/omamobile-fp/persist-qti_fp.orig/SHA256SUMS
```
The runner binds `persist-qti_fp` read-write into the chroot (the daemon may update it); `.orig` is the way back. Never copied off the phone or committed (per-phone data).

**F5b.2, run.** As F5a.1 (slot B #13, `start keys`, qfp-daemon by hand for 30 s). Pass: `loadBGEBinsVer` and `qfp_init` succeed, the daemon reaches its event loop. If `vfs_calib.dat` is still required and not rebuilt: stop and report; that would need a factory calibration we don't have.

**F5b.0 result, 2026-12-21: nothing to copy.** `persist:/qti_fp` is empty, today and in the stock-era backup of 12-13 (same files, same hashes); no `vfs_bge`/`vfs_calib`/`cbge_info` strings in any of the 10 NV images or `mfg_data`. So this phone never had a factory BGE file: the stock daemon makes its own (repair shops also report that the 9 Pro needs no calibration tool after a screen swap, only a new enrollment). The -402/-110 are then the daemon's own first-time path failing, not missing factory data.

## 2f. F5b': why the daemon's own BGE capture fails (diagnostic, same risk as F5a)

Leading guess: -110 is ETIMEDOUT. The TA asks the sensor for a capture and waits for the sensor's IPC line (gpa7-6 → `/dev/qbt_ipc`); if that interrupt never fires (wrong line, polarity, pull, or the sensor not driving it), every capture times out. Second guess: the daemon wants touch or display state (int2, `aoi_set`) before it captures.

Run as F5a.1 (slot B #13, `start keys`), with:
1. Verbose logs: in `/var/lib/omamobile-fp/props.conf` (applied last) `log.tag.QFP=V` and `persist.vendor.qfp.log_to_file=1`.
2. Before and after: `grep -i qbt /proc/interrupts`, `cat /sys/kernel/debug/gpio | grep -i gpa7`, `findmnt -S /dev/sda1` (must be empty: real persist never mounted).
3. The daemon under strace from the host: start it with `omamobile-fp-chroot run /vendor/bin/hw/qfp-daemon &`, then `strace -f -tt -X raw -e trace=ioctl,openat,read,poll,ppoll -p <host pid> -o /var/lib/omamobile-fp-f5b/strace.txt` for 30 s.
4. After: `ls -la` of `persist-qti_fp` and `data/vendor/misc/qti_fp` (did it create a BGE?).

Read: the ioctls on `/dev/qbt_ipc` (102 ENABLE_IPC?) and whether a `read` on it ever returns; the IPC IRQ count; the TA call that returns -110. If the IRQ count stays 0 while the daemon waits, the IPC line is the fault (next: polarity/edge, or the line in the stock DT). If it fires, the fault is further up.

**F5b' result, 2026-12-21.** IPC IRQ 0 → 1 (fires once, after the last TA call); ioctls on `qbt_fd` all return 0 (ENABLE_IPC, wakelocks, GET_TOUCH_FD_VERSION, CONFIGURE_TOUCH_FD_V3, IS_WUHB_CONNECTED); `read` on `qbt_ipc` returns 0, which matches Google's `qbt_handler.c` (it returns `copy_to_user`'s remainder), so not a driver bug. `openFrameworkVer` -402 comes back in 0.2 ms and `loadBGEBinsVer` -110 in 1.3 ms with no IRQ pending: the TA refuses at once, it is not waiting for the sensor. The cause is `vfs_calib.dat`: "Error data magic code 0/0, expect 424c4143" (bytes `CALB`). Nothing was written.

## 2g. F5c: find the CALB calibration (offline, read-only)

The TA wants a `vfs_calib.dat` that starts with `CALB`. Stock kept it in `/data/vendor/misc/qti_fp` (wiped with stock userdata), so stock must be able to rebuild it after a factory reset from something that survives one. Candidates: `mfg_data`, `persist`, Trusty's stores (stock `trusty_persist`/`trusty_userdata`, RPMB), a download (the 9a's ABL carries a `storage.googleapis.com/hardware-mfg-data-ext-sacal/%s.signed.cal` template with `oem udfps get-cal-url`/`update-cal`).

On the Mac, on copies of the backups (nothing on the phone):
```sh
for f in <NV images> mfg_data.img trusty_persist.img trusty_userdata.img persist.img; do
  printf '%s ' "$f"; grep -c -a -e CALB -e BLAC "$f"; done
LC_ALL=C grep -obUaP 'CALB' mfg_data.img | head      # offsets, if any
strings -n 6 <factory abl.img> | grep -i -E 'udfps|qfp|qfs|cal-url|update-cal|sacal|signed.cal'
strings -n 6 vendor/lib64/libqfp-service.so | grep -i -E 'calib|CALB|vfs_|download|url|mfg' 
```
If `CALB` sits in `mfg_data` (or a `udfps` area that ABL fills): copy those bytes into `vfs_calib.dat` in the Linux-owned `data/vendor/misc/qti_fp` and rerun F5a. If ABL has `oem udfps get-cal-url` on komodo too: that URL names this phone's signed calibration file (its serial goes in it, so it is private), and `fastboot oem udfps update-cal` would write it into `mfg_data`, a write to an NV partition: Mark's explicit yes first, after a fresh backup.

**F5c result, 2026-12-21.** No `CALB` or `vfs_calib` in any backup (today's 10 NV images, the pre-Linux 12-13 set of about 60 partitions without userdata). Komodo's ABL has the 9a's calibration commands: `oem udfps status`, `get-cal-url`, `get-cal-url-chip`, `update-cal`, "udfps data is not valid", `udfps_init`, `init_udfps_display_type`, an `@QFSP` magic and the `hardware-mfg-data-ext-sacal/%s.signed.cal` URL. libqfp-service has its own BG-E calibration (`QfpCalibTest::calibrationBge`, `QFP_CMD_FULL_CALIBRATION`, `updateTovfs`), so the file may also be made on the phone.

## 2h. F5d: what ABL knows, then self-calibration

1. Read-only, no reboot: `cat /proc/bootconfig /proc/cmdline | tr ' ' '\n' | grep -i -E 'udfps|qfp|qfs|fingerprint'`; `find /proc/device-tree/chosen -iname '*udfps*' -o -iname '*fp*'`. ABL's `init_udfps_display_type` may hand something to the kernel. On the Mac: `grep -c -a QFSP` over the mfg_data copies (ABL's magic, maybe the calibration's header in `mfg_data`).
2. Read-only, next bootloader visit (one reboot): `fastboot oem udfps status`. It says whether ABL finds valid calibration data and where. No `update-cal`.
3. If there is no data: self-calibration. The daemon's BG-E calibration is a factory/debug call (`IQfpExtendedFingerprint` or `IFingerprintDebug`), so it needs a binder client in the chroot. First list the methods: `strings vendor/lib64/vendor.qti.hardware.fingerprint.aidl-V1-ndk.so com.google.hardware.biometrics.fingerprint.fingerprint-ext-V3-ndk.so | grep -E '^[a-z][A-Za-z]+$|vendor\.qti|Calib|Bge|calib'` and the same for the debug AIDL inside qfp-daemon. Then a small client for that one call (built like the bridge).
2b. Google's copy (Mark asked 06:51): in the same bootloader visit, `fastboot oem udfps get-cal-url` and `get-cal-url-chip` (they only print). Download that URL on the Mac (`curl -fo ~/komodo-work/private/udfps/<name>.signed.cal`; the URL holds the phone's id: it goes nowhere else). Look at it offline: size, magic (`CALB`? `QFSP`?), where the signature ends. If it holds a `CALB` block, first try it as `vfs_calib.dat` in the Linux-owned `data/vendor/misc/qti_fp` (no NV write, undone by deleting it).
4. Only if 1-3 fail: `get-cal-url` + download + `update-cal` writes `mfg_data` (an NV partition): Mark's explicit yes first, after a fresh backup.

**F5d steps 1 and 3, 2026-12-21.** ABL hands nothing to the kernel (no udfps/qfp in bootconfig, cmdline or `/chosen`); no `QFSP` in `mfg_data`. The methods: `IQfpExtendedFingerprint` (openFramework, calibTest, captureAirImage, ...) and Google's `IFingerprintExt.onPreEnroll(ICalibrationCallback)` with `onCalibrationStarted/Finished/Error(int)`. Stock calibrates through `onPreEnroll` before the first enrollment, so that is the call.

## 2i. F5e: the pre-enroll calibration call

`fingerprint/calib/omamobile-fp-calib.c`: gets `IFingerprint/default`, takes its binder extension, calls the transaction given with `--code` with a callback binder, prints every callback. The runner binds it into the chroot as `/omamobile/omamobile-fp-calib` when `/usr/lib/omamobile-fp/omamobile-fp-calib` exists. The AIDL is not public, so first, on the Mac, read from `fingerprint-ext-V3-ndk.so`:
```sh
strings -n 8 lib64/com.google.hardware.biometrics.fingerprint.fingerprint-ext-V3-ndk.so | grep -E 'com\.google\.hardware|^[0-9a-f]{40}$'   # descriptors, hash
llvm-objdump -d --demangle lib64/com.google.hardware.biometrics.fingerprint.fingerprint-ext-V3-ndk.so |
  awk '/BpFingerprintExt::onPreEnroll/,/ret$/' | grep -E 'mov\s+w1|AIBinder_transact'   # the code (w1 before the transact)
```
Build: `make -C fingerprint NDK=... CHROOT=~/komodo-work/fp-komodo/root`, copy `out/omamobile-fp-calib` to the phone.

Run (slot B #13, `start keys`, as F5a.1): start qfp-daemon by hand in the background, then
```sh
omamobile-fp-chroot run /omamobile/omamobile-fp-calib --probe
omamobile-fp-chroot run /omamobile/omamobile-fp-calib --code N --ext <descriptor> --callback <descriptor> --hash <callback hash> --timeout 180
```
Nothing on the sensor (no finger), screen on. Pass: "finished", then `vfs_calib.dat` (and BG-E files) appear in the Linux-owned `data/vendor/misc/qti_fp` or `persist-qti_fp`, and a fresh daemon start passes `qfp_init`. Stop on a TA error loop or a Trusty panic. Rollback: delete the new files.

**F5e result, 2026-12-21.** `onPreEnroll` is transaction 7 (oneway); callback codes error 1, started 2, finished 3. It needs an open session first (without one: "no session, ignoring"). With a session: started, then finished with result 1 within about 0.5 s, and no file appeared. The calibration runs inside the TA, which still has no factory data: circular. `calibTest` and the other `IQfpExtended*` calls go through the same TA framework, so they are not tried.

## 2k. F5g: Google's calibration file into /data (no NV write)

What fits every finding: `mfg_data` holds nothing for the sensor, stock kept `vfs_calib.dat` in `/data`, and ABL knows a per-phone URL on Google's calibration bucket. So stock most likely downloaded the file into `/data` during setup. If so, it goes into the Linux-owned `data/vendor/misc/qti_fp` and nothing writes `mfg_data`.

1. One bootloader visit, read-only commands only: `fastboot oem udfps status`, `fastboot oem udfps get-cal-url`, `fastboot oem udfps get-cal-url-chip`. Outputs stay on the Mac (they hold the phone's id).
2. On the Mac: `curl -fo ~/komodo-work/private/udfps/cal.signed.cal '<url>'`. Report only size, sha256, the first 16 bytes in hex, the offsets of `CALB` (`grep -obUaP CALB`) and whether the end looks like a signature.
3. On the phone, a 0600 copy as `/var/lib/omamobile-fp/data/vendor/misc/qti_fp/vfs_calib.dat`: the whole file if `CALB` is at 0, otherwise the bytes from `CALB`'s offset (try both if unsure, one per run). Then the F5a.1 run. Pass: no "magic code" error, `qfp_init` succeeds. Rollback: delete the file.
4. Only if the daemon refuses every form: `oem udfps update-cal` writes `mfg_data`, which needs Mark's explicit yes and a fresh backup.

**F5g result, 2026-12-21: no cloud calibration.** Fresh `mfg_data` copy identical to 12-13. `oem udfps status`: "invalid sentinel 0x0", FAILED -7 (no calibration block). Both `get-cal-url` and `get-cal-url-chip` URLs answer 404 NoSuchKey. Nothing written. So these ABL commands are the optical Pixels' and this ultrasonic sensor has no file on Google's bucket: stock makes `vfs_calib.dat` on the phone. Next (F5h): reverse the daemon's `openFrameworkVer` path and the TA's -402 condition offline; cheap checks meanwhile (`template` dir, `enable_setprop=1`, `debuglite` dir). Seeding TD with stock's `trusty_userdata` comes only if the TA turns out to look in its own storage.

## 2l. F5i: Qualcomm's own calibration (calibTest)

Reversing on the Mac (2026-12-21): `qfp_init` sends the four VFS files to the TA (`updateTovfs`: calib, bge, last_call, tmplt), then `openFrameworkVer`, which fails -402 on empty files; it has no branch that makes them. The only path to `QfpCalibTest::calibrationPsf` is `IQfpExtendedSession.calibTest(byte[])` (transaction 12): its first int32 picks the test (jump table 0..0x165, and a range from 999), after `isQfpAllowed()` (only `IQfpService::isEnabled()`, no prop or file) and `testInit(handle, 1)`. The results reach the files through `updateFromvfs`. Session: `IQfpExtendedFingerprint.createSession(IQfpExtendedSessionCallback)` (1); `getConfigValue` 1, `setConfigValue` 2, `processRequest` 4, `openFramework` 8, `closeFramework` 9; all with FLAG_PRIVATE_VENDOR; hash `d8891d24...`.

`fingerprint/calib/omamobile-fp-qfp.c` opens a session and runs steps from its command line (`open`, `calib32 N [HEX]`, `process HEX`, `get KEY`, `wait S`), printing replies in hex and all callbacks. Still needed from the Mac: the command numbers of the jump table's cases that call `readOtpValue`, `checkAsicStatusVer`, `dotDetectorTest` and `calibrationPsf`.

Run (slot B #13, `start keys`, qfp-daemon by hand, no finger on the sensor, screen on), each step watching the daemon's log and Trusty's: `omamobile-fp-qfp open`; then the read-only tests first (`calib32 <otp>`, `calib32 <asic>`), then `calib32 <psf> wait 60`. Pass: `calibrationPsf` finishes and `vfs_calib.dat` (CALB) appears in the Linux-owned `qti_fp` dir; then a new daemon start passes `qfp_init`. Stop on a TA error loop, a Trusty panic or anything that looks like a write outside our dirs.

**calibTest commands (R6, 2026-12-21).** Input: int32 command, then a per-command struct; output: int32 status, then a struct. Read-only service and tests: 0 testInit, 1 testDeinit, 3 testParamGet, 21 testFieldMfgGet, 30 readInfoTest, 34 testReadVersionFormat, 46 readAsicType, 59 supportedTemplates, 32/33 ping, 144 checkAsicStatus, 357 checkAsicStatusVer, 29 readOtpValue, 75 checkOTPDefect, 22 BgeStatus, 11 calibrationGet. Calibration: 20 calibrationPsf, 35 calibratePsfSettings, 37 psfCalSelection, 41 psfPhaseEstimation, 23 psfVerification, 38 scanBgImages, 39 scanFgImages.

**Never used** (OTP, fuse, sensor memory or unknown writes; irreversible): 55 setOTPFormat, 58 phoneCalibrationSC, 61 memoryTest, 12 calibrationWrite, 44 BgeDeleteAll, 86 forceResetRecovery, 16, 26, 43, 62, 64, 67, 72, 74, 77, 78, 999, 1101, 1106.

Run 1 (read-only): `open`, then 0, 34, 46, 357, 29, 22, 11, 1. Run 2 (approved 2026-12-21, after run 1 shows the session works): 0, 38 (scanBgImages, no input, TA only), 20 (calibrationPsf: the client's input after the command is ignored; the daemon loops on TA progress and, with VFS on, writes the result to file id 6 through `updateFromvfs`), 22, 1; `wait 60` after 20. Check every VFS path afterwards: `data/vendor/misc/qti_fp/{vfs_calib.dat,debuglite,tmplt_update_log.dat}`, `persist-qti_fp/vfs_bge.dat`, `data/vendor_de/0/fpdata/`. Then a fresh daemon start: pass is `qfp_init` without -402. Userspace for 20 and 38 writes no OTP (only 55 does); what qfs.app does inside is unknown, the accepted risk.

**F5i results, 2026-12-21.** Run 1: `openFramework` through the session answers status 0 ("QFP Sensor:100x110 Platen:GLASS,400 ... Algo:6165.2.0.0") although `qfp_init`'s own open failed; 0, 34 (QFP 3.0.3.40, SGK 6.1.2.2034, QFS4008.R6165), 46, 29, 1 all 0; 357 not supported in this version; 22 BgeStatus: 8 records, so the TA holds BGE data; 11 calibrationGet -120. Trusty log clean. Run 2: 38 scanBgImages progress to 1000, 0; 20 calibrationPsf 0, and the daemon wrote `data/vendor/misc/qti_fp/psf/psf_calibration.dat` (2736 bytes). Still no `vfs_calib.dat` or `vfs_bge.dat`; a fresh daemon start fails as before. Next (R8): the file-id map of `updateFromvfs`, what 12 calibrationWrite really writes, and what triggers `QfpCalibTarget::execute` (the stock step that exports calib and BGE to the VFS files).

**R8, 2026-12-21.** `updateFromvfs`/`updateTovfs` file ids: 1 `vfs_calib.dat`, 2 `vfs_bge.dat`, 3 `last_call.txt`, 4 `tmplt_update_log.dat`, 6 `psf/psf_calibration.dat`. 12 calibrationWrite is a bare TA command with no files: stays forbidden. `vfs_calib.dat` and `vfs_bge.dat` are written by `QfpCalibTest::calibrationBge` (files to TA, a loop of TA command 16 `calibAndTestVer`, then TA to files 2, 1, 4) and by `QfpCalibTarget::execute`. From AIDL, calibTest 16 and 43 are not TA commands: they start `QfpService::bgeCalibration(0/1)`, the thread behind "QfpThreadBgeCalibration", which is stock's first-setup BGE calibration.

## 2m. F5j: BGE calibration (calibTest 16)

16 moves off the forbidden list: in userspace it runs the service's BGE calibration thread, whose writes are the VFS files in our Linux-owned dirs. 43 (`bgeCalibration(1)`, meaning unknown) stays forbidden. Before: `tar -C /var/lib/omamobile-fp -cf /var/lib/omamobile-fp-f5j-before.tar data/vendor/misc/qti_fp persist-qti_fp data/vendor_de`. Run (slot B #13, `start keys`, qfp-daemon by hand, screen on, no finger): `omamobile-fp-qfp calib32 0 calib32 22 calib32 16 wait 120 calib32 22 calib32 1`, with the daemon's and Trusty's logs. Pass: "QfpThreadBgeCalibration" finishes without error, `vfs_calib.dat` (CALB) and `vfs_bge.dat` appear, and a fresh daemon start passes `qfp_init`. Stop on a thread error loop or a Trusty panic. Rollback: restore the tar.

## 2n. Result: fingerprint works (2026-12-21, evening)

Found and tested on the phone by an offline session on the owner's computer: the -402 was never the calibration. `qfp_init`'s last step, `postEventVer` (command 352), defaults to version 2 for this daemon's QFP API profile, and the CP4A `qfs.app` refuses it. With `persist.vendor.qfp.cmd_ver=352:1` (version 1) in `props-komodo.conf`, `qfp_init` reaches TA API 6. In four alternating runs in one boot, only that property changed the result. The `openFrameworkVer` -402, `loadBGEBinsVer` -110 and "CALB 0/0" warnings stay and are harmless: no `vfs_calib.dat` or `vfs_bge.dat` was ever needed, and nothing was synthesised or written to a factory partition.

On the phone, with the bridge's `--komodo 1`: `onPreEnroll` runs before each ENROLL (started, finished(0)), and no LHBM because the sensor is ultrasonic. fprintd-enroll completed. fprintd-verify gave match, no-match (another finger), then match again after restarting the daemon and bridge. Later, on the combined camera+fingerprint kernel (`7.3.0-rc6-omamobile-komodo-tfp #2`, slot B), `omamobile-fp` started on its own at boot, reached "stage bridge running", and the HAL still listed the enrolled finger after a full reboot. The lock screen started an AUTH with the target at 672,2233, radius 115. Unlocking with a touch is still for the owner to confirm. Panel name `google-km4.20a8a00a`, panel 1344x2992.

## 2j. F5f: calibration inside enrollment (Mark, 2026-12-21)

Mark wants no separate step: the calibration runs on its own when a finger is added, as on stock. Once F5e shows the call works, it moves into the bridge: on `ENROLL`, before the session's enroll, the bridge calls `IFingerprintExt.onPreEnroll` and waits for its callback (finished: go on; error: `ERROR` to fprintd with the code, nothing enrolled). Stock calls it before every enrollment and lets the HAL decide whether work is needed, so the bridge does the same, per device (`--pre-enroll CODE` from the runner's komodo case; other phones don't pass it). fprintd and the lock screen see only a slightly longer first enrollment. `omamobile-fp-calib` stays as the diagnostic tool.

## 3. Risks

- **RPMB (irreversible).** The first storageproxyd write moves Trusty's secure storage on from what stock Android on the other slot knows; stock may then lose its fingerprints/keys and need re-enrolment. Gate F4 only.
- **Blob dependencies.** If `qfp-daemon` needs Pixel display/touch HALs or "suez" services we cannot fake, F5 stalls; the fallback is a native client of `com.android.trusty.qfs` (being reverse-engineered by others), which is a long job.
- **Driver ABI guessed from a summary.** Wrong struct padding or semantics would show as the service not seeing touches; fix by reading the GPL source (F1).
- **Power.** LDO22S off at hand-off would look like a dead sensor (tegu had this with LDO15S).
- **AoC.** Touching `udfps_set_clock_source` can wedge the AoC (sensors, audio); leave it alone unless F5 proves it is needed.
- **Trusty + CPU hotplug** can panic, as on cheetah.
- **Upstream noise.** Nothing goes upstream until F5 works; the driver stays on a fork branch.

## 4. F0 commands (read-only)

```sh
uname -a
zcat /proc/config.gz | grep -E 'TRUSTY|QCOM_QBT|CHR_DEV_SG|DMABUF_HEAPS_SYSTEM'
tr '\0' '\n' < /proc/device-tree/compatible
ls /proc/device-tree | grep -iE 'trusty|odm|finger|qbt'
cat /proc/device-tree/trusty/status 2>&1
ls -l /dev/trusty* /dev/qbt* /dev/sg* 2>&1
dmesg | grep -iE 'trusty|tipc|qbt|udfps' | tail -40
cat /proc/bus/input/devices
for d in /sys/class/input/event*; do echo "$d: $(cat $d/device/name) uniq=$(cat $d/device/uniq)"; done
sudo cat /sys/kernel/debug/regulator/regulator_summary | grep -iE 'ldo22|udfps|s2mpg15' 
find /sys/devices -name udfps_set_clock_source 2>/dev/null   # find only, never write
grep -H '^PARTNAME=' /sys/class/block/sd*/uevent | grep -iE 'trusty|persist|mfg'
for b in /sys/class/block/sd*; do echo "$(basename $b) ro=$(cat $b/ro)"; done | sort | uniq -c | head
```
