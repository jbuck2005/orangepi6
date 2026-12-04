# SoC re-paste A/B (2026-12-03)

Does replacing the factory thermal paste on the CIX P1 lower its temperature under load? I measured the same
loads before and after, with nothing else changed.

## Method

- Same board, firmware 20261118, the release 7.3.7 kernel, uncapped.
- Same cooling setup (fan and case unchanged) and the same room temperature (21 °C).
- Same load sets as the 2026-12-03 crash-hunt campaign ([FIRMWARE-20261118-DIFF.md](FIRMWARE-20261118-DIFF.md)):
  - **Set A:** the crash reproducer, 20 runs.
  - **Set B:** everything at once (crash reproducer, GPU, memory test and NPU, CPU governor pinned), 12 runs.
- "Before" is the factory paste: the campaign runs themselves. The factory paste was thick and caked on.
- Peaks are the CPU temperature from the bench loggers ([TEST-PROCESS.md](TEST-PROCESS.md)).

The stock cooler is held by fixed screw pillars with no springs, so the gap between the cooler and the die is set by
the pillar height, not by clamping force. That makes the amount of paste matter more than usual.

## Results

**Re-paste 1 (Thermal Grizzly Kryonaut, thin layer): failed.** The CPU spiked to 81 °C within 8 s of load, which
tripped the test guard, and the idle temperature kept climbing. A thin layer does not fill the gap that the pillars
leave.

**Re-paste 2 (Kryonaut, larger blob)** against the factory paste:

| | Factory paste | Re-paste 2 | Change |
|---|---|---|---|
| Idle | 42 °C | 43 °C | +1 |
| Set A, mean peak (20 runs) | 60.7 °C | 67.0 °C | +6.3 |
| Set A, hottest run | 64 °C | 74 °C | +10 |
| Set B, mean peak (12 runs) | 67.7 °C | 76.4 °C | +8.7 |
| Set B, hottest run | 70 °C | 79 °C | +9 |

All runs passed on both pastes: Set A 20 of 20, Set B 12 of 12, memory test 0 errors. No throttling, and the same
power draw.

## Reading

On this board the factory paste cools **better** than either re-paste: about 6-9 °C lower peaks under load. With a
fixed-height mount, the thick factory layer seems to be what bridges the gap. If you re-paste an Orange Pi 6, use
enough paste to fill that gap, and check the load temperatures afterwards; a thin, "correct" layer can make it much
worse.

## Next

- A third paste (Arctic MX-7) for a three-way comparison, with the same loads.
