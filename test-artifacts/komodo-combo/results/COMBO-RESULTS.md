# komodo combo DT: one normal slot-B boot, 2026-12-21

vendor_kernel_boot_b = tfp #2's image with only the DTB replaced by zumapro-komodo-combo.dtb
(cf360739...); image sha256 23bfaec8..., AVB verified; boot_b untouched (kernel
7.3.0-rc6-omamobile-komodo-tfp #2). Rollback = tfp #2's vkb_b (018b9d08), written back and
checked after the test; the next boot is tfp #2 again with everything up.

| Check | Result |
|---|---|
| boot | ok, normal boot, phone-smoke required checks ok |
| W Wi-Fi | ok: 14e4:4438, brcmfmac, wlp1s0 associated (-65 dBm, 1.4 Gbit/s rx rate), gateway ping 20/20 avg 5 ms. SSH over Wi-Fi from the laptop and Internet were not reachable, the same as in the tfp boot before (the home network, not the DT) |
| B Bluetooth | ok: hci0 powered, a 10 s scan found 4 devices |
| S sound | card google,komodo-aoc-snd-card after the AoC start; both CS35L41 load the protection firmware (top and bottom .bin) |
| S speakers audible | not played (night) |
| N NFC | ok: nfc0 present; no card read |
| F fingerprint | ok: qcom_qbt loaded, omamobile-fp "stage bridge running", one storageproxyd |
| T | touch (Synaptics), gpio-keys, qbt_key_input, cs40l26 vibra, white:torch (max 53), GPU panthor 150-723 MHz, charger CV 4480000 |
| modem | FAILED: cpif probe -12, "_cp_rmem[0].p_base is null", s5100_get_pdata "Missing some of GPIOs" |
| cameras | none, as expected (no camera nodes) |

## Modem: the combo DT lacks the CP's PCIe node child
In tfp #2's DT, pcie@12100000 (pcie_0, google,zumapro-pcie-cp) has a child `modem`
(compatible samsung,s5400-modem, memory-region = cp_rmem, cp_rmem_1..., the ap2cp-*/cp2ap-*
GPIOs). In zumapro-komodo-combo.dtb pcie@12100000 is okay but has no `modem` child, and no
ap2cp-/cp2ap- GPIO property exists anywhere. cpif and cp-shmem nodes and the cp reserved
memory are identical. So the modem-cpif overlay part that adds the modem node under pcie_0
did not make it into the combo DT.

The failed start left the modem start latch; it was moved aside after restoring tfp #2's
image, and in tfp #2 the modem reached ONLINE.

Files: phone-smoke-combo.txt, dmesg-combo.txt, journal-combo-units.txt (identifiers removed).
