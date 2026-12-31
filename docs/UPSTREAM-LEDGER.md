# Upstream ledger: which of my carried patches can go, and when

Last checked 2026-12-15 against v7.3.9, v7.4-rc7 and v6.18.68; rows brought up to the 7.3.11 and 6.18.71 sets
on 2026-12-25 (no new check run). This is the list of every kernel patch I carry, where it came from, where I sent
it, what upstream has done with it, and the condition for dropping it. It is the companion
of [UPSTREAM-CONTRIBUTIONS.md](UPSTREAM-CONTRIBUTIONS.md) (what I sent and where it landed); this page is about my
own trees shrinking as upstream catches up.

Rules that apply to every row:

- **No drop without a board pass** on every kernel the change targets ([CONTRIBUTING.md](../CONTRIBUTING.md),
  [bench/TEST-PROCESS.md](../bench/TEST-PROCESS.md)). The check below only proposes drops.
- **Debug patches stay** until the fixes they trace are fully upstream (`0050`, `0051`, `0098`, `0100`, `0101`).
- When a fix of mine that Armbian or CIX also carries lands upstream, the Armbian and CIX copies should go too:
  that is in the "Downstream copies to retire" list.

## How the check works ([scripts/upstream-check.py](../scripts/upstream-check.py))

Run it at every 7.3.y and 6.18.y stable release, every mainline rc and release, and whenever the stable queue or
lore shows one of the subjects below. It needs a clean git checkout of the new tag (a depth-1 clone is enough) and
changes nothing in it:

```
git clone --depth 1 --branch v7.3.10 https://github.com/gregkh/linux linux-7.3.10
scripts/upstream-check.py --tree linux-7.3.10 --track 7 --out upstream-7.3.10
scripts/upstream-check.py --tree linux-7.4 --track 7.4rc --out upstream-7.4        # on kernel/7.4-rc-explore
scripts/upstream-check.py --tree linux-6.18.69 --track 6.18 --sky1 linux-sky1 patches/6.18-untested --out upstream-6.18.69
```

It applies the track's patches in build order, as the build does, and for each one that no longer applies it tests
whether upstream already has it:

| Verdict | Meaning | Action |
|---|---|---|
| `APPLIES` | still needed | none |
| `UPSTREAM` | the whole patch reverse-applies: upstream took it as sent | drop after a board pass |
| `UPSTREAM?` | the code every hunk adds is already there, with other comments or context | check by eye, then as `UPSTREAM` |
| `PARTIAL` / `PARTIAL?` | some files or hunks are upstream | refresh to the rest |
| `CONFLICT` | upstream changed the code around it, the fix is not there | refresh or port, not a drop |
| flag `QUEUED` | the subject is in a `--queue` file (stable queue, lore) | drop at the first release that has it |

`--queue` takes text files with one subject or patch file name per line: the `series` files of stable-queue's
`queue-7.3/` and `queue-6.18/`, or subjects copied from lore. That turns "queued for 7.3-stable" into a flag on the
right row before the release is out.

Tried on 2026-12-15, the check found exactly what the 7.4-rc7 move found by hand: `0143` (`sbsa_gwdt`) `UPSTREAM`,
`0055` (SIS_UTIL) and `0182` (`gpio-cadence`) `UPSTREAM?` with other comments and context, `0018`'s `btrtl.c` hunk
`PARTIAL`, plus `0130`'s ELD parse already in 7.4's `hdmi-codec`. On v7.3.9 all 171 7.3 patches still apply and none
is upstream; on v6.18.68 all 222 patches of the 6.18 build and the 24 untested ports still apply and none is
upstream. The run on a mainline tag also lists the patches that need a port to that kernel; those are `CONFLICT`
rows, not drops.

On v7.3.10 (2026-12-20, gregkh tag `ea5adf2e9`): `0143` (`sbsa_gwdt`) `UPSTREAM`, `0055` (SIS_UTIL) and `0182`
(`gpio-cadence`) `UPSTREAM?`, and `0047` needs a refresh (7.3.10 has the hwmon 2/2, not the firmware 1/2). The move
to 7.3.11 (2026-12-23) drops the three and refreshes `0047`. That run also listed `0022`, `0035`, `0073`, `0090`,
`0106`, `0116`, `0118`, `0119`, `0132`, `0173` and `0179` as not applying; none needed a port, since the 7.3.11 set
applies in order with only `0018` and `0047` changed.

## Watch list: changes on their way upstream now

| What | My patch | Where it is (2026-12-15) | Look for | Then |
|---|---|---|---|---|
| `watchdog: sbsa_gwdt: restore WOR on resume` | 7.3 `0143` | in v7.4-rc7 and **v7.3.10**; Cc: stable | in 6.18.71 | 7.3 `0143` dropped with the 7.3.11 move; my 6.18 form dropped with the 6.18.71 move; check whether Armbian 2015 still needs its state half |
| `hwmon: (scmi)` keep sensors on -EOPNOTSUPP (2/2) | 7.3 `0047` | in v7.4-rc7 and **v7.3.10** | done | `0047` refreshed on top of it with the 7.3.11 move; do not drop yet |
| `firmware: arm_scmi` sensor config on protocol < 2.0 (1/2 v2) | 7.3 `0047` | waiting for Sudeep Holla; ping drafted for about 2026-12-23 | Sudeep's tree, then mainline, then `queue-7.3` | drop `0047` once a 7.3.y has 1/2 and 2/2, after the sensor board check |
| `sched/fair: Expand SIS_UTIL scan depth` (Chen Yu) | 7.3 `0055` | tip `c8d7d8951baa`, in v7.4-rc7 and **v7.3.10** (AUTOSEL, Sasha Levin); not in `queue-6.18` | done | `0055` dropped with the 7.3.11 move; tell Armbian (4017) and CIX (PR 105) to swap the stop-gap |
| `gpio: cadence: Restore irqsave locking` (Hiroki Nakajima) | 7.3 `0182` | mainline `e78236a3cada`, in v7.4-rc7 and **v7.3.10**; Cc: stable | done | `0182` dropped with the 7.3.11 move; lockdep boot check in its board run |
| Christian Loehle's CPPC request change | 7.3 `0048`, `0122` | planned by Arm | lore `f:christian.loehle s:cppc` | drop both after a bench run |

## Downstream copies to retire when upstream lands

| Copy | Same as | Retire when |
|---|---|---|
| Armbian `cix-7.3/4017`, CIX PR 105 (scheduler stop-gap) | my old stop-gap, replaced by Chen Yu's fix (7.3 `0055`) | 7.3.10 has `c8d7d8951baa` and my 7.3.11 move drops `0055`: ask Armbian and CIX to retire it once that move has passed on the board |
| Armbian `cix-7.3/4033`, `cix-6.18/2015` (watchdog offset and state at resume) | wider than the mainline `0143` (WOR only) | the backport is in 7.3.10. Armbian rebased `0017` and `4033` for 7.3.10 in armbian/build `18e71fb` (2026-12-19); `4033` now keeps its own resume code on top of the upstream WOR restore, so it is a refresh, not a retirement. `2015` (6.18): 6.18.71 has the backport, so check whether its state half is still needed |
| Armbian/CIX copies of `0047`'s sensor fix (none today) | n/a | n/a |

Everything else I sent to Armbian, CIX or Sky1 is in drivers that mainline does not have (`pci-sky1`, `drm/cix`,
`rtc-rx8900`, `cdnsp-sky1`, ...). Those copies only go away if the vendor tree I build from takes the fix; the
per-patch "Drop when" says which PR that is.

## Kernel 7 (patches/7.3, with the 7.4-rc7 and 6.18 counterparts)

