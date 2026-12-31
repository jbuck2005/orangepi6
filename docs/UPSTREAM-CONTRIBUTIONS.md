# My fixes sent upstream: Armbian, CIX, mainline Linux and Sky1-Linux

Last updated 2026-12-12. This is a count of the fixes from this project that I wrote (author jbuck2005) and where each one
landed. Fixes by CIX, Sky1-Linux, Armbian
developers or anyone else that my kernel carries are not counted. Every kernel 7 fix here was built and run on my
Orange Pi 6 before I sent it; the 6.18 copies were compile-checked.

## Headline numbers

| | |
|---|---|
| **Armbian** | **21 PRs merged**, **48 patch files** I wrote shipping in `armbian/build` (32 in `cix-7.3` edge, 16 in `cix-6.18` current), plus 2 vendor fixes I brought over |
| Armbian, in review | none open |
| **CIX** (`cixtech/cix-linux-main`) | **10 PRs open** (21 patch files), 3 issues filed. CIX has not merged any outside fix of mine yet; Jianfeng Liu (amazingfate) said on Dec 9 he will look at them |
| CIX firmware (`cixtech/bios`) | 3 bug reports open (full-load memory corruption, AC power restore, ACPI table problems) |
| Mainline Linux | **2 patches applied** by Guenter Roeck (watchdog, hwmon; the hwmon one queued for 7.3-stable), 1 reviewed and waiting for Sudeep Holla; Reported-by + Tested-by on a scheduler fix now in tip |
| Sky1-Linux | 10 PRs + 2 issues open |
| This repo | **151 kernel patches I wrote** on Linux 7.3.11 ([patches/7.3](../patches/7.3)), my 6.18 ports of them in [patches/6.18.71/post](../patches/6.18.71/post), 14 [releases](https://github.com/jbuck2005/orangepi6/releases) |

## 1. Armbian (armbian/build)

### Merged (21 PRs)

| Merged | PR | What it fixes | My patch files |
|---|---|---|---|
| Nov 26 | [11552](https://github.com/armbian/build/pull/11552) | PCIe AER interrupt storms (hard lockup on the NVMe root port) and the big.LITTLE wake-up scan regression from 7.2 | cix-7.3/4016, 4017 |
| Dec 1 | [11628](https://github.com/armbian/build/pull/11628) | Firmware's NVMe reset with no shutdown: unsafe shutdown on every boot, no root disk on about 2% of boots | cix-7.3/4022 |
| Dec 2 | [11652](https://github.com/armbian/build/pull/11652) | v2 of the AER storm guard and the NVMe hand-off after review | cix-7.3/4016, 4022 |
| Dec 4 | [11672](https://github.com/armbian/build/pull/11672) | Edge kernel stalled at 1.4 s: debug UART names swapped under ACPI | cix-7.3/4026, cix-6.18/4026 |
| Dec 4 | [11673](https://github.com/armbian/build/pull/11673) | GPU marked DMA-coherent under ACPI though it does not snoop (GPU buffer corruption) | cix-7.3/4024, 4025, cix-6.18/4024 |
| Dec 4 | [11681](https://github.com/armbian/build/pull/11681) | Sky1 panthor changes leaking to other GPUs; build without ACPI | cix-7.3/4027, 4028, 4029 |
| Dec 5 | [11597](https://github.com/armbian/build/pull/11597) | Brought CIX's 6.18 fixes to the current kernel; DP detect with no monitor; RX8900 RTC build/setup; CPU model name | cix-6.18/2008, 2009, 2010, 4016, 4022 (and brought over CIX's 0047 HDMI resume fix); cix-7.3/4018, 4019, 4020 |
| Dec 8 | [11761](https://github.com/armbian/build/pull/11761) | Current 6.18 hung on resume from deep suspend: added the Sky1 PCIe driver, pin controller and resume fixes; HDA init verbs to a powered-down controller; HDA DMA pool on RAM the kernel also uses (random oops at boot) | cix-6.18/2013, 2014 (+ driver bring-over) |
| Dec 8 | [11764](https://github.com/armbian/build/pull/11764) | Same HDA DMA pool corruption on edge | cix-7.3/4031 |
| Dec 8 | [11758](https://github.com/armbian/build/pull/11758) | Reboot panic with a USB stick plugged in | cix-7.3/4030, cix-6.18/2012 |
| Dec 8 | [11775](https://github.com/armbian/build/pull/11775) | Watchdog fired at once after resume (firmware wipes its setting over sleep), making the next shutdown unsafe for the NVMe | cix-7.3/4033, cix-6.18/2015 |
| Dec 8 | [11776](https://github.com/armbian/build/pull/11776) | USB took about 25 s to come back after resume | cix-7.3/4032 |
| Dec 10 | [11791](https://github.com/armbian/build/pull/11791) | PCIe PHY returned an unset value for a lane split with no sequence | cix-7.3/4034 |
| Dec 12 | [11830](https://github.com/armbian/build/pull/11830) | Five small CIX driver fixes: the DP link check with no stream on (0162), the USB3 PHY reference clock check (0171), the PDC probe calling init code (0172, corrected), the Type-C role change clock lookups (0174) and an unsupported audio sample rate (0159) | cix-7.3/4041-4045 |
| Dec 12 | [11810](https://github.com/armbian/build/pull/11810) | Screen stayed dark after deep suspend (HDMI lost hot-plug detect) | cix-7.3/4036-4039 |
| Dec 12 | [11793](https://github.com/armbian/build/pull/11793) | Deep suspend aborted by the RX8900 RTC's 1 Hz update interrupt | cix-7.3/4035 |
| Dec 13 | [11824](https://github.com/armbian/build/pull/11824) | The RX8900 update interrupt kept off for the whole suspend, only the update flag cleared (0175), and a suspend with the wake alarm already due (0181) | cix-7.3/4040, 4047 |
| Dec 13 | [11836](https://github.com/armbian/build/pull/11836) | Unset values on three `pci-sky1` error paths (0158) | cix-7.3/4046 |
| Dec 13 | [11837](https://github.com/armbian/build/pull/11837) | The RX8900 RTC suspend fixes on the current 6.18 kernel, including the wake alarm already due (0181) | cix-6.18/2016, 2017, 2018 |
| Dec 24 | [12063](https://github.com/armbian/build/pull/12063) | RX8900 RTC: the 1 Hz update interrupt on only in the alarm minute (0186), plus the follow-up for the two gaps the review bot found (a failed time read retried, an alarm that became due during the write caught) | cix-7.3/4053, 4055, cix-6.18/2019, 2020 |
| Dec 28 | [12131](https://github.com/armbian/build/pull/12131) | NPU and video codec on the GPU's clock domain under ACPI on the current 6.18 kernel: brought over CIX's own fix, which edge already had, and board-tested it | none (cix-6.18/2021 is CIX's patch) |

### Open, in review

None of mine (the last one, 12131, merged on Dec 28).

Watching, not mine: [12065](https://github.com/armbian/build/pull/12065) moves Armbian's current kernel for this
board to 7.3 next to edge; still open. My `cix-7.3` patches are kept in it.

## 2. CIX (cixtech/cix-linux-main)

### PRs (all open)

| PR | What it fixes |
|---|---|
| [103](https://github.com/cixtech/cix-linux-main/pull/103) | PCIe AER interrupt storms (v2 from review) |
| [105](https://github.com/cixtech/cix-linux-main/pull/105) | Wake-up scan cut short on big.LITTLE (7.2+ scheduler regression) |
| [106](https://github.com/cixtech/cix-linux-main/pull/106) | Firmware's NVMe reset with no shutdown (v2). CIX said on Dec 14 it will not merge it as is and wants a more generic approach; I replied proposing to keep the firmware's live link in the kernel, with a firmware-side fix as the second option |
| [107](https://github.com/cixtech/cix-linux-main/pull/107) | PCIe probe ignored a failed probe-thread start |
| [109](https://github.com/cixtech/cix-linux-main/pull/109) | Reboot panic with a USB stick plugged in (7.3 and 6.18) |
| [112](https://github.com/cixtech/cix-linux-main/pull/112) | PCIe PHY lane split returned an unset value |
| [114](https://github.com/cixtech/cix-linux-main/pull/114) | RTC interrupt aborting deep suspend, plus follow-up 4046 (200/200 clean) and the review follow-ups 0175 (clear only the update flag, pushed Dec 12) and 0181 (suspend with the wake alarm already due, 4053, pushed Dec 13); plus 0186 (update interrupt only in the alarm minute, 4059, added Dec 15) |
| [115](https://github.com/cixtech/cix-linux-main/pull/115) | Screen dark after deep suspend (4042-4045) |
| [118](https://github.com/cixtech/cix-linux-main/pull/118) | Five small CIX driver fixes (4047-4051): the DP link check with no stream on (0162), the USB3 PHY reference clock check (0171), the PDC probe calling init code (0172, corrected), the Type-C role change clock lookups (0174) and an unsupported audio sample rate (0159) |
| [119](https://github.com/cixtech/cix-linux-main/pull/119) | Unset values on three `pci-sky1` error paths (0158, as 4052) |

Closed: [104](https://github.com/cixtech/cix-linux-main/pull/104), fixed regulators under ACPI rejected on 7.3.6 (NVMe
missing). The fix stays in my kernel as 0106.

### Issues and requests

- [108](https://github.com/cixtech/cix-linux-main/issues/108): SCMI perf device dropped under ACPI on Linux 7.4 (NPU
  and GPU lose frequency scaling).
- [110](https://github.com/cixtech/cix-linux-main/issues/110): my review findings on patches-6.18 (PCIe, pinctrl,
  regulator, USB, RTC, DMA, panthor, ACPI thermal, cpuinfo) from the Armbian sync.
- [111](https://github.com/cixtech/cix-linux-main/issues/111): asked CIX to fold in five of my fixes already merged in
  Armbian (HDA DMA pool, GPU coherency, AER storms, NVMe hand-off, USB reboot panic). Jianfeng Liu replied Dec 9 that
  he will look into them, and on Dec 14 that he plans to merge the GPU coherency and USB reboot panic fixes. He asked
  for retests of the HDA pool and AER items on the open firmware; my board's SPI flash is soldered, so I can't run
  other firmware. I replied offering to help fix these in the official firmware (for example, reporting the HDA
  RSVL ranges as reserved in the UEFI memory map) and a kernel patch that uses RSVL only when the firmware really
  reserves it. My follow-up the same day gave my device-tree boot result and noted that the MS-R1 firmware source
  has the same RSVL HDA range and does not reserve it in the UEFI memory map either.
- [81](https://github.com/cixtech/cix-linux-main/issues/81) (not my issue): on Dec 31 I
  [offered](https://github.com/cixtech/cix-linux-main/issues/81#issuecomment-8255726135) the generic HDA pool fix
  (0190: use RSVL only when the firmware really reserved it) as a PR. Not sent as a PR.

### CIX firmware (cixtech/bios)

- [7](https://github.com/cixtech/bios/issues/7): memory corruption under all-core load on the old firmware (fixed in
  firmware 20261118).
- [9](https://github.com/cixtech/bios/issues/9): "Restore AC Power Loss = Power On" is saved but does nothing.
- [10](https://github.com/cixtech/bios/issues/10): ACPI table problems seen from Linux on firmware 11/18/2026.

## 3. Mainline Linux

- **Applied:** `watchdog: sbsa_gwdt`: restore the watchdog offset on resume (Guenter Roeck, watchdog-next, Dec 8).
  [lore](https://lore.kernel.org/r/20261208-sbsa-wor2-v1-1-d286d54fadd6@gmail.com)
- **Applied:** `hwmon: scmi`: keep sensors when the firmware has no SENSOR_CONFIG_SET (patch 2/2, Guenter Roeck,
  hwmon, Dec 8), and queued for 7.3-stable on Dec 15. Patch 1/2 v2 has Cristian Marussi's Reviewed-by and waits for Sudeep Holla.
  [lore](https://lore.kernel.org/r/20261209-scmi-cfg-v2-v2-1-f753098854c3@gmail.com)
- **Credited:** I reported the SIS_UTIL wake-up scan regression on big.LITTLE; Chen Yu's fix (tip sched/urgent
  c8d7d8951baa) carries my Reported-by, and I sent a Tested-by on Usama Arif's follow-up RFC (Dec 10).

## 4. Sky1-Linux (Sky1-Linux/linux-sky1), all open

- PR [47](https://github.com/Sky1-Linux/linux-sky1/pull/47) AER storms (v3 on Dec 12 adds 0156, no spurious AER
  warnings at resume), [49](https://github.com/Sky1-Linux/linux-sky1/pull/49)
  NVMe hand-off, [50](https://github.com/Sky1-Linux/linux-sky1/pull/50) probe-thread error,
  [51](https://github.com/Sky1-Linux/linux-sky1/pull/51) display oops (unset CRTC in plane check).
- Posted Dec 12: PR [52](https://github.com/Sky1-Linux/linux-sky1/pull/52) GPU devfreq reports the OPP in use (0161),
  [53](https://github.com/Sky1-Linux/linux-sky1/pull/53) no DP link check with no stream on (0162),
  [54](https://github.com/Sky1-Linux/linux-sky1/pull/54) no kernel addresses in the `pci-sky1` log (0155),
  [55](https://github.com/Sky1-Linux/linux-sky1/pull/55) no unset values on `pci-sky1` error paths (0158),
  [56](https://github.com/Sky1-Linux/linux-sky1/pull/56) watchdog restart enable-bit test (0173). In Sky1-Linux's LTS
  series they are patch files 0155-0159.
- Posted Dec 26: PR [57](https://github.com/Sky1-Linux/linux-sky1/pull/57) NPU and video codec kept off the GPU's
  clock domain under ACPI (0244).
- Issue [48](https://github.com/Sky1-Linux/linux-sky1/issues/48): r8125 loses both NICs after a warm reboot; r8169 works.
- Issue [58](https://github.com/Sky1-Linux/linux-sky1/issues/58), posted Dec 28 with the patch: a USB 3 stick in the
  USB-C port runs at 480 Mb/s with the plug reversed under ACPI, because the plug direction bit is never written
  (0241).
- NPU: cixtech/cix_opensource__npu_driver issue 2 + PR 3 (buffer free fails with libaipudrv 4.1.0);
  Arm-China/Compass_NPU_Driver issue 5 (same bug, user side).

## 5. My fixes not sent upstream (yet)

All in [patches/7.3](../patches/7.3) and in my releases. Some are not worth sending (Armbian or CIX already handle
it another way, or it only matters to my build).

| Area | Patches | What they fix |
|---|---|---|
| Kernel 7 port | 0044, 0091, 0092 | Sky1 drivers on the 7.x kernel and 7.3 DRM APIs |
| PCIe / NVMe | 0097, 0098, 0100, 0101, 0103, 0115 | NVMe host-memory and shutdown logging, link tracing, a use-after-free |
| IOMMU / DMA | 0116, 0117, 0118, 0119, 0247 | SMMU quirk gating, suspend/resume and event recovery; DMA-350 resume; a false reserved-memory warning on device-tree boots |
| USB | 0061, 0063, 0176 | Controller roles at probe, resume locking, waiting for the wrapper and USB3 PHY under ACPI |
| Display / audio | 0096, 0105, 0125-0130, 0133, 0154, 0178, 0180, 0184 | Cold-plug, hotplug and HDMI audio fixes, pad restore at resume, HDA clocks after a failed probe, display controller teardown, display lock order under lockdep |
| Power / thermal / clocks | 0048, 0122, 0131, 0132, 0135, 0179 | CPPC request skipping (`0048`, based on Entrpi's Sky1 patch), thermal binding, backlight, clocks under ACPI, PWM state at resume |
| Platform | 0058, 0060, 0120, 0121, 0123, 0124, 0148, 0177 | r8125 polling, I2C ACPI devices, rpmsg, kexec signature default, RTC IRQ handling, GPU resume, quieter logs, DSP teardown |
| NPU | 0046, 0056, 0134 | NPU driver update to CIX 6.2.0, IRQ flags, device limited to the render group |

The [HISTORY.md](../HISTORY.md) open items say which upstream item each repo patch is waiting on, and
[UPSTREAM-LEDGER.md](UPSTREAM-LEDGER.md) gives every carried patch its upstream state and drop condition.
