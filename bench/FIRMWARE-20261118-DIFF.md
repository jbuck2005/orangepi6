# Firmware 20261019 vs 20261118: what changed

Firmware `opi6_bios_image_20261118` (`v1.0_for_opi6_linux-W47M261118`) appears to fix the full-load crash described
in [CRASH-ANALYSIS.md](CRASH-ANALYSIS.md): 28 of 28 uncapped runs were clean on it (23 on 7.3.5, 5 on 6.18.64), plus
6 of 6 in the v2026.11.29 release tests. An A-B-A check (back to 20261019, then forward again) has not been done.
This page records a section-by-section comparison of the two `bios_v1.0.bin` images (2026-11-29), to find what the
fix is.

## Unchanged

| Part | Location | Contents (both images) |
|------|----------|------------------------|
| CPU rail table `DPM_PWR_RAIL_CFG` | 0x3fc036 | big and mid A720: boot voltage 790 mV, guard band +30 mV; A520 (LIT): 815 mV +25; DSU: 815 mV +15 |
| CPU OPP tables | | 2200-2500 MHz at 850 mV, 2600-2800 MHz at 920 mV |
| BL2, BL31 (`Beta_2.1.5_release`), OP-TEE, secure enclave firmware | | build strings only |
| ACPI tables, device tree, UEFI drivers | | build strings only |

The rail table is the same one a Radxa Orion O6N owner decoded from Radxa firmware 1.3.3 (see below), so the guard
bands did not change.

## Changed

1. **Power-management firmware rebuilt.** The PM firmware (Xtensa, the `comp2` component at offset 0x1dae00) comes
   from a different branch:

   | Image | PM firmware build string |
   |-------|--------------------------|
   | 20261019 | `...G251223140533cix_trunk64709ae53a19` |
   | 20261118 | `...G261111091759cix_trunk_xcp_fix_pwr_bindf2dc748f5729` |

   It adds one new message, next to the existing `VR WARN: read-back ... delta > 10mV`:

   ```
   VR retry: rail-%c on i2c#%d for %d mV, last read %d mV
   ```

   So 20261118 re-sends a voltage-regulator setting over I2C when the read-back voltage is off, where 20261019 only
   warned.
2. **Power and thermal limiter enabled.** The SPT limiter byte in the PMCF block (0x3fcd1f) went from 0xff
   (disabled) to enabled, with a FAST limit of 32 W, a SLOW limit of 28 W and a 90 °C die limit. Whether it engages under the crash load is not yet measured.
3. **Fan tables changed.**

## What it implies

Two explanations fit the clean runs:

- **The regulator retry is the fix.** A big-core rail sometimes did not reach its set voltage, which would fit a
  fault that follows the cpu10-11 pair above 2.4 GHz on 20261019; the retry now corrects it.
- **The limiter hides the fault.** The 32/28 W limit throttles the big cores under full load, keeping them below
  the clocks where they fail, the same way the frequency caps do.

These lead to different advice: a real fix means the caps can go for good; throttling means the board is just
slower under load and the fault is still there. The next test measures the big cores' delivered clock (not the
requested one) under the reproducer on 20261118. If they hold 2.5-2.6 GHz, the retry is the likely fix.

## Other boards: Radxa Orion O6N

On cixtech/bios#7 a Radxa Orion O6N (same CIX P1) owner reproduced the crash with an int8 `llama-bench` on the A720
cores at 2.3 GHz and above, on Radxa firmware 1.3.3. That firmware's CPU rail table matches our 20261019 exactly.
So:

- the fault is in the SoC or CIX's shared firmware, not specific to this board or its power supply;
- whatever 20261118 fixes is probably not the guard bands (unchanged), which points at the PM firmware change or
  the limiter above;
- the same `llama-bench` load is a second reproducer to run on 20261118.

## Status

| Question | State |
|----------|-------|
| 20261118 clean under the compile-load reproducer | 28/28 uncapped (both kernels) |
| A-B-A (20261019 -> 20261118 -> 20261019) | not done |
| Delivered big-core clock under load on 20261118 | pending |
| O6N `llama-bench` load on 20261118 | pending |

Until these are done, the cpu10-11 cap at 2.4 GHz (or 2.2 GHz on all four big cores) remains the fallback for
boards on 20261019; see [CRASH-ANALYSIS.md](CRASH-ANALYSIS.md).
