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

The rail table is the same one a Radxa Orion O6N owner decoded from Radxa firmware 1.3.3 (see below), and 20261118
leaves it unchanged, so the guard bands did not change.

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
   warned. Radxa firmware 1.3.3 (a May 2026 `cix_trunk` build) already has this string. A 2026-11-29 correction
   that this ruled the retry out is **withdrawn (2026-12-01)**: the O6N resets it rested on were a power supply
   problem (see "Other boards").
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

**2026-11-29 correction withdrawn (2026-12-01).** On 2026-11-29 the VR retry was ruled out because Radxa firmware
1.3.3 has the `VR retry` string and the O6N still reset. The O6N's resets turned out to be its power supply, so that
argument no longer holds. What stands: 20261019 lacks the string, 20261118 has it, and 20261118 is clean here; the
SPT limiter byte at 0x3fcd1f is 0xff (disabled) on 20261019 and enabled on 20261118, and does not throttle the
clocks. The limiter also appears disabled in Radxa 1.3.3: its PMCF block is at 0x404000 with the layout shifted
about 0x24 earlier than mine, and the slot that matches my enable mask is `ff ff ff ff`, with only `ff` after it
(`00404cf0: 00 00 00 01 00 00 00 01 00 00 00 ff ff ff ff ff`). **Both the VR retry and the limiter remain candidate
fixes.** The A-B-A firmware swap that would separate them is dropped for good (2026-12-02): the flash is soldered and
has no recovery path, so no older firmware will be flashed on this board.

## Other boards: Radxa Orion O6N

On cixtech/bios#7 a Radxa Orion O6N (same CIX P1) owner reported resets with an int8 `llama-bench` on the A720
cores at 2.3 GHz and above, on Radxa firmware 1.3.3, whose CPU rail table matches my 20261019 exactly.

**Update 2026-12-01: the O6N resets were its power supply**, one 30 W port of a multi-port USB-C charger through a
12 V trigger cable. On Radxa's official 12 V adapter the O6N runs uncapped at stock clocks with no resets:
Qwen3-4B (`-t 8 -p 512 -r 30`) 30 runs clean at 51.6 t/s (it used to reset within 15 s), gemma-4-26B-A4B IQ4_XS
(`-p 512 -n 128 -r 10`) clean (it used to reset within 40-85 s), and 9+ hours of uptime. So:

- it is not a second reproduction of this board's fault. This board failed on 100 W and 65 W supplies and showed
  Oopses, which points at a different problem;
- the run below is a clean data point on 20261118, not a reproducer: this load was never run on 20261019 here.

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
- The O6N reset within about 15 s on this load, on its bad power supply (see above).

## Other firmware images

A community Orange Pi 6 build from HeyMeco (Armbian's CIX maintainer) carries the 20261019 PM firmware (without the VR retry
string). Testing it is dropped for good (2026-12-02): the flash has one copy, is soldered and has no
recovery mode ([SPI-FLASH-RECOVERY.md](SPI-FLASH-RECOVERY.md)).

## Does 20261118 lower the specs? (checked 2026-12-02)

From the diff and the runs above, with no new board runs:

- **CPU: no.** Top clocks are the same (cpu0-1 2.6 GHz, cpu10-11 2.5 GHz, mid 2.3/2.2 GHz, A520 1.8 GHz), the rail
  and OPP voltages are unchanged, and under full load the cores deliver 98-100% of their maximum clock. The VR retry
  holds the set voltage; it does not lower it.
- **Memory rate: not in 20261118.** Auto trains at 6000 MT/s on both 20261019 and 20261118. The drop from the
  shipped firmware's 6400 MT/s came with 20261019, before the crash was found, and the crash also happened at 5500,
  so the memory rate is not what fixed it. Whether 6400 MT/s is still selectable and stable on 20261118 is not
  checked. DRAM timings were not decoded (BL2 differs only in build strings).
- **Power limit: one new ceiling.** The 32 W fast / 28 W slow, 90 C limiter is new. It has not throttled anything in
  the compile load or `llama-bench`, nor in the 2026-12-03 campaign with everything at once (crash reproducer, GPU,
  memory test and NPU, governor pinned): no throttle or cap events, peaks 70 C CPU and 37 W at the wall.
- Fan tables changed; the direction was not decoded.

## Status

| Question | State |
|----------|-------|
| 20261118 clean under the compile-load reproducer | 28/28 uncapped (both kernels) |
| A-B-A (20261019 -> 20261118 -> 20261019) | dropped (2026-12-02): flash soldered, no recovery |
| Delivered big-core clock under load on 20261118 | 98-100% of max (limiter not throttling) |
| Crash-hunt campaign on 20261118, 7.3.7 (2026-12-03) | 0 crashes in 11.7 h uncapped: reproducer 20/20, everything at once 12/12, overnight soak 15/15 |
| O6N `llama-bench` load on 20261118 | 3/3 clean, about 17 min, pp512 47.2-47.3 t/s (O6N's own resets were its PSU) |
| What in 20261118 fixes it | open: VR retry or limiter (Radxa 1.3.3 has the retry, limiter appears disabled) |
| Same load on 20261019 (control) | dropped with the A-B-A swap |

Until these are done, the cpu10-11 cap at 2.4 GHz (or 2.2 GHz on all four big cores) remains the fallback for
boards on 20261019; see [CRASH-ANALYSIS.md](CRASH-ANALYSIS.md).
