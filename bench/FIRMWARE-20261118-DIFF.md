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
   warned. **Correction (2026-11-29):** Radxa firmware 1.3.3 (a May 2026 `cix_trunk` build) already has this
   string, and the O6N still resets on it, so the VR retry alone is not the fix (see "What it implies").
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
slower under load and the fault is still there.

**Result (2026-11-29): the limiter is not throttling.** Under the O6N's `llama-bench` load on 20261118 (below), the
delivered clocks read from the CPPC feedback counters were cpu0 2.599, cpu6 2.277, cpu8 2.159 and cpu10 2.500 GHz,
98-100% of each cluster's maximum. So the cores run at full clock and stay clean.

**Correction (2026-11-29): the VR retry alone is not the fix either.** The O6N owner showed that Radxa firmware
1.3.3, a May 2026 `cix_trunk` build, already contains the `VR retry` string, and the O6N still resets on this load
with it. What still holds: 20261019 lacks the string, 20261118 has it, and 20261118 is clean here; the SPT limiter
byte at 0x3fcd1f is 0xff (disabled) on 20261019 and enabled on 20261118, but does not throttle. So the cause of the
fix is **open again**: it is some other change in 20261118 (or a combination), not yet identified. Also still
missing: a 20261019 control on this load (A-B-A firmware swap).

## Other boards: Radxa Orion O6N

On cixtech/bios#7 a Radxa Orion O6N (same CIX P1) owner reproduced the crash with an int8 `llama-bench` on the A720
cores at 2.3 GHz and above, on Radxa firmware 1.3.3. That firmware's CPU rail table matches our 20261019 exactly.
So:

- the fault is in the SoC or CIX's shared firmware, not specific to this board or its power supply;
- whatever 20261118 fixes is probably not the guard bands (unchanged), which points at the PM firmware change or
  the limiter above;
- the same `llama-bench` load is a second reproducer, now run on 20261118.

### The O6N load on 20261118 (2026-11-29)

- Board: Orange Pi 6 on firmware 20261118, kernel 7.3.5-sky1, stock clocks, no frequency caps.
- llama.cpp `63e22e6` built with `GGML_CPU_KLEIDIAI=ON` and `GGML_NATIVE=ON`; model
  `Qwen3-4B-Instruct-2507-Q4_K_M.gguf` (unsloth).
- Command, the same as on cixtech/bios#7, run 3 times back to back (about 17 minutes):

  ```
  taskset -c 0,1,6-11 llama-bench -m Qwen3-4B-Instruct-2507-Q4_K_M.gguf -t 8 -fa 1 -p 512 -n 0 -r 30
  ```

- Results: pp512 47.24, 47.29 and 47.25 tokens/s; every run exited 0; no reset, no Oops or SError, nothing on the
  serial console. Peaks: CPU 64 °C, SSD 62 °C.
- Delivered clocks (CPPC feedback counters): 2.599 / 2.277 / 2.159 / 2.500 GHz on cpu0 / cpu6 / cpu8 / cpu10.
- The O6N resets within about 15 s on this load.

## Other firmware images

A community Orange Pi 6 build from HeyMeco (Armbian's CIX maintainer) carries the 20261019 PM firmware (without the VR retry
string). Testing it waits for an external 1.8 V programmer, because the flash has one copy and no
recovery mode ([SPI-FLASH-RECOVERY.md](SPI-FLASH-RECOVERY.md)).

## Status

| Question | State |
|----------|-------|
| 20261118 clean under the compile-load reproducer | 28/28 uncapped (both kernels) |
| A-B-A (20261019 -> 20261118 -> 20261019) | not done |
| Delivered big-core clock under load on 20261118 | 98-100% of max (limiter not throttling) |
| O6N `llama-bench` load on 20261118 | 3/3 clean, about 17 min, pp512 47.2-47.3 t/s |
| Same load on 20261019 (control) | not done (needs an A-B-A swap) |

Until these are done, the cpu10-11 cap at 2.4 GHz (or 2.2 GHz on all four big cores) remains the fallback for
boards on 20261019; see [CRASH-ANALYSIS.md](CRASH-ANALYSIS.md).
