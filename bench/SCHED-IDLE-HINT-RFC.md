# Scheduler RFC A/B: idle hint to bypass SIS_UTIL on asymmetric systems without SMT (2026-12-10)

I tested an LKML RFC from Usama Arif, "sched/fair: Use the idle hint to bypass SIS_UTIL on !SMT asym systems", on the
Orange Pi 6 (CIX P1: 12 cores, asymmetric capacity, no SMT). The runs were in ABA order on one board, from
2026-12-10 03:07 to 10:47 UTC. I sent a Tested-by to LKML on 2026-12-10.

- **K0:** release 7.3.8-sky1 (v2026.12.08, `a13a72c`).
- **K1:** the same tree plus the RFC patch, built as 7.3.8-sky1t. All 143 patches applied exactly with no fuzz, and
  `grep -c has_idle_cpu kernel/sched/fair.c` = 3. SIS_UTIL stayed on (the default) on both kernels.

## Result: no measurable difference

| set | kernel | runs | pass | mean s | median s | sd s | min | max | CPU peak avg / max C |
|---|---|---|---|---|---|---|---|---|---|
| A (build, J=6, schedutil) | K0 | 20 | 20 | 341.1 | 340.0 | 3.1 | 339 | 349 | 61.0 / 65 |
| A | K1 | 20 | 20 | 340.4 | 339.0 | 3.9 | 339 | 355 | 61.8 / 65 |
| A repeat | K0 | 5 | 5 | 338.2 | 337.0 | 3.3 | 335 | 343 | 61.8 / 63 |
| B (build + vkmark + stress-ng vm + NPU, performance) | K0 | 12 | 12 | 399.8 | 400.0 | 1.0 | 398 | 401 | 69.0 / 71 |
| B | K1 | 12 | 12 | 399.0 | 399.0 | 1.1 | 398 | 402 | 69.2 / 71 |

Change in mean run time, K1 against K0:

- **Set A:** -0.2%. The noise threshold (2 x sd/sqrt(n)) is about 1.7 s, so this is noise. The K0 repeat (338.2 s)
  is within K0's own spread, so there was no drift over the night.
- **Set B:** -0.2%. The noise threshold is about 0.6 s, so the 0.8 s gap is at the edge of noise. It is under 1 s,
  with the same sign and size as Set A.

llama-bench (qwen2.5 1.5B Q4_K_M, 8 threads), 3-run spread in tokens/s:

| kernel | SIS_UTIL | pp512 | tg128 |
|---|---|---|---|
| K0 | on | 121.5-121.6 | 35.4-35.7 |
| K0 | off | 121.0-121.5 | 35.5-35.6 |
| K1 | on | 121.4-122.1 | 35.2-35.6 |
| K1 | off | 120.7-121.6 | 35.4-35.7 |
| K0 repeat (1 run) | on / off | 121.0 / 121.4 | 35.5 / 35.4 |

Within ±1% everywhere. This llama-bench build reports the Vulkan backend with ngl 0, so the work runs on the CPU
threads. `perf` is not installed on the board, so the `perf bench sched` step was skipped.

## Stability

- K1: no WARNING, Oops, BUG, RCU stall or lockup lines in 3 h 29 min, including the full-load Set B.
- dmesg error and warning lines, K0 against K1: only the PCIe link-poll counts from boot (debug patches, they vary
  per boot) and the benchmark's low-clock lines (timing). Nothing new from the scheduler.
- K1 was booted once through the one-shot entry (boot preflight passed, 45 checks), then back to K0 by a warm reboot
  to the GRUB default. No power cuts.

## Reading

The workloads I tested do not reach the regime the patch targets: a large LLC domain held above about 85% average
utilization, where `nr_idle_scan` sits at 0. Set A and the llama runs leave idle CPUs, and in Set B every core is
busy, so there is rarely an idle CPU to find. On this small asymmetric system the patch is neutral: no gain, no
regression and no stability cost. It is a "does no harm" data point and does not confirm the gain the RFC reports on
a large system.