Origins: **mine** (written by me), **Sky1-Linux** (Entrpi's Sky1 series, forward-ported by me), **CIX**
(cixtech/cix-linux-main at commit 3d5f823), **mainline** (a mainline commit I carry early). "7.4-rc7" is the file
number on branch `kernel/7.4-rc-explore`; "6.18" is `post/NNNN` in `patches/6.18.71/`, `untested` for a port in
`patches/6.18-untested/`, `sky1/NNNN` where the 6.18 build uses the Sky1 LTS patch itself, `-` where 6.18 has no
counterpart. "carried downstream" means a copy is merged in Armbian or open at CIX/Sky1, but nothing is upstream.

| 7.3 | 7.4-rc7 | 6.18 | Subject | Origin | Sent to | Upstream state (2026-12-15) | Drop when |
|---|---|---|---|---|---|---|---|
| 0001 | 0001 | - | arm64: dts: cix: Add Sky1 SoC and board device trees | Sky1-Linux | n/a (Sky1 patches-next, forward-ported) | out of tree | Carried until mainline has the Sky1 drivers; rebased at each kernel move |
| 0002 | 0002 | - | arm64: cix: Add Sky1 SoC infrastructure drivers | Sky1-Linux | n/a (Sky1 patches-next, forward-ported) | out of tree | Carried until mainline has the Sky1 drivers; rebased at each kernel move |
| 0003 | 0003 | - | clk: cix: Add ACPI clock infrastructure for CIX Sky1 | Sky1-Linux | n/a (Sky1 patches-next, forward-ported) | out of tree | Carried until mainline has the Sky1 drivers; rebased at each kernel move |
| 0004 | 0004 | - | reset: Add Sky1 reset controllers and lookup table API | Sky1-Linux | n/a (Sky1 patches-next, forward-ported) | out of tree | Carried until mainline has the Sky1 drivers; rebased at each kernel move |
| 0005 | 0005 | - | mailbox: cix: Add ACPI support and channel lookup | Sky1-Linux | n/a (Sky1 patches-next, forward-ported) | out of tree | Carried until mainline has the Sky1 drivers; rebased at each kernel move |
| 0006 | 0006 | sky1/0074 | firmware: arm_scmi: Add ACPI boot support for CIX Sky1 | Sky1-Linux | n/a (Sky1 patches-next, forward-ported) | 7.4 SCMI core is fwnode-based with ACPI for PCC only; CIX mailbox part still needed (rc hand-merge) | Carried until mainline has the Sky1 drivers; rebased at each kernel move |
| 0007 | 0007 | - | pinctrl: cix: Update Sky1 pin controller | Sky1-Linux | n/a (Sky1 patches-next, forward-ported) | out of tree | Carried until mainline has the Sky1 drivers; rebased at each kernel move |
| 0008 | 0008 | - | PCI: cadence: sky1: Add ACPI support and fixes | Sky1-Linux | n/a (Sky1 patches-next, forward-ported) | out of tree | Carried until mainline has the Sky1 drivers; rebased at each kernel move |
| 0009 | 0009 | - | phy: cix: Add Sky1 USB and PCIe PHY drivers | Sky1-Linux | n/a (Sky1 patches-next, forward-ported) | out of tree | Carried until mainline has the Sky1 drivers; rebased at each kernel move |
| 0010 | 0010 | - | usb: Add CIX Sky1 USB support | Sky1-Linux | n/a (Sky1 patches-next, forward-ported) | out of tree | Carried until mainline has the Sky1 drivers; rebased at each kernel move |
| 0011 | 0011 | - | drm/panthor: Add Sky1 GPU support and ACPI | Sky1-Linux | n/a (Sky1 patches-next, forward-ported) | out of tree | Carried until mainline has the Sky1 drivers; rebased at each kernel move |
| 0012 | 0012 | sky1/0005 | drm: cix: Add Sky1 display drivers | Sky1-Linux | n/a (Sky1 patches-next, forward-ported) | out of tree | Carried until mainline has the Sky1 drivers; rebased at each kernel move |
| 0013 | 0013 | sky1/0008 | net: Add CIX Sky1 networking drivers | Sky1-Linux | n/a (Sky1 patches-next, forward-ported) | out of tree | Carried until mainline has the Sky1 drivers; rebased at each kernel move |
| 0014 | 0014 | - | sound: Add CIX Sky1 audio drivers | Sky1-Linux | n/a (Sky1 patches-next, forward-ported) | out of tree | Carried until mainline has the Sky1 drivers; rebased at each kernel move |
| 0015 | 0015 | sky1/0010 | media: cix: Add Sky1 video codec (VPU) driver | Sky1-Linux | n/a (Sky1 patches-next, forward-ported) | out of tree | Carried until mainline has the Sky1 drivers; rebased at each kernel move |
| 0016 | 0016 | sky1/0009 | misc: armchina-npu: Add Zhouyi NPU driver for CIX Sky1 | Sky1-Linux | n/a (Sky1 patches-next, forward-ported) | out of tree | Carried until mainline has the Sky1 drivers; rebased at each kernel move |
| 0017 | 0017 | - | thermal: cix: Add Sky1 thermal, power domain, and cpufreq support | Sky1-Linux | n/a (Sky1 patches-next, forward-ported) | out of tree | Carried until mainline has the Sky1 drivers; rebased at each kernel move |
| 0018 | 0018 | - | arm64: cix: Add Sky1 miscellaneous peripheral drivers | Sky1-Linux | n/a (Sky1 patches-next, forward-ported) | btrtl.c hunk in mainline since 7.4 (dropped in the rc port) | Carried until mainline has the Sky1 drivers; rebased at each kernel move |
| 0019 | 0019 | - | remoteproc: cix: Add DSP remoteproc and rpmsg support | Sky1-Linux | n/a (Sky1 patches-next, forward-ported) | out of tree | Carried until mainline has the Sky1 drivers; rebased at each kernel move |
| 0020 | 0020 | - | docs: Add Sky1 platform porting status and build guide | Sky1-Linux | n/a (Sky1 patches-next, forward-ported) | out of tree | Carried until mainline has the Sky1 drivers; rebased at each kernel move |
| 0021 | 0021 | - | arm64: cix: Add missing Sky1 firmware and pinctrl ACPI helpers | Sky1-Linux | n/a (Sky1 patches-next, forward-ported) | out of tree | Carried until mainline has the Sky1 drivers; rebased at each kernel move |
| 0022 | 0022 | sky1/0118 | iommu/arm-smmu-v3: Add ACPI boot-active bypass STEs for CIX Sky1 PCIe | Sky1-Linux | n/a (Sky1 patches-next, forward-ported) | out of tree | Carried until mainline has the Sky1 drivers; rebased at each kernel move |
| 0023 | 0023 | sky1/0119 | drm: add sky1-drm render node bridge for CIX Sky1 SoC | Sky1-Linux | n/a (Sky1 patches-next, forward-ported) | out of tree | Carried until mainline has the Sky1 drivers; rebased at each kernel move |
| 0024 | 0024 | sky1/0120 | drm/sky1: switch from faux_device to platform_device | Sky1-Linux | n/a (Sky1 patches-next, forward-ported) | out of tree | Carried until mainline has the Sky1 drivers; rebased at each kernel move |
| 0025 | 0025 | sky1/0121 | mm: add Mali GPU movable_ops page type support | Sky1-Linux | n/a (Sky1 patches-next, forward-ported) | out of tree | Carried until mainline has the Sky1 drivers; rebased at each kernel move |
| 0026 | 0026 | sky1/0122 | pmdomain/arm: scmi_perf_domain: export helpers for EM power queries | Sky1-Linux | n/a (Sky1 patches-next, forward-ported) | out of tree | Carried until mainline has the Sky1 drivers; rebased at each kernel move |
| 0027 | 0027 | sky1/0123 | drm/linlon-dp: add diagnostic knobs for AFBC and 10bpc scanout gating | Sky1-Linux | n/a (Sky1 patches-next, forward-ported) | out of tree | Carried until mainline has the Sky1 drivers; rebased at each kernel move |
| 0028 | 0028 | sky1/0124 | phy: cix: usbdp: Default to DP mode for static outputs without mode-switch | Sky1-Linux | n/a (Sky1 patches-next, forward-ported) | out of tree | Carried until mainline has the Sky1 drivers; rebased at each kernel move |
| 0029 | 0029 | sky1/0125 | drm/trilin-dptx: tear down DP core on HPD disconnect for clean replug | Sky1-Linux | n/a (Sky1 patches-next, forward-ported) | out of tree | Carried until mainline has the Sky1 drivers; rebased at each kernel move |
| 0030 | 0030 | sky1/0126 | drm/trilin-dptx: reset active_stream_cnt on HPD disconnect | Sky1-Linux | n/a (Sky1 patches-next, forward-ported) | out of tree | Carried until mainline has the Sky1 drivers; rebased at each kernel move |
| 0031 | 0031 | sky1/0127 | media: linlon: add missing VIDEOBUF2_DMA_SG and VIDEOBUF2_MEMOPS dependencies | Sky1-Linux | n/a (Sky1 patches-next, forward-ported) | out of tree | Carried until mainline has the Sky1 drivers; rebased at each kernel move |
| 0032 | 0032 | sky1/0128 | drm/trilin-dptx: add CEC-over-DP-AUX support | Sky1-Linux | n/a (Sky1 patches-next, forward-ported) | out of tree | Carried until mainline has the Sky1 drivers; rebased at each kernel move |
| 0033 | 0033 | sky1/0129 | drm/trilin-dptx: recover link on HPD bounce with degraded DPCD status | Sky1-Linux | n/a (Sky1 patches-next, forward-ported) | out of tree | Carried until mainline has the Sky1 drivers; rebased at each kernel move |
| 0034 | 0034 | sky1/0130 | Kconfig: fix missing dependencies for sky1-socinfo and trilin-dpsub | Sky1-Linux | n/a (Sky1 patches-next, forward-ported) | out of tree | Carried until mainline has the Sky1 drivers; rebased at each kernel move |
| 0035 | 0035 | sky1/0131 | pwm: sky1: fix NULL dereference in suspend | Sky1-Linux | n/a (Sky1 patches-next, forward-ported) | out of tree | Carried until mainline has the Sky1 drivers; rebased at each kernel move |
| 0036 | 0036 | sky1/0132 | fix allmodconfig build warnings across CIX drivers | Sky1-Linux | n/a (Sky1 patches-next, forward-ported) | out of tree | Carried until mainline has the Sky1 drivers; rebased at each kernel move |
| 0037 | 0037 | sky1/0133 | drm/trilin-dptx: retry AUX on cold-plug timeout | Sky1-Linux | n/a (Sky1 patches-next, forward-ported) | out of tree | Carried until mainline has the Sky1 drivers; rebased at each kernel move |
| 0038 | 0038 | sky1/0134 | ASoC: cix: skip HDMI audio links for missing I2S devices | Sky1-Linux | n/a (Sky1 patches-next, forward-ported) | out of tree | Carried until mainline has the Sky1 drivers; rebased at each kernel move |
| 0039 | 0039 | sky1/0135 | drm/trilin-dptx: add ELD reporting and audio infoframe for HDMI/DP | Sky1-Linux | n/a (Sky1 patches-next, forward-ported) | out of tree | Carried until mainline has the Sky1 drivers; rebased at each kernel move |
| 0040 | 0040 | sky1/0136 | drm/cix/dptx: add IEC60958 channel status for extended sample rates | Sky1-Linux | n/a (Sky1 patches-next, forward-ported) | out of tree | Carried until mainline has the Sky1 drivers; rebased at each kernel move |
| 0041 | 0041 | sky1/0137 | drm/cix/dptx: properly disable audio hardware on shutdown and disconnect | Sky1-Linux | n/a (Sky1 patches-next, forward-ported) | out of tree | Carried until mainline has the Sky1 drivers; rebased at each kernel move |
| 0042 | 0042 | sky1/0138 | drm/cix/dptx: suppress spurious ELD warnings at boot | Sky1-Linux | n/a (Sky1 patches-next, forward-ported) | out of tree | Carried until mainline has the Sky1 drivers; rebased at each kernel move |
| 0043 | 0043 | sky1/0139 | cix: remove pre-silicon EMU/FPGA dead code from vendor patches | Sky1-Linux | n/a (Sky1 patches-next, forward-ported) | out of tree | Carried until mainline has the Sky1 drivers; rebased at each kernel move |
| 0044 | 0044 | - | cix: adapt Sky1 drivers to 7.x kernel APIs | mine | not sent (port glue) | n/a | Needed while the Sky1 drivers are out of tree; reworked at each kernel move |
| 0045 | 0045 | post/0003, 0013 | PCI: sky1: stop AER interrupt storms | mine | [Armbian 11552](https://github.com/armbian/build/pull/11552), [Armbian 11652](https://github.com/armbian/build/pull/11652) (edge 4016, merged); [CIX 103](https://github.com/cixtech/cix-linux-main/pull/103) open; [Sky1 47](https://github.com/Sky1-Linux/linux-sky1/pull/47) open | carried downstream | Not mainline material (CIX-only driver). Drop if the Sky1 driver I build from gets an equivalent guard (Sky1 PR 47 merged and my base moved to it), then a board soak |
| 0046 | 0046 | - | misc: armchina-npu: drop IRQF_ONESHOT from non-threaded irq | mine | not sent; CIX already drops IRQF_ONESHOT for 7.0+ | in CIX NPU driver | Drop when the NPU driver I carry (0056, CIX 6.2.0) has the same change; check at the next NPU driver update |
| 0047 | 0047 | - | hwmon: scmi: enable sensors by id and keep thermal zones | mine | mainline series [lore 2/2 v1](https://lore.kernel.org/r/20261208-scmi-cfg-v1-0-05705bc92b5b@gmail.com), [1/2 v2](https://lore.kernel.org/r/20261209-scmi-cfg-v2-v2-1-f753098854c3@gmail.com) | 2/2 (hwmon, keep sensor on -EOPNOTSUPP) in v7.4-rc7 and v7.3.10; 1/2 v2 (firmware answers -EOPNOTSUPP for sensor protocol < 2.0) waits for Sudeep Holla | Both halves are needed: 2/2 alone does not keep the Sky1 sensors, the firmware answers -ENOENT. 7.3: drop the hwmon part only when a 7.3.y has 2/2 AND 1/2, then a board check that all 20 SCMI inputs and 13 thermal zones survive; until 1/2 lands, 0047 sits on top of 2/2 (refreshed with the move to 7.3.11, as rc7 already does). 7.4: same, at the release that has 1/2 |
| 0048 | 0048 | - | cpufreq: cppc: skip redundant perf requests | mine (based on Sky1 0045) | not sent; Christian Loehle (Arm) plans a CPPC change upstream | not upstream | Drop when Loehle's CPPC change lands in the kernel I build on; bench check |
| 0049 | 0049 | post/0004 | PCI: sky1: clear latched local errors on AER interrupts | mine | [Armbian 11552](https://github.com/armbian/build/pull/11552), [Armbian 11652](https://github.com/armbian/build/pull/11652) (edge 4016, merged); [CIX 103](https://github.com/cixtech/cix-linux-main/pull/103) open; [Sky1 47](https://github.com/Sky1-Linux/linux-sky1/pull/47) open | carried downstream | Not mainline material (CIX-only driver). Drop if the Sky1 driver I build from gets an equivalent guard (Sky1 PR 47 merged and my base moved to it), then a board soak |
| 0050 | 0050 | - | DEBUG: log each step of the reboot path | mine (debug) | not sent | n/a | Keep: debug patch, kept until the NVMe/AER fixes are fully upstream (standing rule) |
| 0051 | 0051 | - | DEBUG: PCI: sky1: dump registers when an AER line is disabled | mine (debug) | not sent | n/a | Keep: debug patch, kept until the NVMe/AER fixes are fully upstream (standing rule) |
| 0052 | 0052 | - | PCI: sky1: re-enable an AER line after a spurious burst | mine | [Armbian 11552](https://github.com/armbian/build/pull/11552), [Armbian 11652](https://github.com/armbian/build/pull/11652) (edge 4016, merged); [CIX 103](https://github.com/cixtech/cix-linux-main/pull/103) open; [Sky1 47](https://github.com/Sky1-Linux/linux-sky1/pull/47) open | carried downstream | Not mainline material (CIX-only driver). Drop if the Sky1 driver I build from gets an equivalent guard (Sky1 PR 47 merged and my base moved to it), then a board soak |
| 0053 | 0053 | - | PCI: sky1: ack the LTSSM transition indication on AER lines | mine | [Armbian 11552](https://github.com/armbian/build/pull/11552), [Armbian 11652](https://github.com/armbian/build/pull/11652) (edge 4016, merged); [CIX 103](https://github.com/cixtech/cix-linux-main/pull/103) open; [Sky1 47](https://github.com/Sky1-Linux/linux-sky1/pull/47) open | carried downstream | Not mainline material (CIX-only driver). Drop if the Sky1 driver I build from gets an equivalent guard (Sky1 PR 47 merged and my base moved to it), then a board soak |
| 0054 | 0054 | - | sched/topology: do not spread across CPUs of different capacities | mine | not sent | n/a | Found to have no effect on 2026-11-24 (the SIS_UTIL fix 0055 is what helps): candidate to drop now, after one bench run |
| 0055 | dropped | - | sched/fair: Expand SIS_UTIL scan depth for small LLC system | mainline (Chen Yu) | I reported it; [lore](https://lore.kernel.org/all/20261130081607.3814336-1-yu.c.chen@intel.com/); Armbian edge 4017 and CIX 105 still carry my older stop-gap | tip sched/urgent c8d7d8951baa; in v7.4-rc7 (dropped from rc7) and in v7.3.10 (AUTOSEL; the check marks it `UPSTREAM?`); not in `queue-6.18` (6.18 does not need it) | 7.3: dropped with the move to 7.3.11 (2026-12-23). Ask Armbian (4017) and CIX (PR 105) to swap the stop-gap for it once that move has passed on the board |
| 0056 | 0056 | post/0012 | misc: armchina-npu: update to CIX NPU driver 6.2.0 | mine (CIX NPU driver 6.2.0) | NPU bug reports: cixtech/cix_opensource__npu_driver issue 2 + PR 3 | not upstream | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0057 | 0057 | - | PCI: sky1: per-line AER storm guard; stop the lines before cancelling the re-arm work | mine | [Armbian 11552](https://github.com/armbian/build/pull/11552), [Armbian 11652](https://github.com/armbian/build/pull/11652) (edge 4016, merged); [CIX 103](https://github.com/cixtech/cix-linux-main/pull/103) open; [Sky1 47](https://github.com/Sky1-Linux/linux-sky1/pull/47) open | carried downstream | Not mainline material (CIX-only driver). Drop if the Sky1 driver I build from gets an equivalent guard (Sky1 PR 47 merged and my base moved to it), then a board soak |
| 0058 | 0058 | post/0002 | net: r8125: don't report work from the "other" vector at budget 0 | mine | not sent (Sky1 r8125 vendor driver) | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0059 | 0059 | post/0014 | rtc: add rx8900 driver with ACPI match (and ACPI match for hym8563) | CIX (Jianfeng Liu) | n/a (from cix-linux-main 3d5f823) | CIX tree only | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0060 | 0060 | post/0015 | i2c: cadence: let ACPI enumerate devices on the bus | mine | not sent | n/a | Drop if mainline i2c-cadence gains ACPI child enumeration; low value upstream |
| 0061 | 0061 | - | usb: cdns3: cdnsp-plat: set up the controller roles at probe | mine | not sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0062 | 0062 | post/0016 | usb: cdns3: fix spin lock issue in suspend/resume | CIX (Jianfeng Liu) | n/a (from cix-linux-main 3d5f823) | CIX tree only | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0063 | 0063 | - | usb: cdns3: cdnsp-plat: don't call cdns_resume() under cdns->lock | mine | not sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0064 | 0064 | post/0017 | usb: cdns3: fix TypeC hotplug enumerati on failure | CIX (Jianfeng Liu) | n/a (from cix-linux-main 3d5f823) | CIX tree only | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0065 | 0065 | post/0018 | DPTSW-24991: usb: fix SError during poweroff by releasing gadget before shutdown | CIX (hongliang.yang) | n/a (from cix-linux-main 3d5f823) | CIX tree only | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0066 | 0066 | post/0019 | DPTSW-25423: usb: cdns3: sky1: disabled IRQ before disabling clocks | CIX (hongliang.yang) | n/a (from cix-linux-main 3d5f823) | CIX tree only | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0067 | 0067 | post/0020 | DPTSW-10531-1: USB: CDNSP: fix bug for incorrect cdns version | CIX (Jianfeng Liu) | n/a (from cix-linux-main 3d5f823) | CIX tree only | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0068 | 0068 | post/0021 | watchdog: sbsa: Update the value of the refresh register on Sky1 | CIX (Jianfeng Liu) | n/a (from cix-linux-main 3d5f823) | CIX tree only | Touches mainline sbsa_gwdt next to my 0143: recheck when 0143 lands in 7.3.y |
| 0069 | 0069 | post/0022 | firmware: arm_scmi: mailbox: set max_rx_timeout_ms to 300ms | CIX (Jianfeng Liu) | n/a (from cix-linux-main 3d5f823) | CIX tree only | Touches mainline arm_scmi mailbox: drop if mainline or my base takes an equivalent; the check flags it |
| 0070 | 0070 | post/0023 | arm-smmu-v3: add suspend/resume support | CIX (Jianfeng Liu) | n/a (from cix-linux-main 3d5f823) | CIX tree only | Touches mainline arm-smmu-v3: drop if mainline or my base takes an equivalent; the check flags it |
| 0071 | 0071 | post/0024 | pmdomain: fix dev_pm_domain_attach_by_name for sky1 mali driver | CIX (Jianfeng Liu) | n/a (from cix-linux-main 3d5f823) | CIX tree only | Touches mainline pmdomain: drop if mainline or my base takes an equivalent; the check flags it |
| 0072 | 0072 | post/0025 | thermal: set thermal_zone type from firmware in acpi_thermal_register_thermal_zone | CIX (Jianfeng Liu) | n/a (from cix-linux-main 3d5f823) | CIX tree only | Touches mainline ACPI thermal: drop if mainline or my base takes an equivalent; the check flags it |
| 0073 | 0073 | post/0026 | pwm: sky1: check pwm state before enable/disable clk in STR | CIX (Jianfeng Liu) | n/a (from cix-linux-main 3d5f823) | CIX tree only | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0074 | 0074 | post/0027 | dma350: add str support | CIX (Jianfeng Liu) | n/a (from cix-linux-main 3d5f823) | CIX tree only | Touches mainline arm-dma350: drop if mainline or my base takes an equivalent; the check flags it |
| 0075 | 0075 | post/0028 | arm64: add model name for Cix Sky1 Soc | CIX (Jianfeng Liu) | n/a (from cix-linux-main 3d5f823) | CIX tree only | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0076 | 0076 | post/0029 | dptx: check null pointer in trilin_dp_panel_hw_cfg | CIX (Jianfeng Liu) | n/a (from cix-linux-main 3d5f823) | CIX tree only | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0077 | 0077 | post/0030 | optee: check system_state when probing at shutdown | CIX (Jianfeng Liu) | n/a (from cix-linux-main 3d5f823) | CIX tree only | Touches mainline optee: drop if mainline or my base takes an equivalent; the check flags it |
| 0078 | 0078 | post/0031 | drm: widen the plane mask to 64 bits | CIX (Jianfeng Liu) | n/a (from cix-linux-main 3d5f823) | CIX tree only | Touches mainline drm core: drop if mainline or my base takes an equivalent; the check flags it |
| 0081 | 0081 | - | pmdomain: scmi: expose scmi_perf_domain_freq_get() helper | CIX (Jianfeng Liu) | n/a (from cix-linux-main 3d5f823) | CIX tree only | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0082 | 0082 | post/0037 | DPTSW-26437: iommu/arm-smmu-v3: fix IRQ setup on resume from suspend | CIX (Jianfeng Liu) | n/a (from cix-linux-main 3d5f823) | CIX tree only | Touches mainline arm-smmu-v3: drop if mainline or my base takes an equivalent; the check flags it |
| 0083 | 0083 | post/0038 | add thermal IPA support | CIX (Jianfeng Liu) | n/a (from cix-linux-main 3d5f823) | CIX tree only | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0084 | 0084 | post/0039 | thermal: power_allocator: accept ACPI passive trips out of IPA order | CIX (Jianfeng Liu) | n/a (from cix-linux-main 3d5f823) | CIX tree only | Touches mainline thermal power_allocator: drop if mainline or my base takes an equivalent; the check flags it |
| 0085 | 0085 | post/0034 | ACPI: thermal: bind devfreq cooling devices via devfreq parent fwnode | CIX (Devin Li) | n/a (from cix-linux-main 3d5f823) | CIX tree only | Touches mainline ACPI thermal: drop if mainline or my base takes an equivalent; the check flags it |
| 0086 | 0086 | post/0040 | DPTSW-16421: thermal: Register the GPU Energy Model using SCMI protocol driver | CIX (cunyuan) | n/a (from cix-linux-main 3d5f823) | CIX tree only | Touches mainline thermal: drop if mainline or my base takes an equivalent; the check flags it |
| 0087 | 0087 | post/0041 | thermal: ipa: enhance ipa | CIX (Jianfeng Liu) | n/a (from cix-linux-main 3d5f823) | CIX tree only | Touches mainline thermal IPA: drop if mainline or my base takes an equivalent; the check flags it |
| 0088 | 0088 | post/0042 | clk: cix audss: fix str | CIX (Jianfeng Liu) | n/a (from cix-linux-main 3d5f823) | CIX tree only | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0089 | 0089 | post/0043 | drm: cix: fix hdmi str | CIX (leeboby) | n/a (from cix-linux-main 3d5f823) | CIX tree only | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0090 | 0090 | post/0044 | PROJ031-2: backlight: pwm-backlight: add acpi support for cix | CIX (Jianfeng Liu) | n/a (from cix-linux-main 3d5f823) | CIX tree only | Touches mainline pwm-backlight: drop if mainline or my base takes an equivalent; the check flags it |
| 0091 | 0091 | - | drm/cix: build the display drivers on the 7.3 DRM API | mine | not sent (port glue) | n/a | Reworked at each kernel move (7.4 has its own 0135) |
| 0092 | 0092 | post/0045 | drm: linlondp: merge updates from 26q2 | mine (CIX 26q2 linlondp, hand-ported) | not sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0093 | 0093 | post/0046 | drm/cix: dptx: report disconnected when no sink answers on AUX | mine | [Armbian 11597](https://github.com/armbian/build/pull/11597) (merged) | carried downstream | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0094 | 0094 | post/0047 | rtc: rx8900: fix the Kconfig dependency, work setup and raw register writes | mine | [Armbian 11597](https://github.com/armbian/build/pull/11597) (edge 4018, 6.18 2008, merged) | carried downstream | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0095 | 0095 | post/0048 | arm64: cix: model name: check the record length, fall back when unset | mine | [Armbian 11597](https://github.com/armbian/build/pull/11597) (edge 4019, 6.18 2009, merged) | carried downstream | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0096 | 0096 | post/0049 | drm/cix: dptx: defer the probe while the DP-to-HDMI bridge GPIO is not ready | mine | [Armbian 11597](https://github.com/armbian/build/pull/11597) (edge 4020, 6.18 2010, merged) | carried downstream | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0097 | 0097 | post/0050 | nvme-pci: let max_host_mem_size_mb be changed at run time | mine (debug knob) | not sent | n/a | Keep while the NVMe HMB work is open |
| 0098 | 0098 | post/0051 | nvme-pci: log how the shutdown at reboot/poweroff ended | mine (debug log) | not sent | n/a | Keep: debug patch, kept until the NVMe/AER fixes are fully upstream (standing rule) |
| 0099 | 0099 | post/0052 | PCI: sky1: shut down the firmware's NVMe controller before resetting it | mine | [Armbian 11628](https://github.com/armbian/build/pull/11628), [Armbian 11652](https://github.com/armbian/build/pull/11652) (edge 4022, merged); [CIX 106](https://github.com/cixtech/cix-linux-main/pull/106) (CIX wants a generic way); [Sky1 49](https://github.com/Sky1-Linux/linux-sky1/pull/49) open | carried downstream | Not mainline material. Drop if CIX or Sky1 take a hand-off (generic form under discussion in CIX PR 106) and my base moves to it; warm-reboot board run first |
| 0100 | 0100 | post/0053 | PCI: sky1: keep the slot powered across a failed probe, trace the link through probe | mine (link trace) | not sent | n/a | Keep: debug patch, kept until the NVMe/AER fixes are fully upstream (standing rule) |
| 0101 | 0101 | post/0054 | PCI: sky1: poll the firmware's link state from the ACPI scan to the probe (board test) | mine (link poll) | not sent | n/a | Keep: debug patch, kept until the NVMe/AER fixes are fully upstream (standing rule) |
| 0102 | 0102 | post/0055 | PCI: sky1: hand the firmware's NVMe off at the ACPI scan, while its link is up | mine | [Armbian 11628](https://github.com/armbian/build/pull/11628), [Armbian 11652](https://github.com/armbian/build/pull/11652) (edge 4022, merged); [CIX 106](https://github.com/cixtech/cix-linux-main/pull/106) (CIX wants a generic way); [Sky1 49](https://github.com/Sky1-Linux/linux-sky1/pull/49) open | carried downstream | Not mainline material. Drop if CIX or Sky1 take a hand-off (generic form under discussion in CIX PR 106) and my base moves to it; warm-reboot board run first |
| 0103 | 0103 | post/0056 | PCI: sky1: fix a use-after-free of the link-poll thread | mine | not sent | n/a | Not mainline material. Drop if CIX or Sky1 take a hand-off (generic form under discussion in CIX PR 106) and my base moves to it; warm-reboot board run first |
| 0104 | 0104 | post/0057 | PCI: sky1: disable the drive and stop its bus mastering after the hand-off | mine | [Armbian 11628](https://github.com/armbian/build/pull/11628), [Armbian 11652](https://github.com/armbian/build/pull/11652) (edge 4022, merged); [CIX 106](https://github.com/cixtech/cix-linux-main/pull/106) (CIX wants a generic way); [Sky1 49](https://github.com/Sky1-Linux/linux-sky1/pull/49) open | carried downstream | Not mainline material. Drop if CIX or Sky1 take a hand-off (generic form under discussion in CIX PR 106) and my base moves to it; warm-reboot board run first |
| 0105 | 0105 | post/0058 | drm/cix: dptx: keep expected no-sink AUX timeouts off the console | mine | not sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0106 | 0106 | post/0059 | regulator: fixed: let ACPI devices probe again | mine | [CIX 104](https://github.com/cixtech/cix-linux-main/pull/104) closed; Armbian edge 0033 carries the same check | mainline f7396c2dbbc1 still rejects ACPI fixed regulators | Drop if mainline or 7.3.y relaxes the check for ACPI devices (watch drivers/regulator/fixed.c); boot check that NVMe and the PRP0001 supplies probe |
| 0107 | 0107 | post/0060 | ALSA: hda: cix-ipbloq: take the ACPI DMA pool from memory the driver owns | mine | [Armbian 11764](https://github.com/armbian/build/pull/11764) (edge 4031), [Armbian 11761](https://github.com/armbian/build/pull/11761) (6.18 2014), merged; CIX issue 111 item 1 (CIX points at firmware) | carried downstream | Drop if the firmware reserves the HDA carve-out (CIX 2026Q2 SDK does) AND the firmware on my board has it, or CIX takes an RSVL-if-reserved form; boot loop check for the HDA oops |
| 0108 | 0108 | post/0061 | PCI: sky1: write the Root Error Command back to the AER capability | mine | [Armbian 11552](https://github.com/armbian/build/pull/11552), [Armbian 11652](https://github.com/armbian/build/pull/11652) (edge 4016, merged); [CIX 103](https://github.com/cixtech/cix-linux-main/pull/103) open; [Sky1 47](https://github.com/Sky1-Linux/linux-sky1/pull/47) open | carried downstream | Not mainline material (CIX-only driver). Drop if the Sky1 driver I build from gets an equivalent guard (Sky1 PR 47 merged and my base moved to it), then a board soak |
| 0109 | 0109 | post/0062 | PCI: sky1: rate-limit the messages of the AER interrupt handlers | mine | [Armbian 11552](https://github.com/armbian/build/pull/11552), [Armbian 11652](https://github.com/armbian/build/pull/11652) (edge 4016, merged); [CIX 103](https://github.com/cixtech/cix-linux-main/pull/103) open; [Sky1 47](https://github.com/Sky1-Linux/linux-sky1/pull/47) open | carried downstream | Not mainline material (CIX-only driver). Drop if the Sky1 driver I build from gets an equivalent guard (Sky1 PR 47 merged and my base moved to it), then a board soak |
| 0110 | 0110 | post/0063 | PCI: sky1: do not stop AER lines that were never set up on remove | mine | [Armbian 11552](https://github.com/armbian/build/pull/11552), [Armbian 11652](https://github.com/armbian/build/pull/11652) (edge 4016, merged); [CIX 103](https://github.com/cixtech/cix-linux-main/pull/103) open; [Sky1 47](https://github.com/Sky1-Linux/linux-sky1/pull/47) open | carried downstream | Not mainline material (CIX-only driver). Drop if the Sky1 driver I build from gets an equivalent guard (Sky1 PR 47 merged and my base moved to it), then a board soak |
| 0111 | 0111 | post/0064 | PCI: sky1: tighten the resource and status checks of the NVMe hand-off | mine | [Armbian 11628](https://github.com/armbian/build/pull/11628), [Armbian 11652](https://github.com/armbian/build/pull/11652) (edge 4022, merged); [CIX 106](https://github.com/cixtech/cix-linux-main/pull/106) (CIX wants a generic way); [Sky1 49](https://github.com/Sky1-Linux/linux-sky1/pull/49) open | carried downstream | Not mainline material. Drop if CIX or Sky1 take a hand-off (generic form under discussion in CIX PR 106) and my base moves to it; warm-reboot board run first |
| 0112 | 0112 | post/0065 | PCI: sky1: forget old AER bursts in the storm guard | mine | [Armbian 11552](https://github.com/armbian/build/pull/11552), [Armbian 11652](https://github.com/armbian/build/pull/11652) (edge 4016, merged); [CIX 103](https://github.com/cixtech/cix-linux-main/pull/103) open; [Sky1 47](https://github.com/Sky1-Linux/linux-sky1/pull/47) open | carried downstream | Not mainline material (CIX-only driver). Drop if the Sky1 driver I build from gets an equivalent guard (Sky1 PR 47 merged and my base moved to it), then a board soak |
| 0113 | 0113 | post/0066 | PCI: sky1: return the kthread error from probe, check for a missing bus | mine | [CIX 107](https://github.com/cixtech/cix-linux-main/pull/107) (4023) open; [Sky1 50](https://github.com/Sky1-Linux/linux-sky1/pull/50) open | open | Drop if Sky1 PR 50 merges and my base moves to it |
| 0114 | 0114 | post/0067 | PCI: sky1: remove the debug register dump from the AER storm guard | mine | [Armbian 11552](https://github.com/armbian/build/pull/11552), [Armbian 11652](https://github.com/armbian/build/pull/11652) (edge 4016, merged); [CIX 103](https://github.com/cixtech/cix-linux-main/pull/103) open; [Sky1 47](https://github.com/Sky1-Linux/linux-sky1/pull/47) open | carried downstream | Not mainline material (CIX-only driver). Drop if the Sky1 driver I build from gets an equivalent guard (Sky1 PR 47 merged and my base moved to it), then a board soak |
| 0115 | 0115 | post/0068 | nvme-pci: only warn when the shutdown did not complete | mine | not sent | n/a | Goes with 0098; keep while the NVMe shutdown work is open |
| 0116 | 0116 | post/0069 | iommu/arm-smmu-v3: gate the Sky1 ACPI quirk on the firmware, spare untrusted devices | mine | not sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix (Sky1 SMMU quirk) |
| 0117 | 0117 | post/0070 | iommu/arm-smmu-v3: abort streams while suspended, report a failed resume | mine | not sent | n/a | Not upstream; mainline arm-smmu-v3 has no suspend/resume. Drop if mainline adds SMMU suspend (then rework CIX 0070/0082 too) |
| 0118 | 0118 | post/0071 | iommu/arm-smmu-v3: let the per-SID event suppression recover | mine | not sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix (Sky1 0040) |
| 0119 | 0119 | post/0072 | dmaengine: arm-dma350: reset and restore only on system resume | mine | not sent | n/a | Goes with CIX 0074 (dma350 STR); drop together if mainline arm-dma350 gains PM |
| 0120 | 0120 | - | rpmsg: virtio: keep TX callbacks enabled for every device | mine | not sent | n/a | Candidate for mainline (rpmsg core); drop when an equivalent lands |
| 0121 | 0121 | post/0073 | arm64: Kconfig: restore ARCH_DEFAULT_KEXEC_IMAGE_VERIFY_SIG, drop the second ARCH_CIX | mine | not sent | n/a | Build-config fix to the Sky1 Kconfig hunk; drop when Sky1 fixes 0018 |
| 0122 | 0122 | post/0074 | cpufreq: cppc: skip a repeated request only if the last one succeeded | mine | not sent | n/a | Goes with 0048 |
| 0123 | 0123 | post/0075 | rtc: rx8900: do not re-enable an unacknowledged IRQ, stop the work before the IRQ is freed | mine | not sent | n/a | Goes with the CIX rx8900 driver (0059); drop if CIX folds it |
| 0124 | 0124 | - | drm/panthor: redo the Sky1 reset and Q-channel sequence on system resume | mine | not sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix (Sky1 panthor) |
| 0125 | 0125 | post/0076 | drm/cix: dptx: retry the cold-plug DPCD read on the errors that occur | mine | not sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0126 | 0126 | post/0077 | drm/cix: dptx: turn the streams off on HPD disconnect | mine | not sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0127 | 0127 | post/0078 | drm/cix: dptx: make the HPD-bounce recovery end in a modeset | mine | not sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0128 | 0128 | post/0079 | drm/cix: dptx: unregister the audio codec when bind fails, fix teardown order | mine | not sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0129 | 0129 | post/0080 | drm/cix: dptx: audio: lock the ELD read, don't touch a powered-down core | mine | not sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0130 | folded | - | ASoC: hdmi-codec: keep parsing the ELD at stream startup | mine | not sent | 7.4 hdmi-codec already parses the ELD at startup (folded into 0042 on the rc track) | 7.3: keep (7.3.y will not get it). Gone at the 7.4 move |
| 0131 | folded | post/0081 | ACPI: thermal: don't bind a cooling device that has no ACPI device | mine | not sent | n/a | Folded into 0085 on the rc track; goes with CIX 0085 |
| 0132 | 0132 | post/0082 | backlight: pwm_bl: set the hotkey brightness through the backlight core | mine | not sent | n/a | Goes with CIX 0090 |
| 0133 | 0133 | post/0083 | drm/linlon-dp: fix the error path for a plane left without formats | mine | not sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0134 | 0134 | post/0084 | misc: armchina-npu: restrict /dev/aipu and fix unsafe ioctl paths | mine | not sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix (NPU) |
| 0135 | 0136 | post/0085 | clk: scmi: don't gate unused clocks under ACPI | mine | Armbian edge 4021 / 6.18 2011 drafted (not in the merged list) | not upstream | Not mainline material as is (clk-scmi under ACPI). Keep |
| 0136 | 0137 | post/0086 | pinctrl: cix: sky1: leave the pads to the firmware across suspend under ACPI | mine | not sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix (Sky1 pinctrl) |
| 0137 | 0138 | post/0087 | PCI: sky1: leave PERST# alone across system sleep under ACPI | mine | not sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0138 | 0139 | post/0088 | PCI: sky1: take the controller clocks by their ACPI name | mine | [Armbian 11761](https://github.com/armbian/build/pull/11761) (6.18 driver bring-over) | carried downstream | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0139 | 0140 | post/0089 | pinctrl: cix: sky1: apply the ACPI pin hog groups | mine | [Armbian 11761](https://github.com/armbian/build/pull/11761) | carried downstream | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0140 | 0141 | post/0090 | ALSA: hda: cix-ipbloq: resend the init verbs only to a powered controller | mine | [Armbian 11761](https://github.com/armbian/build/pull/11761) (6.18 2013, merged) | carried downstream | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0141 | 0142 | post/0091 | usb: cdns3: sky1: remove the xHCI host before gating the clocks at shutdown | mine | [Armbian 11758](https://github.com/armbian/build/pull/11758) (edge 4030, 6.18 2012, merged); [CIX 109](https://github.com/cixtech/cix-linux-main/pull/109) open; CIX plans to merge (issue 111) | carried downstream | Drop if CIX merges PR 109 and my base takes it |
| 0142 | 0143 | post/0092 | usb: cdns3: fix xhci timeout at resume from STR | CIX (Jianfeng Liu) | n/a (from cix-linux-main 3d5f823) | CIX tree only | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0143 | dropped | - (in 6.18.71) | watchdog: sbsa_gwdt: restore WOR on resume | mine | mainline [lore](https://lore.kernel.org/r/20261208-sbsa-wor2-v1-1-d286d54fadd6@gmail.com); [Armbian 11775](https://github.com/armbian/build/pull/11775) (edge 4033, 6.18 2015: the broader offset+state form, merged) | In v7.4-rc7 (dropped there) and in v7.3.10 (the check marks it `UPSTREAM`) and in 6.18.71 | 7.3: dropped with the move to 7.3.11 (2026-12-23); its board run includes a suspend + warm-reboot check (Unsafe Shutdowns flat). 6.18: my offset+state form was dropped with the 6.18.71 move. Armbian 4033/2015 then overlap the stable fix: refresh or retire them |
| 0144 | 0145 | post/0093 | usb: cdns3: cdnsp-plat: re-initialise the xHCI on every system resume | mine | [Armbian 11776](https://github.com/armbian/build/pull/11776) (edge 4032, merged) | carried downstream | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0147 | 0148 | post/0094 | phy: cix: pcie: keep the firmware's setup for a lane split with no sequence | mine | [Armbian 11791](https://github.com/armbian/build/pull/11791) (edge 4034, merged); [CIX 112](https://github.com/cixtech/cix-linux-main/pull/112) open | carried downstream | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0148 | 0149 | - | cix: move the per-event driver messages to debug level | mine | not sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0149 | 0150 | post/0095 | rtc: rx8900: turn the update interrupt off before arming the suspend wake-up | mine | [Armbian 11793](https://github.com/armbian/build/pull/11793) (edge 4035), [Armbian 11837](https://github.com/armbian/build/pull/11837) (6.18 2016), merged; [CIX 114](https://github.com/cixtech/cix-linux-main/pull/114) open | carried downstream | CIX rtc-rx8900 driver only (mainline uses rtc-rv8803). Drop if CIX merges PR 114 and my base takes it |
| 0150 | 0151 | post/0096 | drm/cix: dptx: start the stream when the sink wakes up after an early enable | mine | [Armbian 11810](https://github.com/armbian/build/pull/11810) (edge 4036-4039, merged); [CIX 115](https://github.com/cixtech/cix-linux-main/pull/115) open | carried downstream | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0151 | 0152 | post/0097 | drm/cix: dptx: don't return an unset value when the PHY has no ops | mine | [Armbian 11810](https://github.com/armbian/build/pull/11810); [CIX 115](https://github.com/cixtech/cix-linux-main/pull/115) | carried downstream | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0152 | 0153 | post/0098 | drm/cix: linlon-dp: resume the DRM clients when resume discards the saved state | mine | [Armbian 11810](https://github.com/armbian/build/pull/11810); [CIX 115](https://github.com/cixtech/cix-linux-main/pull/115) | carried downstream | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0153 | 0154 | post/0099 | drm/cix: dptx: check HPD once after resume | mine | [Armbian 11810](https://github.com/armbian/build/pull/11810); [CIX 115](https://github.com/cixtech/cix-linux-main/pull/115) | carried downstream | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0154 | 0155 | post/0100 | pinctrl: cix: sky1: restore the ACPI pads at resume and apply the HDMI bridge's group | mine | not sent (CIX's ACPI pinctrl already re-applies the pad) | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0155 | 0157 | post/0101 | PCI: sky1: don't print the mapped register addresses | mine | [Sky1 54](https://github.com/Sky1-Linux/linux-sky1/pull/54) open | open | Drop if Sky1 PR 54 merges and my base moves to it |
| 0156 | 0158 | post/0102 | PCI: sky1: don't warn about the AER interrupt replayed at resume | mine | [Sky1 47](https://github.com/Sky1-Linux/linux-sky1/pull/47) v3 open | open | Not mainline material (CIX-only driver). Drop if the Sky1 driver I build from gets an equivalent guard (Sky1 PR 47 merged and my base moved to it), then a board soak |
| 0157 | 0159 | - | drm/cix: linlon-dp: don't dereference an unset crtc in plane atomic_check | mine | [Sky1 51](https://github.com/Sky1-Linux/linux-sky1/pull/51) open | open | Drop if Sky1 PR 51 merges and my base moves to it |
| 0158 | 0160 | post/0103 | PCI: sky1: don't use unset values on three error paths | mine | [Armbian 11836](https://github.com/armbian/build/pull/11836) (edge 4046, merged); [CIX 119](https://github.com/cixtech/cix-linux-main/pull/119) open; [Sky1 55](https://github.com/Sky1-Linux/linux-sky1/pull/55) open | carried downstream | Drop if Sky1 PR 55 merges and my base moves to it |
| 0159 | 0161 | post/0104 | ASoC: cix: reject a sample rate with no mclk setting | mine | [Armbian 11830](https://github.com/armbian/build/pull/11830) (edge 4045, merged); [CIX 118](https://github.com/cixtech/cix-linux-main/pull/118) open | carried downstream | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0160 | 0156 | post/0105 | rtc: rx8900: keep the update interrupt off for the whole suspend | mine | [Armbian 11824](https://github.com/armbian/build/pull/11824) (edge 4040), [Armbian 11837](https://github.com/armbian/build/pull/11837) (6.18 2017), merged; [CIX 114](https://github.com/cixtech/cix-linux-main/pull/114) | carried downstream | Goes with 0149 |
| 0161 | 0162 | post/0108 (scale form) | drm/panthor: report the OPP in use, not the core clock rate, under SCMI perf | mine | [Sky1 52](https://github.com/Sky1-Linux/linux-sky1/pull/52) open | open | Drop if Sky1 PR 52 merges and my base moves to it |
| 0162 | 0163 | post/0109 | drm/cix: dptx: don't check or retrain the link while no stream is on | mine | [Armbian 11830](https://github.com/armbian/build/pull/11830) (edge 4041, merged); [CIX 118](https://github.com/cixtech/cix-linux-main/pull/118); [Sky1 53](https://github.com/Sky1-Linux/linux-sky1/pull/53) | carried downstream | Drop if Sky1 PR 53 merges and my base moves to it |
| 0171 | 0164 | post/0110 | phy: cix: usb3: check the ref clock lookup, not the apb clock twice | mine | [Armbian 11830](https://github.com/armbian/build/pull/11830) (edge 4042, merged); [CIX 118](https://github.com/cixtech/cix-linux-main/pull/118) | carried downstream | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0172 | 0165 | post/0111 | irqchip: sky1-pdc: don't call init code from probe | mine | [Armbian 11830](https://github.com/armbian/build/pull/11830) (edge 4043, merged); [CIX 118](https://github.com/cixtech/cix-linux-main/pull/118) | carried downstream | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0173 | 0166 | post/0112 | watchdog: sky1: fix the enable-bit test in restart | mine | [Sky1 56](https://github.com/Sky1-Linux/linux-sky1/pull/56) open | open | Drop if Sky1 PR 56 merges and my base moves to it |
| 0174 | 0167 | post/0113 | usb: cdnsp-sky1: don't look the clocks up again on every role change | mine | [Armbian 11830](https://github.com/armbian/build/pull/11830) (edge 4044, merged); [CIX 118](https://github.com/cixtech/cix-linux-main/pull/118) | carried downstream | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0175 | 0168 | post/0106 | rtc: rx8900: clear only the update flag at suspend | mine | [Armbian 11824](https://github.com/armbian/build/pull/11824) (edge 4040), [Armbian 11837](https://github.com/armbian/build/pull/11837) (6.18 2017), merged; [CIX 114](https://github.com/cixtech/cix-linux-main/pull/114) | carried downstream | Goes with 0149 |
| 0176 | 0169 | post/0116 | usb: cdns3: cdnsp-plat: wait for the wrapper and the PHY under ACPI | mine | Armbian/CIX copies drafted (files only) | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0177 | 0170 | post/0117 | remoteproc: cix-dsp: disable runtime PM only after rproc_del() | mine | Armbian/CIX copies drafted (files only) | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0178 | 0171 | post/0118 | ALSA: hda: cix-ipbloq: stop the chip at runtime suspend after a failed probe | mine | not sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0179 | 0172 | post/0119 | pwm: sky1: program the cached state back at resume | mine | Armbian/CIX copies drafted (files only) | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0180 | 0173 | post/0120 | drm/cix: linlon-dp: don't put the ACPI pixel clock twice | mine | Armbian/CIX copies drafted (files only) | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0181 | 0174 | post/0107 | rtc: rx8900: abort the suspend when the wake alarm is already due | mine | [Armbian 11824](https://github.com/armbian/build/pull/11824) (edge 4047), [Armbian 11837](https://github.com/armbian/build/pull/11837) (6.18 2018), merged; CIX 114 (4053) | carried downstream | Goes with 0149 |
| 0182 | - | - (in 6.18.71) | gpio: cadence: Restore irqsave locking for the generic chip lock | mainline (Hiroki Nakajima) | n/a (backport) | mainline e78236a3cada, Cc: stable; in v7.4-rc7 (rc7 refreshed 0018 around it). In v7.3.10 (the check marks it `UPSTREAM?`) | 7.3: dropped with the move to 7.3.11 (2026-12-23); lockdep boot check in its board run. 6.18: the port was dropped with the 6.18.71 move (6.18.71 has the fix) |
| 0184 | 0175 | post/0114 | drm/cix: linlon-dp: resume the DPU before the fence signalling section | mine | Armbian/CIX copies drafted (files only) | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0186 | 0176 | post/0115 | rtc: rx8900: turn the update interrupt on only in the alarm minute | mine | CIX 114 (4059, added Dec 15); [Armbian 12063](https://github.com/armbian/build/pull/12063) (edge 4053 + follow-up 4055, current 2019 + follow-up 2020), merged | carried downstream | Goes with 0149 |
| 0185 | - | post/0121 | misc: armchina-npu: initialise the dynamic sysfs attributes for lockdep | mine | not sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0190 | - | post/0152 | ALSA: hda: cix-ipbloq: use the RSVL range when the firmware reserved it | mine | offered on [CIX issue 81](https://github.com/cixtech/cix-linux-main/issues/81#issuecomment-8255726135) (2026-12-31); no PR sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0193 | - | post/0147 | drm/cix: linlon-dp: pass pipeline state errors on and don't log through a NULL crtc | mine | not sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0194 | - | post/0140 | usb: cdns3: cdnsp-sky1: fail the probe when a register range is missing | mine | not sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0195 | - | post/0146 | phy: cix: usb3, usbdp: return the error from the probe error paths | mine | not sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0196 | - | post/0141 | phy: cix: pcie: don't return an unset value from power_on and exit | mine | not sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0197 | - | post/0142 | PCI: sky1: pass clock, local IRQ and debugfs bus lookup errors on | mine | not sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0198 | - | post/0143 | ASoC: cix: fix the DAI link status check and the TX FIFO drain timeout | mine | not sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0199 | - | post/0144 | mailbox: cix: release the IRQ and return an error for a bad fast channel | mine | not sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0200 | - | post/0145 | drm/cix: dptx: catch an AVI infoframe pack error | mine | not sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0201 | - | post/0123 | PCI: sky1: drop the init mutex when the x2/x1 power enable times out | mine | not sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0202 | - | post/0124 | PCI: sky1: free the local IRQ and stop the PME work before remove gates the clocks | mine | not sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0203 | - | post/0125 | PCI: sky1: mark the devices disconnected on every failed resume, not only a link-down | mine | not sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0204 | - | post/0126 | PCI: sky1: remove the debugfs files on the early probe failures too | mine | not sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0205 | - | post/0127 | drm/cix: dptx: unlock the MST lock on the early returns of encoder enable and disable | mine | not sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0206 | - | post/0128 | drm/cix: linlon-dp: pass -EDEADLK on from the pre-blank snapshot in atomic_check | mine | not sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0207 | - | post/0129 | drm/cix: dptx: forget the dp data when the component bind fails or unbinds | mine | not sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0209 | - | post/0131 | drm/cix: dptx: pick the SST stream source at mode set, not in atomic_check | mine | not sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0210 | - | post/0132 | soc: cix: acpi-resource-lookup: skip reset lookups whose consumer was not found | mine | not sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0211 | - | post/0133 | cpufreq: cppc: forget the last request at system suspend | mine | not sent | n/a | Goes with 0122 (CPPC request skip): drop together with it |
| 0212 | - | post/0134 | drm/panthor: do the Sky1 forced suspend and resume in the normal sleep phase | mine | not sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix (Sky1 panthor) |
| 0213 | - | post/0135 | dmaengine: arm-dma350: undo the clock and runtime PM on a missing channel IRQ | mine | not sent | n/a | Goes with CIX 0074 (dma350 STR, touches mainline arm-dma350): drop together with it, or if mainline takes an equivalent |
| 0214 | - | post/0136 | clocksource: sky1-gpt: register the timer only after the steps that can fail | mine | not sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0215 | - | post/0137 | mailbox: cix: bound the FIFO receive loop as the mainline driver does | mine | not sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0216 | - | post/0138 | usb: typec: rts5453: keep role changes away from the controller during system sleep | mine | not sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0217 | - | post/0139 | usb: cdns3: don't start a role when the Sky1 controller reset failed | mine | not sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0219 | - | post/0149 | drm/cix: dptx: give the APB clock back when the host init fails | mine | not sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0220 | - | post/0150 | drm/cix: dptx: fail the USB-DP PHY init when the PHY does not power on | mine | not sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0221 | - | post/0151 | drm/panthor: detach the SCMI perf domain again when the driver unbinds | mine | not sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix (Sky1 panthor) |
| 0222 | - | post/0154 | misc: armchina-npu: forget the driver state when a probe fails or the driver unbinds | mine | not sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0223 | - | - (port not on main yet) | misc: armchina-npu: sky1: fail the probe when the cores or the private data are missing | mine | not sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0224 | - | - (port not on main yet) | misc: armchina-npu: return an error pointer from the dma-buf map callback | mine | not sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0225 | - | - (port not on main yet) | remoteproc: cix-dsp: free the rproc on every probe failure and keep the watchdog IRQ off | mine | not sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0226 | - | - (port not on main yet) | remoteproc: cix-dsp: handle a failed runtime resume and a missing firmware on resume | mine | not sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0227 | - | - (port not on main yet) | soc: cix: acpi-resource-lookup: check table entries, drop device references and forbid unbind | mine | not sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0228 | - | - (port not on main yet) | thermal: cix: forbid unbinding the CPU power driver and drop a fwnode reference | mine | not sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0229 | - | - (port not on main yet) | ALSA: hda: cix-ipbloq: do not touch the controller when it failed to power up | mine | not sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0230 | - | - (port not on main yet) | ASoC: cix: cdns-i2s-mc: initialise the sample rate divider and undo runtime PM on a failed probe | mine | not sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0231 | - | - (port not on main yet) | clk: cix: sky1-audss: do not runtime suspend on the probe error path | mine | not sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0232 | - | - (port not on main yet) | reset: sky1-audss: forbid unbinding the driver | mine | not sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0233 | - | - (port not on main yet) | pinctrl: sky1: reject pad offsets outside the pin table | mine | not sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0234 | - | - (port not on main yet) | phy: cix: report a failed PHY init and leave the PHY in reset | mine | not sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0235 | - | - (port not on main yet) | phy: cix: carry on cleanly when a reset line is missing | mine | not sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0236 | - | - (port not on main yet) | misc: armchina-npu: release the interrupt before the workqueue | mine | not sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0238 | - | - (port not on main yet) | misc: armchina-npu: let running jobs finish before a suspend | mine | not sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0239 | - | post/0171 | pmdomain: core: give the borrowed fwnode back before the virtual device goes | mine | not sent | n/a | Fixes CIX 0071 (touches mainline pmdomain core): drop together with 0071, or if mainline or my base takes an equivalent |
| 0240 | - | post/0172 | misc: armchina-npu: sky1: do not touch the devfreq after removing it | mine | not sent | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0241 | - | post/0173 | phy: cix: usbdp: set the plug direction bit under ACPI | mine | [Sky1 issue 58](https://github.com/Sky1-Linux/linux-sky1/issues/58) (with the patch) open | n/a | Out-of-tree vendor driver: drop only if my base (Sky1 or CIX) takes an equal fix |
| 0242 | - | post/0174 | rtc: rx8900: keep the alarm safe when a time read fails or comes late | mine | [Armbian 12063](https://github.com/armbian/build/pull/12063) (edge 4055, 6.18 2020), merged | carried downstream | Goes with 0186 (CIX rtc-rx8900 driver) |
| 0244 | - | post/0175 | pmdomain: core: keep the domain number of ACPI power-domains references | mine | [Sky1 57](https://github.com/Sky1-Linux/linux-sky1/pull/57) open; Armbian current took CIX's own fix instead ([Armbian 12131](https://github.com/armbian/build/pull/12131), cix-6.18/2021, merged) | n/a | Touches mainline pmdomain core: drop if mainline or my base takes an equivalent |
| 0245 | - | post/0153 | phy: cix: usb3, usbdp: let a board test leave the resets alone at probe | mine | not sent | n/a | Board test aid (a `probe_reset` module parameter, default unchanged), not for upstream as is. The link test it was made for ended on 2026-12-30 and that work is parked, so it can go at a later cleanup |
| 0246 | - | post/0176 | reset: sky1: wait after a reset is asserted or released | mine | not sent | mainline `reset-sky1` already waits | Drop when my base takes the same wait in both reset drivers, or moves to the mainline `reset-sky1` and has the wait in `reset-sky1-audss` too |
| 0247 | - | post/0177 | dma-coherent: check the translated address of a reserved pool | mine | not sent | the check it corrects is mainline `89461db349cc` | Mainline material. Drop when a mainline or stable kernel I build from checks the translated address; device-tree boot check that the warning stays away |

Numbers missing from the 7.3 column are not on main. Rows from `0185` on have no 7.4 number: since 2026-12-23 the
7.4 branch is only an early-warning check, not a release track. "port not on main yet": a 6.18 port exists as
files but is not in `post/` yet.

## 6.18 only (patches/6.18.71 and patches/6.18-untested)

| File | Subject | Origin | Upstream state | Drop when |
|---|---|---|---|---|
| `0007`, `0011`, `0056`, `0058`, `0065`, `0074`, `0093`, `0118` | Sky1 LTS patches refreshed to apply on 6.18.71 | Sky1-Linux, refreshed by me | out of tree | when the Sky1 LTS series itself applies again (a Sky1 refresh) |
| `post/0001` | irqchip/sky1-pdc, PCI: sky1: use the struct syscore API | mine | needed since the 6.18.64 syscore backport | when the Sky1 LTS series carries the same conversion |
| `post/0013` | PCI: sky1: AER storm guard to parity with the 7.3 track | mine | as 7.3 `0051`-`0053`, `0057` | as the 7.3 AER rows |
| `post/0035` | gpu: panthor: fix suspend/resume for sky1 | CIX | CIX tree only | out-of-tree Sky1 panthor code: if my base takes it |
| `post/0036` | pinctrl: cix: sky1: Unexport sky1_pinctrl_pm_ops | mainline (Krzysztof Kozlowski, via CIX) | in mainline; 6.18.y will not take a sparse fix | keep on 6.18 |
| `post/0108` (scale form) | 6.18 form of 7.3 `0161` | mine | Sky1 PR 52 (LTS form) open | if Sky1 PR 52 merges and the 6.18 base moves |

The other 6.18 ports are listed in the kernel 7 table by their 7.3 number. Ports move into `post/` after their own
6.18 board run; the ledger follows them. The 6.18 form of 7.3 `0143` (offset and state) and the port of `0182` were
dropped with the move to 6.18.71, which has both mainline fixes.

## The Sky1 LTS series under the 6.18 build (linux-sky1 57e018a, `patches/`)

The 6.18 build applies all 139 Sky1 LTS patches first. They are Entrpi's, out of tree, and the check covers them as a
block: none of them was in v6.18.68. 6.18.71 has `0088` (btrtl), and the build skips it after checking that it
reverses cleanly (`patches/6.18.71/upstream.txt`). A Sky1 patch drops out of my build only if Sky1 changes its series
(a new `SKY1_COMMIT`) or a 6.18.y takes the same change, which the check flags. The ones that touch code mainline also
has, and so could show up in a stable release, are `0014` (r8125/r8126 shutdown), `0033` (SMMUv3.2 event definitions),
`0051` (ASPM quirks for Phison and Kingston NVMe), `0084` (pstore ramoops properties), `0088` (btrtl NULL pointer: the
7.4 run shows mainline has a fix there), `0089` (PCI I/O BAR messages) and `0098` (ACPI property string paths).

<details><summary>All 139 Sky1 LTS patches</summary>

| Sky1 file | Subject | In my 6.18 build |
|---|---|---|
| 0001 | arm64: dts: cix: Add Sky1 SoC and Radxa Orion O6 device tree | as is |
| 0002 | pci: cadence: Add CIX Sky1 PCIe host controller driver | as is |
| 0003 | arm64: cix: Add Sky1 infrastructure drivers | as is |
| 0004 | usb: phy: Add CIX Sky1 USB and PHY drivers | as is |
| 0005 | drm: cix: Add Sky1 display drivers | as is |
| 0006 | drm/panthor: Add CIX Sky1 GPU support | as is |
| 0007 | sound: audio: Add CIX Sky1 audio, DSP, and HDA drivers | refreshed copy in patches/6.18.71/ |
| 0008 | net: Add CIX Sky1 networking drivers | as is |
| 0009 | misc: armchina-npu: Add Zhouyi NPU driver for CIX Sky1 | as is |
| 0010 | media: cix: Add Sky1 video codec (VPU) driver | as is |
| 0011 | irqchip: iommu: perf: Add CIX Sky1 support | refreshed copy in patches/6.18.71/ |
| 0012 | arm64: cix: Add Sky1 thermal, PWM, watchdog, and misc drivers | as is |
| 0013 | scripts: Add Sky1 kernel development tools | as is |
| 0014 | net: realtek: fix shutdown panic in r8125/r8126 get_stats64 | as is |
| 0015 | drm/panthor: Add SCMI perf domain support for GPU DVFS | as is |
| 0016 | arm64: dts: cix: Add GPU OPP table for Sky1 | as is |
| 0017 | drm/panthor: Fix SCMI perf domain DVFS to use existing virtual device | as is |
| 0018 | arm64: dts: cix: Fix WiFi RFKill GPIO on Orion O6 and O6N | as is |
| 0019 | arm64: dts: cix: Add GPIO LEDs and fix pinctrl on Orion O6 and O6N | as is |
| 0020 | arm64: dts: cix: Add Orange Pi 6 Plus device tree | as is |
| 0021 | drm/cix: Fix compiler warnings in DPTX display driver | as is |
| 0022 | drm/cix: Add DRM bridge chain for PS185 DP-to-HDMI on Orange Pi 6 Plus | as is |
| 0023 | drm/panthor: Rate-limit SCMI perf domain DVFS requests | as is |
| 0024 | arm64: dts: cix: Add board-specific compatible string to Orange Pi 6 Plus | as is |
| 0025 | Update README: 24 patches, add individual patch list, OPi6+ support | as is |
| 0026 | arm64: dts: cix: Enable USB-C DisplayPort alt mode on Orion O6 | as is |
| 0027 | drm/cix: Fix DPTX link rate selection for optimal bandwidth margin | as is |
| 0028 | arm64: dts: cix: Fix PCIe power supply GPIO assignments on Orion O6/O6N | as is |
| 0029 | update-dev-boot: sync kernel and DTB files to EFI partition | as is |
| 0030 | arm64: dts: cix: Fix O6N power tree, convert USB-C PD to TCPCI | as is |
| 0031 | arm64: dts: cix: Add USB overcurrent and NVMe wake GPIOs on Orion O6 | as is |
| 0032 | arm64: dts: cix: Set O6N DP PHY to pure DisplayPort mode | as is |
| 0033 | iommu/arm-smmu-v3: Add SMMUv3.2 event definitions | as is |
| 0034 | arm64: dts: cix: Add dma-coherent to SMMU nodes | as is |
| 0035 | arm64: dts: cix: Add boot-active-sids to PCIe SMMU for bypass | as is |
| 0036 | arm64: dts: cix: Add #msi-cells to ITS node | as is |
| 0037 | update-dev-boot: fix DTB sort key to use full path | as is |
| 0038 | arm64: dts: cix: Add missing DPU SIDs and enable GOP RMR from IORT | as is |
| 0039 | arm64: dts: cix: Enable PCIe SMMU on Orion O6 | as is |
| 0040 | iommu/arm-smmu-v3: Add per-SID event auto-suppression | as is |
| 0041 | update-dev-boot: handle .rN revision suffix in kernel names | as is |
| 0042 | net: realtek: r8125/r8126: Add IRQ affinity hint for performance cores | as is |
| 0043 | PCI: cadence: sky1: Add ASPM control and wakeup improvements | as is |
| 0044 | drm: cix: dptx: Fix suspend/resume deadlock and improve PM handling | as is |
| 0045 | cpufreq: cppc: Skip redundant frequency updates | as is |
| 0046 | drm: cix: dptx: Use freezable workqueue for HPD handling | as is |
| 0047 | drm: cix: dptx: Improve PSR implementation | as is |
| 0048 | thermal: cix: Add IPA power integration for cpufreq_cooling | as is |
| 0049 | drm: cix: linlon-dp: Handle vblank event on flip timeout | as is |
| 0050 | iommu/arm-smmu-v3: Add PCIe ATS override option for Sky1 | as is |
| 0051 | PCI: Add ASPM quirks for Phison and Kingston NVMe drives | as is |
| 0052 | drm: cix: dptx: Fix hotplug state machine on repeated resets | as is |
| 0053 | drm/panthor: Add ACPI support | as is |
| 0054 | usb: Enable runtime PM by default for Sky1 USB controllers | as is |
| 0055 | net: realtek: r8125/r8126: Enable WoL and RSS support | as is |
| 0056 | ASoC/ALSA: CIX Sky1 audio fixes | refreshed copy in patches/6.18.71/ |
| 0057 | arm64: dts: cix: Thermal zone improvements | as is |
| 0058 | gpio: cadence: Add edge IRQ, PM, wake, and ACPI support | refreshed copy in patches/6.18.71/ |
| 0059 | pwm: sky1: Remove clock auto-enable and probe reset | as is |
| 0060 | rtc: hym8563: Add second-level wake-up support | as is |
| 0061 | firmware: arm_scmi: Add ACPI support to transport driver macro | as is |
| 0062 | mfd: syscon: Add ACPI platform driver support | as is |
| 0063 | clocksource: Add CIX Sky1 GPT timer driver | as is |
| 0064 | hwmon: Add CIX Sky1 fan controller driver | as is |
| 0065 | treewide: Add ACPI device IDs for CIX Sky1 SoC peripherals | refreshed copy in patches/6.18.71/ |
| 0066 | net: realtek: r8125/r8126: Add missing RSS object files to Makefile | as is |
| 0067 | gpio: cadence: Fix IRQ storm and harden IRQ handling | as is |
| 0068 | usb: cdns3: Fix runtime PM for Sky1 USB controllers | as is |
| 0069 | mailbox: cix-mailbox: Remove debug print statements | as is |
| 0070 | mailbox: cix-mailbox: Remove use_shmem register offset hack | as is |
| 0071 | mailbox: cix-mailbox: Allow building with ACPI | as is |
| 0072 | firmware: arm_scmi: shmem: Add ACPI shared memory discovery | as is |
| 0073 | firmware: arm_scmi: mailbox: Add ACPI channel validation | as is |
| 0074 | firmware: arm_scmi: Add ACPI boot support for CIX Sky1 | refreshed copy in patches/6.18.71/ |
| 0075 | mailbox: Add ACPI fwnode support for channel lookup | as is |
| 0076 | clk: Add ACPI clock infrastructure for CIX Sky1 | as is |
| 0077 | soc: cix: Add ACPI resource lookup driver | as is |
| 0078 | usb: cdns3: Harden cdnsp-sky1 probe for ACPI boot | as is |
| 0079 | clk: cix: Add ACPI support for sky1-audss clock and reset | as is |
| 0080 | drivers: Fix ACPI boot failures for CIX Sky1 peripherals | as is |
| 0081 | scripts: sky1_lib: Add DMI board detection for ACPI boot | as is |
| 0082 | usb: cdns3: Serialize drd_init to prevent SCMI mailbox flooding | as is |
| 0083 | sound: hda: cix-ipbloq: Add ACPI DMA range map and reserved memory support | as is |
| 0084 | pstore: ramoops: Convert to device_property API for ACPI support | as is |
| 0085 | PCI: ACPI: Suppress cosmetic warnings on CIX Sky1 ACPI boot | as is |
| 0086 | usb: cdns3: Skip destructive hardware reinit under ACPI boot | as is |
| 0087 | phy: cix-usbdp: Skip PHY reset under ACPI boot | as is |
| 0088 | Bluetooth: btrtl: Fix NULL pointer dereference on USB disconnect | skipped: in 6.18.71 |
| 0089 | PCI: Silence I/O BAR assignment failures when no I/O windows exist | as is |
| 0090 | PCI: sky1: Add MCFG quirk for CIX Sky1 Cadence PCIe controllers | as is |
| 0091 | PCI: sky1: Switch ACPI from MCFG quirk to vendor scan handler approach | as is |
| 0092 | PCI: sky1: Always claim CIXH2020 in scan handler to prevent fallback | as is |
| 0093 | PCI: sky1: Fix ACPI probe with proper RSTL reset and regulator support | refreshed copy in patches/6.18.71/ |
| 0094 | treewide: Debug cleanup and minor fixes for Sky1 peripherals | as is |
| 0095 | pmdomain: Enable SCMI power and perf domain registration under ACPI | as is |
| 0096 | drm/panthor: Add ACPI support for Sky1 GPU power-on and DVFS | as is |
| 0097 | drm/cix/dptx: skip compute_config on non-modeset atomic commits | as is |
| 0098 | ACPI: property: restore string-path traversal for graph references | as is |
| 0099 | drm/cix/linlon-dp: clean up ACPI probe logging and guard NULL match | as is |
| 0100 | phy: cix: usbdp: guard syscon regmap access for ACPI boot | as is |
| 0101 | pmdomain: add fwnode-based genpd provider for ACPI power domain consumers | as is |
| 0102 | remoteproc: cix_dsp_rproc: add ACPI boot support | as is |
| 0103 | misc: armchina-npu: add ACPI DVFS support via fwnode genpd provider | as is |
| 0104 | xhci: plat: auto-detect USB3 LPM support for ACPI platform controllers | as is |
| 0105 | PCI: cadence: sky1: skip regulator lookup under ACPI | as is |
| 0106 | clk: cix: sky1-acpi: use CLKT consumer reference for clkdev registration | as is |
| 0107 | audio: cix: sky1: enable HDMI/DisplayPort audio output under ACPI | as is |
| 0108 | scripts: kernel-track-status: handle major version bumps in RC detection | as is |
| 0109 | soc: cix: add ACPI USB scan handler to block PNP0D10 | as is |
| 0110 | usb: cdnsp: add ACPI device matching and PHY reference resolution | as is |
| 0111 | usb: cdnsp: sky1: unify DT and ACPI init paths with PHY probe ordering | as is |
| 0112 | phy: cix: usbdp: enable full PHY reset under ACPI | as is |
| 0113 | scripts: move Sky1 dev tools to sky1-linux-build repo | as is |
| 0114 | dmaengine: arm-dma350: fix ACPI probe missing address translation and IRQ routing | as is |
| 0115 | soc: cix: add ACPI scan handler to override GPU _CCA on Sky1 | as is |
| 0116 | drm: linlon-dp: harden DPU for ACPI boot and Panthor coexistence | as is |
| 0117 | drm/panthor: add ACE-Lite coherency and NC memattr fallback for Sky1 | as is |
| 0118 | iommu/arm-smmu-v3: Add ACPI boot-active bypass STEs for CIX Sky1 PCIe | refreshed copy in patches/6.18.71/ |
| 0119 | drm: add sky1-drm render node bridge for CIX Sky1 SoC | as is |
| 0120 | drm/sky1: switch from faux_device to platform_device | as is |
| 0121 | mm: add Mali GPU movable_ops page type support | as is |
| 0122 | pmdomain/arm: scmi_perf_domain: export helpers for EM power queries | as is |
| 0123 | drm/linlon-dp: add diagnostic knobs for AFBC and 10bpc scanout gating | as is |
| 0124 | phy: cix: usbdp: Default to DP mode for static outputs without mode-switch | as is |
| 0125 | drm/trilin-dptx: tear down DP core on HPD disconnect for clean replug | as is |
| 0126 | drm/trilin-dptx: reset active_stream_cnt on HPD disconnect | as is |
| 0127 | media: linlon: add missing VIDEOBUF2_DMA_SG and VIDEOBUF2_MEMOPS dependencies | as is |
| 0128 | drm/trilin-dptx: add CEC-over-DP-AUX support | as is |
| 0129 | drm/trilin-dptx: recover link on HPD bounce with degraded DPCD status | as is |
| 0130 | Kconfig: fix missing dependencies for sky1-socinfo and trilin-dpsub | as is |
| 0131 | pwm: sky1: fix NULL dereference in suspend | as is |
| 0132 | fix allmodconfig build warnings across CIX drivers | as is |
| 0133 | drm/trilin-dptx: retry AUX on cold-plug timeout | as is |
| 0134 | ASoC: cix: skip HDMI audio links for missing I2S devices | as is |
| 0135 | drm/trilin-dptx: add ELD reporting and audio infoframe for HDMI/DP | as is |
| 0136 | drm/cix/dptx: add IEC60958 channel status for extended sample rates | as is |
| 0137 | drm/cix/dptx: properly disable audio hardware on shutdown and disconnect | as is |
| 0138 | drm/cix/dptx: suppress spurious ELD warnings at boot | as is |
| 0139 | cix: remove pre-silicon EMU/FPGA dead code from vendor patches | as is |

</details>

## Updating this page

After each check run: change "Upstream state" and the watch list for every flagged row, move dropped patches to a
"Dropped" line in [HISTORY.md](../HISTORY.md) with the release and board run that cleared them, and add new patches
as they land on main. The upstream watcher thread runs the check; the docs owner updates this page.
