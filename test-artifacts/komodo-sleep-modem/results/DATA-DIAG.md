# DATA-DIAG (2026-12-22): mobile data carries no traffic

Cause confirmed by the owner: the eSIM's data plan ran out. Short record of what the phone showed.

- `omamobile-sit-data` (overlay /var/lib/k1214/data064, unchanged since 2026-12-15 13:19) found the bearer by ping ("Bearer CID 1 carried by rmnet0") in every boot up to **2026-12-21 04:51 -03**; "Default internet path cellular" last on 12-18 and 12-21 01:27.
- First failure **2026-12-21 12:43 -03** ("No rmnet device carries the internet bearer (no ping answered)"), from then on in every boot, and "Cellular bearer carries nothing; its default route is removed" when it does start.
- Between the two: no pacman change, no overlay change, the same kernel (`komodo+`) before and after (boot -105, 04:53 to 12:22 on 12-21). Nothing on the phone changed: consistent with the plan running out.
- Registration all along: roaming LTE (RAT 20), packet reject cause 0, data bearer up, IMS failed; the network gives an address but nothing comes back.
