# History

A running record of every patch, change, release and finding in this project, oldest first. It is updated with
every change (see [CONTRIBUTING.md](CONTRIBUTING.md)). Commit hashes refer to this repository; "Sky1 patches" means
[Sky1-Linux/linux-sky1](https://github.com/Sky1-Linux/linux-sky1) at commit `57e018a`.

Kernel lines:

| Line | Kernel | Where | State |
|---|---|---|---|
| 6.18.14 | kernel.org 6.18.14 + Sky1 patches (139) | `main` until PR #1 | released as **v2026.11.19**, superseded |
| 6.18 LTS | kernel.org 6.18.64 + Sky1 patches, 5 rebased, 6 post patches | `main`, `KERNEL_TRACK=6.18` (the default until 2026-11-24) | released as v2026.11.19.1, then v2026.11.22.1 with the NPU driver, then **v2026.11.23** with .deb packages (the LTS alternative) |
| Kernel 7 | kernel.org 7.3.5 + my forward port of Sky1 patches-next (56 patches) | `main`, `KERNEL_TRACK=7` (merged 2026-11-22, **the default since 2026-11-24**; developed on branch `kernel-7`) | released as v2026.11.22 (pre-release), then **v2026.11.24** (the default, with the NPU driver and .deb packages) |

## Quick index of findings

| Finding | Detail |
|---|---|
| Shipped V0.8 firmware is unstable at 6400 MT/s | [2026-11-18](#2026-11-18-memory-stability-and-firmware) |
| Sky1 patches power the GPU in ACPI mode; DT route not needed | [2026-11-18](#2026-11-18-gpu-works-in-acpi-mode) |
| Silent resets were a PCIe AER interrupt storm, not RAM | [2026-11-19](#2026-11-19-silent-resets-the-aer-storm) |
| Load tests at 6000 and 6400 MT/s pass with the AER fixes | [2026-11-19](#2026-11-19-load-tests-with-the-aer-fixes) |
| No RTC battery: every power loss resets firmware settings | [2026-11-19](#2026-11-19-no-rtc-battery) |
| NICs lost after a warm reboot need a ~30 s power cut | [2026-11-19](#2026-11-19-nic-link-training-after-warm-reboots) |
| Software GPIO power switch for the NICs is a dead end | [2026-11-19](#2026-11-19-nic-link-training-after-warm-reboots) |
| Kernel 7 warm reboot hangs at the watchdog | [2026-11-19](#2026-11-19-kernel-7-track-735) |
| Kernel 7 AER storm: an unacked LTSSM-transition bit; CPU gap is thread placement | [2026-11-21](#2026-11-21-kernel-7-aer-fix-cpu-placement-warm-reboots-into-armbian) |
| Kernel 7 CPU gap: wakeup scan cut short by SIS_UTIL; fixed by `0055` | [2026-11-22](#2026-11-22-kernel-7-cpu-gap-fixed) |
| `0055` stop-gap replaced by Chen Yu's upstream SIS_UTIL fix (board check passed) | [2026-11-30](#2026-11-30-0055-replaced-by-the-upstream-sis_util-fix) |
| Kernel 7.3.5 merged as an optional track; v2026.11.22 pre-release | [2026-11-22](#2026-11-22-kernel-7-merged-into-main-as-an-optional-track-release-v20261122) |
| Smart-plug workaround for lost NICs merged (needs RTC battery) | [2026-11-21](#2026-11-21-smart-plug-workaround-for-lost-nics-merged) |
| Board draws ~17 W idle and 30-36 W under load at the wall | [2026-11-20](#2026-11-20-power-draw) |
| Build-load crashes at 6000 MT/s track NVMe controller heat; an 8 h full-build run passes with a fan on the SSD | [2026-11-21](#2026-11-21-stability-at-6000-mts-nvme-heat) |
| NPU works on an open stack (CIX driver 6.2.0, libaipudrv 4.1.0); no firmware needed | [2026-11-22](#2026-11-22-npu-phase-started-driver-updated-to-cix-620) |
| Fuzzy patching misplaced an arm_scmi hunk into a NULL dereference | [2026-11-19](#2026-11-19-kernel-61864-lts) |
| Full-load crash: not memory rate, PSU, heat, HDA or deep idle | [2026-11-26](#2026-11-26-crash-tests-no-ddr-ecc-reports-not-the-hda-driver-not-deep-idle-not-the-memory-rate) |
| Full-load crash: Armbian's stock kernel fails too; missing CPU errata aren't the cause | [2026-11-27](#2026-11-27-rma-evidence-stock-kernel-fails-too-missing-cpu-errata-arent-the-cause) |
| Full-load crash needs the big A720 pairs above 2.4 GHz; workaround caps only those | [2026-11-27](#2026-11-27-crash-workaround-narrowed-to-the-big-a720-cores) |
| Full-load crash comes from cpu10-11 alone; workaround now caps only that pair at 2.4 GHz | [2026-11-28](#2026-11-28-crash-workaround-cpu10-11-alone-at-24-ghz) |
| Public evidence page for a return claim on the cpu10-11 fault | [2026-11-28](#2026-11-28-evidence-page-for-the-cpu10-11-fault) |
| Power supply notes: the 65 W supply was used only in the A-B-A check | [2026-11-28](#2026-11-28-power-supply-used-in-the-crash-tests) |
| RTC battery fitted and holds time; "Restore AC Power Loss" has no effect | [2026-11-28](#2026-11-28-rtc-battery-fitted-restore-ac-power-loss-has-no-effect) |
| Firmware 20261118 passes the full-load reproducer (28 of 28, both kernels); now the recommended firmware | [2026-11-29](#2026-11-29-docs-firmware-20261118-recommended-fixes-on-main-listed) |
| A "kernel 7" release build silently built 6.18; builds now need the track named and assets are verified | [2026-11-29](#2026-11-29-build-guardrails-a-wrong-track-wrong-version-or-wrong-commit-kernel-cant-be-built-or-published) |
| A failed test boot (no `clk_ignore_unused`) leads to a checklist script before every build and boot | [2026-12-03](#2026-12-03-a-checklist-before-every-kernel-build-and-boot-preflight-bootsh-preflight-buildsh) |
| Missed kernel reports (wrapped log, uncounted categories) lead to a result checker with serial first and a self-test | [2026-12-13](#2026-12-13-test-result-checks-that-cannot-miss-a-report-scriptskcheckpy) |

---

## 2026-11-15: first plan, vendor image

- `1ea430d` Headless GPU/NPU image build script (`build-opi6-server.sh`) and notes: an Orange Pi vendor image with the
  CIX vendor kernel, built with `orangepi-build`.
- `2d4c1cc` Keep LF line endings so the build script runs on Linux.

**Finding (2026-11-16):** the vendor image did not boot. The plan was abandoned, and the CIX/Canonical vendor kernel
and the closed Mali stack (`cix-gpu-kmd` + `libmali`) were ruled out (closed userspace, no Vulkan). NCZ-OS (and its
older "Magnetar" installer) was ruled out too: RC kernel, Orange Pi 6 untested, vendor GPU stack, telnet/root logins
on by default.

New route: stock **Armbian generic UEFI arm64** (Ubuntu 26.04 userspace) on the NVMe, plus a separately built
kernel.org kernel with the Sky1 patches, installed beside Armbian's own kernel.

## 2026-11-17: mainline panthor, install tooling, boot logging

- `42f2e82` Switch to the mainline **panthor** GPU driver (first via a device-tree boot); non-Plus device tree
  `dts/sky1-orangepi-6.dts`.
- `7a396a7` Install: a real one-shot test boot, the exact kernel release, loud verification (`install.sh verify`).
- `fc8711f` Boot logging that works without a monitor: an initramfs logger writes the kernel log to a raw disk area
  before root is mounted (`install.sh bootlog`).
- `8b5fbb1` Drop stray bytecode; ignore `__pycache__`.
- `3f5347f` netconsole self-test sends at KERN_ERR so a quiet console log level still passes; avoid pipefail SIGPIPE.
- `baaa947` GRUB test entry saves `sky1_picked`, so the boot log shows whether GRUB booted it.
- `d22ef01` GRUB test entry records `sky1_stage` after each step, so a silent fallback shows where it failed.
- `cbae967` `SCREEN=1`: earlycon on the EFI framebuffer and `panic=0`, so an early crash stays on screen.

## 2026-11-18: GPU works in ACPI mode

Debug serial console set up on the 2x2 `DEBUG` header (UART2, 3.3 V, 115200 8N1).

- `12d9389` `SERIAL=1`: earlycon from SPCR/stdout-path, `efi=debug` and `panic=0` for serial-logged test boots.
- `d527352` `SERIAL=1`: explicit `earlycon=pl011,mmio32,0x040d0000`, since the firmware has no SPCR table.
- `9bd1e77` Boot logger: klibc `dd` rejects `conv=fsync`, so flush explicitly; verify runs the logger with the
  initrd's own tools; `SERIAL=1` makes ttyAMA2 the console.
- `85bb459` Build the initramfs with a clean environment: the toolchain's `LD_LIBRARY_PATH` packed libcrypto from the
  build tree, so modprobe/udevd failed and init exited. Verify that initrd programs run inside the initrd.
- `615d271` Pin the NIC MACs for r8125 under sky1: in ACPI mode the vendor driver can't read them and picks random
  ones. `.link` files match `Driver=r8125` + PCI path, and are inert under Armbian's r8169. `stage` must run from
  Armbian.
- `0a140f5` `gpu-test.sh`: no installs, timeouts, `glmark2-es2-drm` and headless `vkmark`, results to
  `/var/log/sky1-gpu-test.txt`.
- `a78c5d2` STATUS: GPU results.
- `f2c5e9d` sky1 is the **default boot** (`install.sh default` / `undefault`) with automatic fallback to Armbian:
  GRUB sets `sky1_pending`, `sky1-boot-report` clears it once userspace is up; if it is still set at the next boot,
  GRUB boots Armbian and sets `sky1_failed`. Both paths tested on the board.

**Finding:** with the Sky1 patches, the GPU is powered through SCMI in **ACPI mode**, so the earlier belief that
`acpi=off` + a device tree was required (as documented for the Plus) does not hold here. The DT route stays as an
optional test boot (`install.sh arm dt`).

**Result (6.18.14):** panthor 1.5.0, Mali-G720 MC10, CSF firmware v3.13, Ubuntu Mesa 26.0.8 (panvk Vulkan 1.4,
Panfrost GLES 3.1). glmark2-es2-drm 1591, vkmark 3460 (llvmpipe 741). vkpeak FP32 ~1.2 TFLOPS, FP16 2.1, INT8 4.86 TOPS.

### 2026-11-18: memory stability and firmware

**Finding:** the shipped firmware (OPI6BiosV0.8, 2026-04-27) was unstable at its default 6400 MT/s: 1227 corrected +
1 uncorrectable DDR ECC errors in 3 minutes of stress on stock Armbian, plus resets under load. The official
**2026-10-19 firmware** (`opi6_bios_image_20261019`, `bios_v1.0.bin`, flashed with FlashUpdate.efi) fixes it:
0 ECC errors at 5500, 6000 (its new Auto) and 6400, including a 4 h combined CPU+RAM+GPU soak at 6400.
Benchmarks are the same at every rate (llama.cpp CPU Qwen2.5-1.5B Q4 124/36.6 tok/s, 7B 33.7/8.75).
llama.cpp on panvk is slow (~1.7 tok/s) and prompt processing fails with `ErrorOutOfDeviceMemory`, so LLMs use the CPU.

## 2026-11-19: one-command install and release v2026.11.19

- `91fd57f` Benchmark and memory-soak scripts; firmware A/B report (`bench/MEMORY-AB-REPORT.md`).
- `5137910` `setup.sh`: one-command install (from source or `--prebuilt`); `package-release.sh`; INSTALL.md; README
  rewritten for the ACPI route.
- `7b922b3` `setup.sh check`: avoid pipefail/SIGPIPE false failures.
- **Release v2026.11.19** (tag on this commit): open GPU kernel 6.18.14-sky1, published 2026-11-19.
- Repository made public; its history was rewritten to remove private network details. Commit hashes in this file
  are the current ones (after this rewrite and the authorship rewrite below). The v2026.11.19 BUILDINFO records
  `8ec21bb` for `5137910`.

## 2026-11-19: kernel 6.18.64 LTS

Branch `lts-6.18`, merged to `main` as PR #1 (`c3300f0`).

- `95dc04d` `kernel.conf`: one file sets the kernel version and Sky1 track (6.18.64) for every script.
- `4b99163` Refreshed patches for 6.18.64 and **strict patching** (no fuzz; `ALLOW_FUZZ=1` only for experiments).
  134 of 139 Sky1 patches apply unchanged. Five are rebased with a 3-way merge in `patches/6.18.64/` and replace the
  upstream file of the same name:
  - `0011` irqchip/iommu/perf: Add CIX Sky1 support (merged without conflicts)
  - `0056` ASoC/ALSA: CIX Sky1 audio fixes (alc269 conflict resolved by hand)
  - `0065` treewide: ACPI device IDs for Sky1 peripherals (macb include conflict resolved by hand)
  - `0074` firmware: arm_scmi ACPI boot support (conflict resolved by hand)
  - `0118` iommu/arm-smmu-v3: ACPI boot-active bypass STEs (merged without conflicts)
- `1586344` `post/0001` irqchip/sky1-pdc, PCI: sky1: use the `struct syscore` API that 6.18.64 backported
  (`register_syscore`, callbacks take `void *data`). Without it the build fails.
- `7cf2771` `kernel.conf`: document `patches/$KV/post`.
- `2d76555` Keep older sky1 module trees until the new kernel passes `setup.sh check` (`install.sh prune`).
  Board test at this commit passed (native gcc 15.2): NVMe, all 3 PCIe links, both RTL8125 NICs, panthor/panvk/Panfrost;
  vkpeak FP32 1205 GFLOPS, vkmark 3544.
- `cef182e` `post/0002` net: r8125: don't report work from the "other" MSI-X vector at netpoll's budget of 0
  (removes the netconsole "exceeded budget in poll" warning at boot).
- `7212a09` `setup.sh --prebuilt` defaults to release v2026.11.19.1.
- `a7d845a` `post/0003` PCI: sky1: stop AER interrupt storms (port of kernel-7 `0045`).
- `323a39d` `post/0004` PCI: sky1: clear latched local errors on AER interrupts (port of kernel-7 `0049`).
- `45ff162` `sync` to disk after build and stage.
- `c9644cf` STATUS: load tests pass with the AER fixes; INSTALL: RTC battery note.
- **Release v2026.11.19.1** (tag on `323a39d`): Linux 6.18.64 LTS, 1,530 modules, published 2026-11-19. Replaces
  v2026.11.19.

**Finding:** fuzzy patching (`patch -F3`) silently put a `0074` arm_scmi ACPI hunk in the wrong place, where it would
dereference NULL at boot. That is why patching is strict.

### 2026-11-19: silent resets, the AER storm

**Finding:** two silent resets under `-j6` build load on 6.18.64 (at 6400 MT/s), with nothing on the serial console.
A later boot showed the cause: right after "waiting PHY is ready! retries = 1", the NVMe root port (`sky1-pcie.2`)
fired AER interrupts nonstop, about 62,000 log lines in 13 minutes, while every AER status register read zero. The
Sky1 driver masks a group of local link/PHY errors from their own interrupt, but they still latch, and only that
interrupt's handler cleared them. **The resets were caused by the AER storm, not by RAM.** The same storm hung the
first kernel-7 boot, and the fixes (`0045`, `0049` there; `post/0003`, `post/0004` here) come from that work.

**Finding:** a reset two minutes after a build left every `.ko` zero-length (ext4 delayed allocation). `install.sh
verify` caught it; build and stage now `sync` (`45ff162`).

### 2026-11-19: load tests with the AER fixes

**Finding:** with `323a39d`, 1 h of combined load (kernel build at `-j6`, then `stress-ng --vm 6 --cpu 6`) at
**6000 MT/s** and at **6400 MT/s**: 0 resets, 0 DDR ECC errors, no AER storm, peak 70 °C. RAM speed was not the cause.

### 2026-11-19: no RTC battery

**Finding:** the board ships without an RTC battery (BIOS manual §3.4), so every AC power loss resets the firmware
settings: memory speed goes back to Auto (6000) and "power on after power loss" goes back to off, so the board stays
off after a power cut. Fix: fit a **CR2032** holder on the 2-pin 1.0 mm **JRTC1** connector. Until then, 6400 MT/s
must be set again at the keyboard after each power loss, and unattended recovery by power cycling is not possible.

### 2026-11-19: NIC link training after warm reboots

**Finding:** the firmware sometimes fails PCIe link training for the two RTL8125 NICs after a warm reset (serial log
over 40 boots: 5 failures, both ports in Polling.Compliance, each right after a sky1 session; seen on both firmware
versions). Then there is no network at all, even on Armbian. The fix is a **~30 s power cut**.

**Finding (dead end):** the NIC 3.3 V rails are switched by GPIO038/039. Switching them from software through
`/dev/mem` under Armbian **froze the board** three times. `scripts/nic-power.sh` is kept as an experimental probe,
gated behind `NIC_POWER_EXPERIMENTAL=1`.

Workaround on an unmerged work branch: a smart-plug power cycle. `tools/plug-watch.ps1`
watches the serial log for "Link Up Fail" and runs `tools/plug-powercycle.sh` (at most 3 cycles an hour), which turns
the plug off and on through the Home Assistant REST API, with retries and a loud failure. No scripts or automations
live in Home Assistant itself. Credentials stay in a local config outside the repo.

## 2026-11-19: kernel 7 track (7.3.5)

Branch `kernel-7` (given that name on 2026-11-21), **experimental**, built from source only (no release). Details:
`docs/KERNEL-7.md` on that branch.

- `193c5c5` Linux 7.3.5 with a forward port of the Sky1 patches. Sky1-Linux has no 7.x set: its `patches-next`
  (43 patches, applies cleanly to v7.0-rc1) was cherry-picked onto v7.3.5; 26 picked cleanly and 17 had conflicts
  resolved by hand (all listed in `docs/KERNEL-7.md`; Panthor was a hand port). Exported as `patches/7.3/0001`-`0043`, with my
  `0044` for 7.x API changes (`pm_runtime_put()` returns void, xHCI latency masks, `strncpy`, part of the
  `drm_atomic_state` rename). The CIX display drivers (`DRM_CIX`) don't build on 7.x and are disabled.
- `e736ada` `0045` PCI: sky1: stop AER interrupt storms (returns IRQ_NONE for spurious interrupts, disables the line
  after 64 in a row, rate-limits AER logging). Fixed the hang on the first 7.3.5 boot; passed a board retest.
- `e3b74d8` `0046` misc: armchina-npu: drop IRQF_ONESHOT from a non-threaded IRQ (warning); `0047` hwmon: scmi:
  enable sensors by id and keep thermal zones; `0048` cpufreq: cppc: skip redundant perf requests (restores a Sky1
  behavior dropped in the port); `bench/cpu-diag.sh` for the CPU regression.
- `eb703c3` `0049` PCI: sky1: clear latched local errors on AER interrupts.
- `e3f4f9c` `sync` to disk after build and stage (same as `45ff162` on main).

**Findings:**
- 7.3.5 boots in ACPI mode with the GPU at parity, but CPU throughput is ~12-20% lower than 6.18: the scheduler
  places work on the little cores. Pinning recovers it.
- **A warm reboot from 7.3.5 hangs** after "watchdog0: watchdog did not stop!". 6.18.x reboots fine. Open.

## 2026-11-19: authorship cleanup

- History rewritten on every branch and tag so that each commit is authored and committed by jbuck2005, with no
  `Co-Authored-By` or other attribution trailers (they had listed a second contributor on GitHub). File contents are
  unchanged; only commit metadata and hashes changed. Tags `v2026.11.19` and `v2026.11.19.1` were moved to the
  rewritten commits, and the release assets are unchanged. The v2026.11.19.1 BUILDINFO records `f0c8401` for
  `323a39d`.
- CONTRIBUTING.md: commits carry no attribution trailers.

## 2026-11-20: power draw

- `tools/plug-power.py`: read-only power report from a smart plug's power sensor in Home Assistant (min, mean and max
  watts, and Wh, over a time window, or raw samples as CSV). It reads the sensor's history through the HA REST API,
  never switches the plug, and never prints the URL or token. Setup is a small JSON config (see the script header).

**Finding:** wall power (including the power supply), from the plug's once-a-minute readings: off ~1 W, idle ~17 W,
kernel build ~35 W, kernel 7 load test 30-36 W, hung after an ECC error ~23 W.

## 2026-11-20: README brought up to date

- README rewritten as the project's landing page: a quick-start install path (firmware, Armbian, `setup.sh
  --prebuilt`), firmware and BIOS (`opi6_bios_image_20261019`, the Memory Data Rate path, 6000 and 6400 tested on
  6.18.64, Save & Exit), the missing RTC battery (JRTC1 2-pin 1.0 mm, no holder, non-charging: CR2032 on an SH1.0
  lead), hardware notes (r8125, the NVMe AER storm fix, power draw), results, known issues (NIC loss after a warm
  reboot, kernel 7 experimental), the debug serial console, and the roadmap (NPU next).
- INSTALL.md: the RTC battery note matches (no holder, non-charging, SH1.0 lead), and settings are saved with Save & Exit.

## 2026-11-21: random NIC MACs survive a warm reset

**Finding:** on one kernel 7 boot r8125 read an all-zero MAC, picked random ones, and the `.link` pins did not
apply. The random MAC then stayed in the NICs over the warm reset, so Armbian's r8169 read it as the NIC's own
address. `install.sh stage` builds the pins from what r8169 reads, so a stage run then would have pinned the random
address. A full power-off (~30 s) makes the NICs reload their factory addresses.

**Cause:** the pins never matched under sky1. There the NICs sit behind platform host bridges, so udev's ID_PATH
is `platform-sky1-pcie.3.auto-pci-0000:61:00.0`, not `pci-0000:61:00.0`, and 99-default.link applied instead
(hashed, locally administered MACs). Earlier boots only looked right because the NICs still held the real
address from the previous Armbian boot.

- `install.sh stage` refuses to pin a locally administered (random) MAC and says to power the board off for 30 s and
  stage again, and the pins match `Path=*pci-<address>` so they apply under sky1. Same change on the kernel 7 branch (`55f2f7b`).

## 2026-11-21: kernel 7 AER fix, CPU placement, warm reboots into Armbian

Branch `kernel-7`; details in `docs/KERNEL-7.md` there.

- `2b00a9e` `0050` (debug) markers in the arm64 restart and PSCI reset paths, with a warm-reboot test plan. Reboot
  test A then passed on 7.3.5 (`77c5308`), so the watchdog hang did not come back.
- `5f42bf0` `0051` (debug) dumps the PCIe AER and local error registers when an AER line is cut off; `f6a7895` `0052`
  re-enables a cut-off AER line after 2 s, up to 5 times.
- `59181e1` `0053` PCI: sky1: ack the LTSSM-transition indication (local error bit 31) that held the `aer_nf` line
  asserted. This was the AER storm's cause. Quiet boots since, not yet seen on a boot that would have stormed.
- `5306e16` `bench/thermal-log.sh`; `4b5e8fe`, `f355515`, `46ff62c` `bench/cpu-diag.sh` gains EAS-off and pinned
  variants, sched-domain and cache dumps, and per-thread CPU sampling; `628a0b1` `bench/sched-ab.sh`;
  `2cb8915`, `1c5a8b7` `bench/util-probe.sh`.
- `95fc193` `0054` sched/topology: restore the 6.18 rule that clears `SD_PREFER_SIBLING` on the child of an
  asymmetric-capacity domain. Flags now match 6.18.64, but the CPU gap is unchanged.
- `55f2f7b`, `b8f6ea8` the MAC guard and `Path=*` glob pins, as on `main`.

**Findings:**
- CPU, llama.cpp 1.5B Q4, 8 threads, 6000 MT/s: 6.18.64 123.5/36.5 tok/s (pp512/tg128), 7.3.5 109.8/30.1, 7.3.5
  pinned to the big cores 121/34.6. 1-4 threads sit on a little core while a big core idles. Ruled out: EAS, LLC
  balancing, the governor, memory bandwidth, the newidle features, misfit accounting, the domain flags, and frequency
  invariance (per-thread util and runtime match on both kernels). It shows only with prompt processing in the run,
  so wake placement is next. Workaround: `taskset -c 0,1,6-11`.
- Every warm reboot from a sky1 kernel into Armbian that night (9 of 9) failed NIC link training; SysRq over serial
  recovered each. Armbian into sky1 always trained. Suspect: the sky1 PCIe syscore shutdown hook.
- Silent hangs under build load happen on several kernels, including Armbian 6.18.45 at 6000 MT/s. Cause unknown.

## 2026-11-21: smart-plug workaround for lost NICs merged

The NIC power work from 2026-11-19 is now on `main`, squashed from its working branch.

**Changes:**
- `tools/plug-watch.ps1` watches the serial log on the PC and power-cycles the board through a local smart plug
  when the firmware reports `Link Up Fail` (at most 3 times an hour; `-Once` for a manual cycle). It drives a
  Shelly, a Tasmota plug or Home Assistant directly, or runs `tools/plug-powercycle.sh` on another host over ssh.
- `tools/plug-powercycle.sh` does one cycle from Linux (Home Assistant `switch.turn_off`, wait, `switch.turn_on`
  with retries and a loud failure; or Shelly/Tasmota). The HA token can sit in its own chmod 600 file, or be read
  as one variable from an env file (parsed, not sourced).
- Plug address, entity and token live in a config file outside the repo: `opi6-plug.json` next to the serial log
  (PowerShell) or `~/.config/opi6-plug.json` (Linux). No addresses or tokens are committed.
- `scripts/nic-power.sh` and `systemd/opi6-nic-recover.service` (software power cycle of the NIC rails through
  GPIO038/039) are included but **experimental and gated**: writing the GPIO block from Armbian froze the board twice.
- INSTALL.md and STATUS.md describe the workaround and that it needs an RTC battery: without one a power cut resets
  the firmware settings and the board stays off after the plug comes back on.

## 2026-11-21: keep PERST# released on a warm reboot (6.18.64)

- `post/0005` PCI: sky1: on a reboot, the syscore shutdown hook now only disables the controller interrupts and no
  longer asserts PERST# or cuts endpoint power. The PERST# GPIOs sit in the always-on domain, so the old hook left
  both RTL8125 ports in reset across the warm reset and the firmware's link training failed (LTSSM `0x40C80`).
  Power-off is unchanged. Boot option `sky1_pcie_reboot_perst=1` restores the old reboot behaviour for A/B tests.
  Board result: the first warm reboot from sky1 into Armbian still failed on both ports, so PERST# alone is not
  the cause.

## 2026-11-21: next warm-reboot suspects (6.18.64)

- `post/0006` net: r8125: boot option `r8125.reboot_shutdown=0` skips the NIC driver's shutdown hook on a reboot.
  Default unchanged. Tests whether the state the driver leaves in the NIC (which keeps power) breaks the firmware.
- `post/0007` PCI: sky1: (debug) logs the refclk strap register before and after the driver writes it at probe.
  The driver sets external-refclk, termination and divider bits there; if they survive a warm reset, the firmware
  trains with the wrong clock setup, which would fit a link stuck in Polling. Read-only.
- Board results: a SysRq reboot straight from sky1 (no shutdown hooks) also fails, so `0006` is moot; `pcie_aspm=off
  r8125.aspm=0` fails; undoing every NIC config difference from Armbian (I/O enable, LTR, MRRS, AER status) fails.
  The refclk strap reads the same before and after the driver's write, so it is not the cause either. A sky1 boot
  whose NIC links never came up reboots into Armbian fine, which points at state the controller init leaves behind.
- `post/0008` PCI: sky1: (debug) dumps the RCSU strap and status words at probe and before a reboot, to find it.
  Result: the strap words before a reboot match the firmware's; only status words differ (link state). So the
  state is in the controller or PHY, not the RCSU straps.
- `post/0009` PCI: sky1: on a reboot, takes the x2/x1 ports (the NICs) down like the suspend path does (PME_Turn_Off,
  link disable, PERST#, PHY off, clocks off, endpoint power off). `sky1_pcie_reboot_reset=0` turns it off, `=2`
  applies it to all ports. Board result: FAILED at 1 and 2 (clean teardown, training still failed). Dropped.
- A sky1 boot with r8125 kept from loading (`initcall_blacklist=rtl8125_init_module`) reboots into Armbian fine,
  also with SysRq-b. So the bad state is something the r8125 driver leaves in the NIC chip, which keeps power
  through a warm reset. (Every boot after a failed training also trains, which had made the controller look guilty.)
- `post/0010` net: r8125: saves each EPHY (the chip's PCIe PHY) register before the driver first writes it and
  writes back any changed ones on a reboot, logging each. `r8125.reboot_ephy_restore=0` skips it. Board result:
  FAILED, and no EPHY register had changed. The NICs are RTL8125B (rev 05, XID 641).
- With r8125 loaded but the NICs never opened (network services masked), the reboot still failed, so the state is
  set at probe (hardware init, MCU code), not at open. `post/0011` (`r8125.no_mcu=` to skip the MCU code) was built
  for a bisect but not run, once the r8169 test passed.

## 2026-11-21: mainline r8169 for the NICs; warm reboots fixed

- The sky1 kernel now uses mainline `r8169` (+ `REALTEK_PHY`, firmware `rtl_nic/rtl8125b-2.fw` from linux-firmware)
  for the RTL8125B ports instead of Realtek's `r8125`. `NIC_DRIVER=r8125 scripts/02-fetch-patch.sh` still builds
  the old way. No earlier sky1 build had used `r8169`; Armbian's kernel does.
- Board result: 5 of 5 warm reboots trained both ports (3 plain sky1 -> Armbian, 1 SysRq-b, 1 sky1 -> sky1). Real
  MACs without pins, 1 Gbit/s link, ~941 Mbit/s each way. Reports put `r8125` ahead at 2.5 Gbit/s (multi-queue);
  noted in README/INSTALL.
- `install.sh`: MAC `.link` pins only for an `r8125` build; with `r8169`, `stage` removes old pins and `verify`
  checks none are left. `verify` accepts either driver as built in.
- Branch `kernel-7`: the same `r8169` default and MAC-pin handling ported (`1000f0a`, `dd2b957`). `KERNEL-7.md` there
  had kept `r8125` on the untested assumption that `r8169` could not run in this ACPI setup. Not yet booted on 7.3.5.
- `docs/nic-r8125-vs-r8169.md`: the symptom, every test and what it ruled out, MAC behaviour under each driver,
  the r8169 results, caveats (2.5 Gbit/s, `NIC_DRIVER=r8125`) and open questions. Linked from the README.
- The debug and r8125-only experiments `post/0006`-`0010` are dropped (`0009` already was). `post/0005` stays: it
  was in the tested build and only keeps PERST# released on a reboot.

## 2026-11-21: stability at 6000 MT/s; NVMe heat

Firmware v1.0_for_opi6_linux (2026-10-19), memory at 6000 MT/s unless noted. The test SSD is a Kingston NV3
(SNV3S1000G, DRAM-less, no heatsink) in the M.2 slot, which gets no airflow on a bare board.

- Two failures at 6000 under build load, both during a **full from-scratch build** (fresh `linux-sky1` clone,
  kernel tarball unpack, ~150 patches, then `-j6`), which is the heaviest NVMe I/O I run:
  - 2026-11-20: Armbian's own 6.18.45 hung silently about 25 minutes into such a build (wall power flat at ~23 W,
    no network, no serial output).
  - 2026-11-21: sky1 6.18.64 panicked about 2 minutes into one: `Unable to handle kernel paging request` in
    `percpu_ref_get_many` <- `charge_memcg` <- a page fault in `cc1`, i.e. a corrupt pointer. The firmware reported
    no DDR ECC error.
- The NVMe's controller sensor ("Sensor 1" in `nvme smart-log`) reached **97-100 C** during builds, and about 83 C
  idle. The composite temperature stayed around 60 C (warning 75 C, critical 80 C), and the drive logged no
  thermal throttling, so the drive itself never flagged it. Tilting the board for convection made no difference.
- 5500 MT/s, no SSD cooling: the full build plus 30 minutes of `stress-ng --vm 6 --vm-bytes 60% --verify --cpu 6`
  passed.
- 6000 MT/s, no SSD cooling, `bench/stability.sh` (clean rebuilds of an unpacked tree, i.e. light I/O, alternating
  with 10-minute verified `stress-ng` rounds), Armbian's kernel: **4 hours, 7 of 7 cycles passed**.
- 6000 MT/s with a small blower fan on the SSD, `bench/stability.sh FULL=1` (the full from-scratch build pattern
  that had failed, alternating with verified `stress-ng`), Armbian's kernel: **8.4 hours, 15 of 15 builds and 14 of
  14 stress rounds passed**, no panic, oops or DDR ECC line on the serial console. The controller sensor peaked at
  52-63 C depending on fan speed (averages 48-52 C), the composite at 44 C, the board at 44 C.
- Conclusion: the failures line up with an overheating NVMe controller under heavy I/O, not with the memory rate.
  Not proven (that needs the same full-build run without the fan), but 6000 MT/s is stable here once the SSD is
  cooled. INSTALL.md now recommends a heatsink or airflow on the SSD.
- `bench/stability.sh`: the multi-hour run. It logs every step to `~/stability.log` and to the kernel log, so the
  record survives on a serial capture if the board dies.

## 2026-11-22: kernel 7 CPU gap fixed

Branch `kernel-7`. The full write-up is [docs/kernel7-cpu-scheduling.md](docs/kernel7-cpu-scheduling.md); board logs and
the step-by-step results are in `docs/KERNEL-7.md` on `kernel-7`.

**Symptom:** llama.cpp on the CPU (Qwen2.5 1.5B Q4, 8 threads) ran 109.8/30.1 tok/s (pp512/tg128) on 7.3.5, against
123.5/36.5 on 6.18.64. Pinned to the big cores, 7.3.5 reached 121.0/34.6. Thread sampling showed 1-4 of the 8 threads
on the little cores (cpu2-5, capacity 279) while big cores idled. One slow thread holds up all 8 at every barrier,
so the cost was much larger than one eighth.

**Ruled out first** (runtime toggles in `bench/cpu-diag.sh` and `bench/sched-ab.sh`, or test builds): energy-aware
scheduling, 7.x cache-aware balancing, the cpufreq governor, memory bandwidth and clocks, topology and capacities, the
newidle-balance features `NI_RATE` and `NI_RANDOM`, misfit accounting, the CLS `SD_PREFER_SIBLING` flag (`0054`, kept:
it makes the domain flags match 6.18.64, but did not change speed), and frequency invariance (`bench/util-probe.sh`:
per-thread util and runtime equal on both kernels). Token generation alone showed no misplacement, so the problem
was in the wakeup path, which prompt processing exercises far more.

**Cause:** 7.x applies the SIS_UTIL `nr_idle_scan` hint to `select_idle_capacity()`, the scan that picks an idle CPU
for a waking task when CPUs differ in capacity. With 8 of 12 CPUs busy the hint is about 6. The scan walks CPUs in
number order from the wakeup target and stops after six. The threads' util (~900) fits no CPU within the 80% margin,
so the scan returns the highest-capacity idle CPU it saw. From cpu0/1 the next CPUs are the little cpu2-5, so the
idle big cores 6-11 are never reached. The limit reaches this scan only because the firmware's PPTT makes one MC domain
both the last-level-cache domain and the asymmetric-capacity domain. 6.18 always scanned the whole domain.

- `85cdb1d` `0055` sched/fair: scan the whole asymmetric-capacity domain on wakeup (removes the limit from
  `select_idle_capacity()` only; `select_idle_cpu()` keeps it).
- `bench/sched-ab.sh` gains a `no-sis-util` variant and takes variant names as arguments; `bench/util-probe.sh` gains
  `pp` and `both` modes. These, and `bench/cpu-diag.sh`, are now also on `main`.
- README: kernel 7 known issues updated.

**Results** (6000 MT/s, NVMe fan on, pp512/tg128 tok/s):

| Kernel / setting | Result |
|---|---|
| 6.18.64 as booted | 123.5/36.5 |
| 7.3.5 before the fix, as booted | 109.04/29.49 (threads on cpu2-5 in 4 of 4 samples) |
| 7.3.5 before the fix, pinned to the big cores | 121.4/34.7 |
| 7.3.5 before the fix, SIS_UTIL off at runtime | 122.06/35.88 (1 of 3 samples, one thread on cpu5) |
| 7.3.5 + `0055` (`0abe703`), as booted | 121.67/35.70 |
| 7.3.5 + `0055`, pinned to the big cores | 121.33/35.87 |
| 7.3.5 + `0055`, nollc / noeas / perf governor | 121.28/35.70, 121.37/35.65, 124.22/36.64 |

As booted now matches pinned and is within about 2% of 6.18.64, so `taskset -c 0,1,6-11` is no longer needed. With
`0055`, one thread still often shows on cpu2/3 in a sample, at no measurable cost: short visits when every big core is
busy at the moment of a wakeup. The same build was the first 7.3.5 boot on the mainline `r8169` driver, and both NICs
came up with their real MAC addresses.

## 2026-11-22: kernel 7 merged into main as an optional track; release v2026.11.22

The kernel 7 work (branch `kernel-7`) is merged into `main`. `main` now carries **two kernel tracks**, chosen with
`KERNEL_TRACK` (see `kernel.conf`):

| Track | Kernel | Patches | Default `--prebuilt` release |
|---|---|---|---|
| `6.18` (default) | kernel.org 6.18.64 LTS | Sky1-Linux `patches/` + `patches/6.18.64/` | v2026.11.19.1 |
| `7` | kernel.org 7.3.5 | this repo's `patches/7.3/` (55 patches) | v2026.11.22 |

**Why 6.18.64 stays the default:** it has days of board time, 1 h load tests at 6000 and 6400 MT/s, and many
boots. The final 7.3.5 build has one boot. Earlier 7.3.5 builds passed a 1 h load test at 6000 MT/s
and a warm reboot test, and performance now matches 6.18.64. But the AER storm fix `0053` has not yet been seen on a
boot that would have stormed, the CIX display drivers are off on 7.x, and two debug patches are still in the series.
7.3.5 is therefore offered as an option and released as a **pre-release**, so v2026.11.19.1 stays the "Latest"
release.

Changes in the merge (the merge keeps `main`'s versions of everything both branches touched, and adds the kernel 7
pieces on top):
- `kernel.conf`: a `case` on `KERNEL_TRACK` sets `KV`, `SKY1_PATCHES`, `SKY1_CONFIG`, `SKY1_REFRESHED`,
  `LOCAL_PATCHES`, `KCONFIG_EXTRA` and `RELEASE_TAG_DEFAULT`. The 6.18 values are unchanged, so existing installs build
  and update exactly as before. Without `KERNEL_TRACK`, the track recorded by the last `setup.sh stage` in
  `$WORK/.kernel-track` is used, so `setup.sh check` and later runs stay on the installed track. An unknown track
  stops with an error.
- `scripts/lib-patch.sh`: one function for both tracks: the linux-sky1 series with refreshed and post patches (6.18),
  or this repo's `patches/7.3/` (7). Strict on both (no fuzz unless `ALLOW_FUZZ=1`).
- `scripts/02-fetch-patch.sh`: applies the track's `KCONFIG_EXTRA` (7 turns `DRM_CIX` off).
- `scripts/setup.sh`: release tag per track; the step markers of the 6.18 track keep their names, other tracks add
  their kernel version (`$WORK/.setup-7.3.5-*`), so the two tracks don't skip each other's steps; `KERNEL_TRACK` is
  passed through `sudo` to `install.sh`. Switching an installed board: boot Armbian, then
  `FORCE=1 KERNEL_TRACK=<track> scripts/setup.sh [--prebuilt]`.
- `scripts/install.sh`: `EXTRA_CMDLINE` for one-shot debug boots (never the default entry), from `kernel-7`.
- `scripts/package-release.sh`: `BUILDINFO` names the local patch set and config changes for the 7 track.
- Added from `kernel-7`: `patches/7.3/` (`0001`-`0055`), `docs/KERNEL-7.md`, `bench/thermal-log.sh`.
- README, INSTALL and STATUS: the kernel 7 option, how to install and switch, and its known issues.

**Release v2026.11.22** (pre-release): `sky1-kernel-7.3.5-sky1-v2026.11.22-arm64.tar.xz`, the matching patched source,
and `SHA256SUMS`, packaged from the board's native build of `kernel-7` at `0abe703` (identical patches to `main`'s
`patches/7.3/`), built natively with the board's Ubuntu gcc at `-j6` in 22 minutes (the exact compiler is in `BUILDINFO`).

## 2026-11-22: no host names in the repo

- `bench/ab-test.sh`, `bench/soak.sh`: they reached the board through fixed host names. They now take `BOARD` (the
  board's ssh host, default `opi6`) and an optional `JUMP` host.
- Comments in `bench/` and the default log path of `tools/netconsole-listener.py` (now `~/opi6-netconsole/`) no
  longer use the board's local name.
- The GitHub repository description now says "built on device".

## 2026-11-22: NPU phase started, driver updated to CIX 6.2.0

Research (no board changes):
- The NPU is an Arm China Zhouyi X2 (architecture v3): ACPI device `CIXH4000`, 3 cores, behind the SMMU. Both of my
  kernels already build the Sky1 series' `armchina-npu` driver, and it probes on the ACPI boot (`/dev/aipu`,
  "ZHOUYI V3 AIPU", devfreq present).
- **No firmware is needed.** None of the driver versions loads a firmware file; the compiled model graphs carry the
  NPU code. The `armbian-firmware-full` hold doesn't matter for the NPU.
- The Sky1 series' driver is an old CIX build (KMD 1.0.0). Its ioctl ABI (32 ASID bases in `struct aipu_cap`, no
  `exec_id`, no DMA-buf bind) does not match current user space. Arm China's open user-mode library
  ([Compass_NPU_Driver](https://github.com/Arm-China/Compass_NPU_Driver) `libaipudrv` 4.1.0, Apache-2.0) and CIX's
  NOE 3.1.2 both expect the CIX 6.x driver. Arm China 4.2.0 and later changed the ABI again, so 4.1.0 is the
  matching release.
- CIX's 6.2.0 driver ([cix_opensource__npu_driver](https://github.com/cixtech/cix_opensource__npu_driver), branch
  `cix_mainline_dev`, GPL-2.0) supports ACPI and is Arm China's 4.1.0 driver plus a Sky1 layer. The 4.1.0 library
  with CIX's 6.2.0 driver is shown working on Sky1 under FreeBSD by
  [JamesKane/aipu-umd](https://github.com/JamesKane/aipu-umd).
- Models: precompiled `.cix` graphs from CIX's model hub on ModelScope. The compiler (CixBuilder/Compass) is closed
  and x86-only, needed only for custom models. CIX's `libnoe` and ONNX Runtime provider are closed and optional.

Change:
- `patches/6.18.64/post/0012` and `patches/7.3/0056` (same driver on both tracks): replace the driver with CIX 6.2.0.
  `sky1/sky1.c` is CIX's file with the Sky1 series' mainline changes kept (DVFS through the OPP core instead of the
  SCMI genpd's private struct; under ACPI the `perf` domain attached by index). `v3_1` is replaced by `v3_2`
  upstream. Compile-tested by cross-building the module against both patched trees (no errors; every undefined
  symbol is exported). Not yet booted.
- `scripts/npu-umd.sh`: builds Arm China's `libaipudrv` 4.1.0 (pinned commit `f35bac0`) natively and optionally
  installs it to `/usr/local`. `-Werror` is dropped from its Makefile (newer g++ warns about hidden overloads).
  Cross-built cleanly in the cloud.
- `tools/npu-run.cpp`: `info` (driver versions, partitions, cores), `bench` (load a `.cix` or ELF graph, time N runs)
  and `classify` (one float32 input, quantized with the graph's scale and zero point, top 5).
- `tools/npu-prep.py`: image to the float32 NCHW input `classify` reads (ImageNet resize, crop, normalise).
- First board test (7.3.5, module swap, no reboot): the 6.2.0 driver probes ("AIPU KMD (v6.2.0)", 1 partition,
  1 cluster, 3 cores, 4 TECs each, custom per-ASID IOVA), `npu-run info` reports target `X2_1204MP3`, UMD 6.0.0,
  KMD 6.2.0. CIX's MobileNetV2 graph (s8 in/out): **1.89 ms mean, 529 runs/s** over 200 runs. Every buffer free
  failed at teardown ("V3: invalid PA ... for ASID 48"): `libaipudrv` 4.1.0 leaves `asid` unset in its free request
  and the custom-IOVA path trusted it. Fixed in `0012`/`0056`: the ASID slots don't overlap, so the free takes the
  ASID from the PA when the given one doesn't hold it.
- Second board test (7.3.5, fixed patch): 0 UMD errors and no driver errors; MobileNetV2 1.84 ms mean, 542 runs/s;
  3 of the 5 ImageNet validation images in the model's `test_data/` classify into one family each (snakes, birds, dogs).
  The hub has no YOLO graphs.
- Third board test, the default track: a full 6.18.64 build from `npu` (145 patches exact, `0012` added, 21 min at
  `-j6`), staged from Armbian, one-shot boot. The driver loads at boot ("AIPU KMD (v6.2.0)", 3 cores); NICs up with
  real MACs. MobileNetV2 1.58 ms mean, **631 runs/s**; the same top 5 as on 7.3.5; 0 library or driver errors.
- `scripts/setup.sh npu` (optional step on the sky1 boot): checks the driver is 6.2.0, installs `libaipudrv`, installs
  `npu-run`, prints `npu-run info`. `setup.sh check` reports the NPU driver version (warning only).
- `docs/npu.md`, and the NPU in README, INSTALL and STATUS.
- `bench/npu-bringup.sh`: test on a running sky1 kernel without a reboot: patch the driver into the existing build
  tree, build and swap only the module, build the library and `npu-run`, fetch MobileNetV2 and YOLOv8n from the
  model hub and benchmark them.

## 2026-11-22: release v2026.11.22.1 (6.18.64 with the NPU driver)

- **Release v2026.11.22.1** (the new default, replaces v2026.11.19.1 as "Latest"): `sky1-kernel-6.18.64-sky1-v2026.11.22.1-arm64.tar.xz`,
  the matching patched source and `SHA256SUMS`, packaged from the board's native build of `npu` `7a835ef`, whose
  kernel inputs (patches, `kernel.conf` track settings, fetch/patch/build scripts, DTS) are identical to `main`
  `be8067b`. That build is the one tested above: the NPU driver loads at boot, MobileNetV2 at 631 runs/s.
- Since v2026.11.19.1 the 6.18 kernel also gained mainline `r8169` for the NICs (PR #9) and `post/0005` (PERST# kept
  released on warm reboot).
- `kernel.conf`: the 6.18 track's `RELEASE_TAG_DEFAULT` is now v2026.11.22.1, so `setup.sh --prebuilt` installs it.
- The 7.3.5 pre-release v2026.11.22 is unchanged and has the old NPU driver; `setup.sh npu` refuses it. Its next build
  (with `0056`) can come with the remaining kernel 7 work (more boots, a long load run).
- README, INSTALL, STATUS and `docs/npu.md` name the release.

## 2026-11-22: kernel 7 with the NPU, first boot

- A full 7.3.5 build from `main` at `6934fdf` (`KERNEL_TRACK=7`, 56 patches exact, `0055` scheduler fix and `0056`
  NPU driver included, `CONFIG_ARMCHINA_NPU=m`, `r8169`), 22 minutes at `-j6`, staged from Armbian, one-shot boot.
- NPU: the 6.2.0 driver loads at boot ("AIPU KMD (v6.2.0)", 3 cores, `/dev/aipu`); `npu-run info` reports
  `X2_1204MP3`, UMD 6.0.0, KMD 6.2.0. MobileNetV2: 1.78 ms mean, 562 runs/s over 200 runs (6.18.64: 1.58 ms,
  631/s). The three test images give the same top 5 as on 6.18.64. 0 library errors, 0 driver errors.
- NICs: both up on `r8169` with their real MACs. The warm reboot from 6.18.64 into Armbian before staging trained
  both ports.
- AER: this boot hit the condition `0053` fixes, for the first time on the board. The NVMe root port logged
  "aer_nf: LTSSM transition indication latched (ltssm status 0xff000008, axi ctrl 0x00000000), cleared" four times
  at 5.8 s, and then nothing: no spurious-interrupt or "disabling it" lines. So `0053` acks the bit and the storm
  never starts.

## 2026-11-23: README brought up to date

- README: a "What works" table (CPU/NICs, GPU, NPU, display); the NPU in the stack summary (CIX 6.2.0 driver,
  `libaipudrv` 4.1.0, no firmware, hub models, closed compiler only for custom models); `setup.sh npu` in the quick
  start; a releases table (v2026.11.22.1 Latest and the `--prebuilt` default, v2026.11.22 pre-release with the old
  NPU driver); NVMe cooling and the NPU under hardware notes; NPU results for both kernels (631/s and 562/s); kernel 7
  known issues updated after the 2026-11-22 boot (`0053` caught the condition once, no long run yet on the build with
  `0056`); NPU model limits as a known issue; roadmap marks the NPU phase done.
- `docs/npu.md`: status line and results table mention the 7.3.5 full build from `main`.

## 2026-11-23: debug header diagrams

- `docs/images/debug-header-location.svg`: the top side of the board drawn to scale (90 x 90 mm) with every
  connector, and the 2x2 `DEBUG` header circled just below the left network jack. Positions are measured from Orange
  Pi's published board photos; the underside connectors are listed in the caption.
- `docs/images/debug-header-pinout.svg`: the header's pinout (RX and TX on the row nearest the jack, GND on the far
  row) and the wiring to a 3.3 V USB-serial adapter (TX and RX crossed, adapter VCC unconnected).
- Both are drawn for this repository (no vendor images) and shown under "Debug serial console" in README and INSTALL.

## 2026-11-23: .deb packages

- `scripts/package-deb.sh`: the kernel as a Debian package per track, `orangepi6-kernel-6.18` (6.18.64-sky1) and
  `orangepi6-kernel-7` (7.3.5-sky1), which conflict with each other, and the NPU user library and `npu-run` as
  `orangepi6-npu` (libaipudrv 4.1.0 in `/usr/lib/aarch64-linux-gnu`, headers in `/usr/include/aipu`). Versions are
  `<kernel>-<tag>-<revision>`, e.g. `6.18.64-2026.11.22.1-1`. The build script and `setup.sh --prebuilt` stay.
- The kernel package's postinst runs `install.sh stage` and `default` from a copy of the scripts in
  `/usr/share/orangepi6`, so a package install is the same as `setup.sh`: `/boot/sky1`, private initramfs, every
  verify check, "Sky1 (acpi)" as the GRUB default with Armbian as entry 0 and the fallback. Not `make bindeb-pkg`,
  which installs into `/boot` and would bring back Armbian GRUB entries for the sky1 kernel. Removal hands the
  default back to Armbian. `orangepi6-check` runs `setup.sh check`.
- `install.sh`: `SKY1_PKG=1` mode for the postinst (modules already unpacked by dpkg, no build environment).
- `package-release.sh` adds the kernel and NPU packages to each release and to `SHA256SUMS`.
- `package-deb.sh from-release` repacks a published release tarball; the 6.18 and 7 packages for v2026.11.22.1 and
  v2026.11.22 build this way (29 MB and 30 MB).
- Board test (from Armbian 6.18.45, over a source-installed kernel): `apt install` of the 6.18 and NPU packages
  passes stage, every verify check and default; Armbian stays entry 0. The warm reboot came up on 6.18.64-sky1 by
  default, boot confirmed, NICs with their real MACs; `orangepi6-check` passes (panthor, panvk, Panfrost, NPU driver
  6.2.0) and `npu-run info` reports X2_1204MP3, UMD 6.0.0, KMD 6.2.0. Installing the 7 package while running 6.18.64
  failed: apt removes the old package with a plain `remove`, and the prerm refused the running kernel. The prerm now
  warns instead (as Debian's kernel packages do), and the second verify run in the postinst is skipped.
- Retest on the board with the fixed packages: from 6.18.64-sky1, `apt install` of the 7 package removes the 6.18
  package (with the warning), stages 7.3.5 and makes it the default; installing the 6.18 package switches back the
  same way. Armbian stayed entry 0 throughout, `/lib/modules` ends with only Armbian's and 6.18.64-sky1, `dpkg --audit`
  is clean, and after a warm reboot `orangepi6-check` passes. dpkg runs the installed package's own prerm, so the
  board's first (same-version) package had to be reinstalled first. Versioning (my decision): every package version ends in the
  release tag plus a Debian revision, `6.18.64-2026.11.22.1-1`; a rebuild of the same tag with changed packaging takes
  `DEB_REVISION=2`, 3, ... and upgrades over the earlier build.
- Retest with the revision: over the first test package, `apt install` of the `-1` 6.18 and NPU packages upgrades
  ("2 upgraded"), then 6.18 -> 7 -> 6.18 switches without `--reinstall`; `dpkg --audit` clean, `orangepi6-check`
  passes after a warm reboot. The GRUB check line printed twice is the generated and then the installed grub.cfg;
  it now says which.
- `docs/packages.md`; INSTALL points to it; README has a "Building for distribution" section with the full
  command sequence for the release assets, .deb packages included.

## 2026-11-23: release v2026.11.23 (6.18.64 as .deb packages)

- Release **v2026.11.23** (Latest), at `main` `0dd12fb`: the same 6.18.64 kernel as v2026.11.22.1 (the kernel inputs
  are identical; packaged again from the board's build in `~/sky1-build`), now with the .deb packages next to the
  tarballs. `package-release.sh` wrote all of the assets and checked that the shipped source is the one that was built:
  - `orangepi6-kernel-6.18_6.18.64-2026.11.23-1_arm64.deb`
  - `orangepi6-npu_4.1.0-2026.11.23-1_arm64.deb`
  - `sky1-kernel-6.18.64-sky1-v2026.11.23-arm64.tar.xz` and `linux-6.18.64-sky1-v2026.11.23-source.tar.xz`
  - `SHA256SUMS` covering all four
- Board check before publishing: `apt install` of both packages upgraded over the `-2026.11.22.1-1` builds ("2
  upgraded"), and every check passed with "Sky1 (acpi)" still the default. A download from the published release,
  without logging in, matched `SHA256SUMS`.
- `kernel.conf`: `setup.sh --prebuilt` on the 6.18 track now installs v2026.11.23. The 7.3.5 pre-release v2026.11.22
  is unchanged and has no packages; a kernel-7 package can be made from it with `KERNEL_TRACK=7 scripts/package-deb.sh
  from-release v2026.11.22`.
- README (releases table and examples), INSTALL, STATUS, `docs/npu.md` and `docs/packages.md` name the new release.

## 2026-11-23: stability runs keep every iteration's logs

- During the kernel 7 (7.3.5) overnight run, iteration 11's full build failed after 49 seconds (a normal full
  build takes about 21 minutes). Every other build and every stress round passed, and the kernel logged no
  errors. The run kept only the last 20 lines of the failure, ending in a `make` error after the DTB overlay steps,
  because each iteration overwrote the build log, so the cause is not known.
- `bench/stability.sh` now keeps everything: each iteration's `setup.sh` output, its `build.log` and `patch.log`
  (with `FULL=1`) and its stress output go to `~/stability-logs/<start time>/iter<N>-*.log`, and nothing is
  overwritten. The output is written there while it runs, so a hang or crash cannot lose it. `LOG_HOST=<ssh host>`
  also copies the logs off the board every 30 seconds and after each step.
- Its event lines go to the kernel log at level 3, so they also reach the serial console when the console
  loglevel is the quiet default (4). The earlier lines, at the default level, never reached it.

## 2026-11-24: kernel 7 proven on the board and made the default; release v2026.11.24

The proving run used the release build itself: 7.3.5 from `main` with `0055` (scheduler fix) and `0056` (NPU driver
6.2.0), installed from its .deb package (first as a local `~rc1` test build, then the release packages), at
6000 MT/s with the NVMe SSD cooled.
- **Warm reboots, 10 of 10:** each boot came up on 7.3.5 by default, with both RTL8125 ports trained and their real
  MACs. `orangepi6-check` passed, `npu-run` reported the NPU ready, and there was no AER storm and no kernel error.
  Two extra reboots made about 30 s after a boot fell back to Armbian: GRUB still saw `sky1_pending=1`, although the
  boot report had confirmed the boot. With 75 s between reboots it did not happen again. A known issue, not yet fixed.
- **Cold boots, 3 of 3:** each was a clean poweroff, a 30 s power cut at the smart plug, and the power button (the
  board doesn't power itself on without an RTC battery). The same checks passed each time, and memory trained at
  6000 MT/s.
- **8 hours of load** (`bench/stability.sh FULL=1`): all 16 stress rounds passed and 15 of 16 full builds passed. One
  build failed 49 s in; its log was lost (see "stability runs keep every iteration's logs" above). Peak temperatures:
  CPU 58 °C, NVMe controller 61 °C.
- The AER fix `0053` was seen working once, on 2026-11-22.

Change:
- `kernel.conf`: kernel 7 is the default track. `KERNEL_TRACK=6.18` selects 6.18.64 LTS. A board that is already set
  up keeps its track: the track recorded by the last `stage` (`$WORK/.kernel-track`) wins as before, and a board set
  up before tracks were recorded (6.18 step markers only) stays on 6.18.
- Release **v2026.11.24** (Latest), at `main` `b2b1b1c`: the 7.3.5 kernel tarball, its patched source,
  `orangepi6-kernel-7_7.3.5-2026.11.24-1_arm64.deb`, `orangepi6-npu_4.1.0-2026.11.24-1_arm64.deb` and `SHA256SUMS`,
  packaged from the board's build. Checked: `apt install` upgraded over the test packages, and the board rebooted
  into it with every check passing. A download from the published release, without logging in, matched
  `SHA256SUMS`. 6.18.64 stays available as v2026.11.23.
- README, INSTALL, STATUS, `docs/KERNEL-7.md`, `docs/packages.md` and `docs/npu.md`: kernel 7 as the default,
  6.18.64 LTS as the alternative.
- A 10-hour run on the release build, with per-cycle logs, started 2026-11-24.

## 2026-11-24: 10-hour run on the v2026.11.24 release build

- The release packages themselves (`orangepi6-kernel-7` 7.3.5-2026.11.24-1 and `orangepi6-npu` 4.1.0-2026.11.24-1),
  installed with `apt` and booted, at 6000 MT/s with the NVMe SSD cooled. `bench/stability.sh FULL=1 HOURS=10`, with
  every cycle's logs kept and copied off the board.
- **20 of 20** full from-scratch kernel builds (`-j6`, about 21 minutes each) and **19 of 19** `stress-ng --vm 6
  --verify --cpu 6` rounds passed ("passed: 12, failed: 0" each; the 20th cycle reached the time limit before its
  stress round). No oops, BUG or call trace in the kernel log, and no panic or DDR ECC report on the serial console,
  which this time also carried every progress line.
- Peak temperatures: CPU/SoC 56 °C; NVMe composite 41 °C, controller ("Sensor 1") 60 °C.
- The 49-second build failure from the 8-hour run did not recur.
- `bench/stability.sh`: the summary line of each stress round printed the failure count but not the pass count (the
  per-cycle stress log had both). Fixed; the stress log and the off-board copy are now written separately.

## 2026-11-24: scheduler regression reported upstream

- The kernel 7 CPU gap fixed by `0055` was reported to the Linux scheduler maintainers as a regression (LKML and the
  regressions list, 2026-11-24). It is caused by commit `61ea17a63719` ("sched/fair: Add SIS_UTIL support to
  select_idle_capacity()"), first in 7.2. `select_idle_capacity()` and `update_idle_cpu_scan()` are unchanged in
  7.4-rc4. `0054` (the `SD_PREFER_SIBLING` rule) made no difference and was not part of the report.
- **Correction:** `docs/kernel7-cpu-scheduling.md` said the limit only reached this board because its LLC and
  asymmetric-capacity domains are the same. That was wrong. Since 7.2 the asymmetric-capacity domain always gets
  `shared` data (`claim_asym_sched_domain_shared()`), so the limit applies on any big.LITTLE system. The doc is fixed.

## 2026-11-24: corruption crashes under full-chip build load

- Rebuilding the modules of a CIX-config kernel tree (4,443 modules, each post-processed by `pahole`) crashed the
  release kernel 5 times out of 5 at 6000 MT/s, cool and with the fan on: hard lockups, stack corruption, kernel
  Oopses (paging request, NULL, FPAC) and heap corruption in user-space tools.
- It follows total load: the little cores alone, the big cores alone at up to 2.5 GHz, and all 12 cores capped at
  1.8 or 2.2 GHz were clean; all 12 at 2.5 GHz or uncapped failed within 1 to 3 minutes. Likely a supply or voltage
  margin problem; not proven. Write-up: `bench/CRASH-ANALYSIS.md`; reproducer: `bench/crash-repro.sh`.

## 2026-11-25: upstream contributions, the 7.3.6 regulator bug, the SIS_UTIL candidate fix

- Issues and PRs sent upstream on 2026-11-24 and 2026-11-25:
  - cixtech/cix_opensource__npu_driver: issue #2 and PR #3 (V3 `AIPU_IOCTL_FREE_BUF` trusts `desc->asid`).
  - Arm-China/Compass_NPU_Driver: issue #5 (UMD frees with an uninitialised `aipu_buf_desc`).
  - Sky1-Linux/linux-sky1: PR #47 (AER storm fix), issue #48 (r8125 warm reboot), comment on #27 (the 7.3.5 port).
  - cixtech/cix-linux-main: PR #104 (regulator fix below), #103 (AER storm fix), #105 (scheduler stop-gap).
  - armbian/build: PR #11552 (the same three patches for its `cix-7.3` set).
- **Linux 7.3.6 breaks ACPI fixed regulators:** a new check at the top of `reg_fixed_voltage_probe()` rejects any
  device with no device-tree node that isn't named `reg-fixed-voltage`. Every ACPI `PRP0001` fixed regulator fails
  that check, so on this board the NVMe slot's power switch (`\_SB.PVC0`) never binds and a 7.3.6 kernel built from
  cixtech/cix-linux-main (and so Armbian's edge kernel) can't find the NVMe root. A one-line fix (let ACPI devices
  through) made it boot from NVMe; it's PR #104 / armbian #11552. My own release is on 7.3.5 and isn't affected,
  but the next 7.3.y update will need the fix.
- CIX's 7.3 tree with my AER (4016) and scheduler (4017) patches, tested on this board: the AER patch runs on all
  three root ports (the storm didn't occur on that boot); llama-bench 121.9/35.9 tok/s, the same as 6.18.
- **SIS_UTIL candidate fix:** a maintainer's reply in the LKML thread scales `nr_idle_scan` up for small LLCs in
  `update_idle_cpu_scan()`. On 7.3.5 without my 0055, it gives 122.0/35.5 tok/s with SIS_UTIL on and 121.2/35.8 off
  (stock 109.0/29.5; 6.18 123.5/36.5). Tested-by sent to the thread. 0055 stays until a fix is merged.
- Full-load crashes (`bench/CRASH-ANALYSIS.md`): all 12 cores capped at 2.2 GHz passed 3 runs; test kernels in this
  work were built at that cap. A run with another power supply is next.

## 2026-11-25: AER storm guard rework after review

- Armbian's review bot (CodeRabbit) found two real edge cases in the AER storm guard (on #11552): one counter
  shared by the three AER lines, so a second storming line could slip past the exact-64 cut-off; and the re-arm
  work cancelled before the interrupts were disabled, so it could be queued again on suspend or remove. Fixed with
  a per-line guard and the stop order reversed: `patches/7.3/0057`, and updated in armbian/build#11552,
  cixtech/cix-linux-main#103 and Sky1-Linux/linux-sky1#47. Compile-tested; the storm path can't be triggered on
  demand. The next release build picks up 0057.
- Rule from now on: both kernel tracks get the same fixes in parallel. The 6.18 track had only the first two AER
  fixes, so `patches/6.18.64/post/0013` brings its AER handling to the same state as 7.3 (LTSSM-indication ack,
  register dump, burst-only counting with re-arm, and the per-line guard). Made by applying 7.3's 0051, 0052,
  0053 and 0057 to the 6.18 driver (offsets only, no fuzz); compile-tested on 6.18.64.

## 2026-11-25: patch parity audit between the two kernel tracks

Every fix of my own on one track, checked against the other (the Sky1-Linux base series differ by design and were
not compared):

| Fix | 6.18.64 | 7.3.5 | Result |
|---|---|---|---|
| AER storm fixes | `post/0003`, `0004`, now `0013` | `0045`, `0049`, `0051`-`0053`, `0057` | same since `post/0013` |
| r8125: no work at netpoll budget 0 | `post/0002` | missing | **ported** as `patches/7.3/0058` (applies unchanged, compile-tested; only used by `NIC_DRIVER=r8125` builds) |
| NPU driver 6.2.0 | `post/0012` | `0056` | same; the driver itself drops `IRQF_ONESHOT` on 7.x, so `0046`'s warning doesn't exist on 6.18 |
| syscore API | `post/0001` | in `0044` | same (each track's own kernel API) |
| SCMI hwmon sensor id | not needed | `0047` | the bug is in code added in 7.x; 6.18's driver has no sensor-config call |
| CPPC skip redundant requests | in the LTS series | `0048` | same (`0048` restores the LTS patch on 7.x) |
| Wakeup scan (SIS_UTIL) | not needed | `0055` | 7.2+ regression; 6.18 has no limit in `select_idle_capacity()` (since 2026-11-30 `0055` is the upstream fix) |
| `SD_PREFER_SIBLING` rule | 6.18 behaviour | `0054` | same (`0054` restores the 6.18 rule) |
| Reboot-path debug log | none | `0050` (DEBUG) | debug only, not ported; due to be dropped |
| PERST# kept released on warm reboot | `post/0005` | not carried | **dropped from 6.18** (see below) |

## 2026-11-25: PERST# warm-reboot patch dropped

- `post/0005` (keep PERST# released on a warm reboot, 2026-11-21) was a candidate fix for the NICs vanishing after
  a warm reboot. It didn't fix that (the cause was `r8125` at probe; `r8169` fixed it), and 7.3 never carried it.
  Dropped from the 6.18 track so both tracks behave the same on reboot; 7.3 has no equivalent code (its shutdown
  hook has no reboot special case). The boot option `sky1_pcie_reboot_perst=` goes with it.
- Board check: a 6.18.64 test kernel without it (with `post/0013`), 3 rounds of one-shot boot into it and a warm
  reboot out of it. Every time the firmware trained both NIC root ports ("Root Port 2/3: Link Up Success"), both
  RTL8125 ports were present on the next boot, and the cabled port came up. `post/0013` regenerated for the new base.

## 2026-11-25: full-load crashes don't follow the power supply

- A-B-A swap with the crash reproducer, uncapped: stock 100 W 5 of 5 failed (2026-11-24), a 65 W supply 3 of 5, the
  stock adapter again 2 of 5. An SSD heatsink fitted in between changed the SSD controller temperature by only a few
  degrees. So the crashes aren't caused by the external supply; memory or CPU voltage margin under full-chip load is
  still the lead. Details and the per-run table: `bench/CRASH-ANALYSIS.md`.

## 2026-11-26: firmware and kernel options for the full-load crashes (research)

- The stock firmware has no CPU voltage, power-cap or OPP settings. Decoding its `csu_pm_config.bin` shows the CPU
  rails get a +30 mV guard band (big and mid), the DSU and little rails are fixed regulators, and per-cluster power
  caps are 6.5-8 W. Raising the guard band needs a reflash, so it is the last resort.
- Similar reports: an Orion O6 at 6000 MT/s with the same `pahole`/BTF build failures (fixed there by a lower memory
  rate), and an MS-R1 whose build segfaults stopped after disabling `snd_hda_cix_ipbloq`. CIX's TF-A carries no
  A720/A520 errata workarounds.
- Ranked next tests (serial ECC lines, HDA driver blacklisted, deep idle off, a 5500 MT/s diagnostic run,
  `arm64.nomte`, asking Orange Pi / CIX, the reflash): `bench/CRASH-ANALYSIS.md`.

## 2026-11-26: crash tests: no DDR ECC reports, not the HDA driver, not deep idle, not the memory rate

- The firmware's `DDRC IRQ ECC` lines appear in the serial captures only during the 6400 MT/s and old-firmware tests
  (2026-11-18/19), never at 6000 MT/s, so never during the crashes.
- With `snd_hda_cix_ipbloq` blocked, the reproducer still failed 2 of 5 runs (a hard lockup, a heap corruption).
- With the deep idle states off, it failed 4 of 5, within about a minute (a hard lockup, broken BTF, heap corruption).
  Neither is the cause.
- At 5500 MT/s (diagnostic only, set back to 6000 afterwards) it failed 4 of 5, so it isn't the memory rate either.
  That leaves the CPU side under sustained full-chip load at full clock: voltage margin or CPU errata in the closed
  firmware, neither settable from Linux. The 2.2 GHz cap remains the only setting that never failed. Next: ask
  Orange Pi / CIX with the reproducer. Details: `bench/CRASH-ANALYSIS.md`.

## 2026-11-27: RMA evidence: stock kernel fails too; missing CPU errata aren't the cause

- Armbian's own stock kernel (6.18.45, none of my patches) failed the reproducer 4 of 5 times (three `Oops - FPAC`,
  one panic, one hang); my 6.18.64 release kernel 3 of 5. The failure follows the board, not my kernels.
- `stress-ng --verify` (cpu, matrix, vm) and memtester on all 12 cores passed with no errors.
- CIX's BL31 applies none of the A720/A520 errata workarounds (read on every core through a CIX SiP call). Setting
  them all at runtime didn't help (4 of 5 still failed). Details: `bench/CRASH-ANALYSIS.md`.

## 2026-11-27: crash workaround narrowed to the big A720 cores

- Per-cluster caps (release 7.3.5 kernel, 5 runs each): only the big pairs (cpu0-1 at 2.6 GHz, cpu10-11 at 2.5 GHz)
  capped at 2.2 GHz with everything else at full speed: 0 of 5 failed. Only the mid pairs capped with the big pairs at
  full speed: 4 of 5 failed (3 kernel panics). The failure needs the big cores at their top speeds, which share one
  regulator; this points at voltage margin on that rail.
- The workaround (README, INSTALL, release v2026.11.25 notes, `bench/CRASH-ANALYSIS.md`) now caps only
  `cpu{0,1,10,11}` at 2.2 GHz instead of every policy. It is a sysfs setting, the same on both kernel tracks.
  `bench/crash-repro.sh` gained `MAXF_CPUS` to cap only chosen CPUs.
- The big pairs capped at 2.4 GHz (the rest at full speed) also passed 5 of 5, so their edge is between 2.4 and
  2.5 GHz. The documented cap stays at 2.2 GHz until more runs back 2.4 GHz.
- The 16:41 UTC loss of network on the board was the network switch (rebooted), not the board.

## 2026-11-27: crash docs brought up to date

- `bench/CRASH-ANALYSIS.md` next steps: the 2.2/2.4/2.5 GHz edge, what is left to test, and the report to CIX
  (cixtech/bios#7 and its 2026-11-27 follow-up).
- `STATUS.md`: the kernel-7 10 h run marked passed (2026-11-24); a section on the full-load crash.
- README and INSTALL note that 2.4 GHz also passed; the advice stays at 2.2 GHz. Crash findings added to the
  index above; open items updated.

## 2026-11-27: the weak cores are cpu10-11, edge between 2.40 and 2.45 GHz

- Overnight sets on the release 7.3.5 kernel (all cores loaded): cpu0-1 at full 2.6 GHz with cpu10-11 capped,
  0 of 5 failed; cpu10-11 at full 2.5 GHz with cpu0-1 capped, 4 of 5 failed. Both pairs at 2.5 GHz failed 3 of 5,
  at 2.45 GHz 3 of 5, at 2.4 GHz 0 of 20. So one core pair (cpu10-11, policy10) lacks margin at its rated 2.5 GHz on
  this unit. Details: `bench/CRASH-ANALYSIS.md`.
- cpu10-11 alone at 2.4 GHz, everything else at full speed (cpu0-1 at 2.6 GHz): 0 of 20 failed. With the earlier
  2.4 GHz sets, 45 clean runs at that cap, against 10 failures in 15 runs at 2.45 GHz and above.

## 2026-11-28: crash workaround: cpu10-11 alone at 2.4 GHz

- The documented workaround for the full-load crash is now
  `echo 2400000 | sudo tee /sys/devices/system/cpu/cpu{10,11}/cpufreq/scaling_max_freq` (until the next boot), with
  every other core at full speed. It replaces the 2.2 GHz cap on all four big cores (`cpu{0,1,10,11}`), which stays
  as the cautious fallback. Evidence: 0 of 20 with only cpu10-11 capped, 45 clean runs at 2.4 GHz for that pair,
  10 of 15 failed at 2.45 GHz and above; cpu0-1 clean at 2.6 GHz.
- The command names CPUs, not cpufreq policies, so it is the same on the 6.18 and 7 tracks.
- Updated: README and INSTALL known issues, `STATUS.md`, `bench/CRASH-ANALYSIS.md`, the usage note in
  `bench/crash-repro.sh` (`MAXF=2400000 MAXF_CPUS=10,11`), and the v2026.11.25 release notes.

## 2026-11-28: a mandatory test bench process

- `bench/TEST-PROCESS.md`: the process every board test now follows, after logs were overwritten, an SSD temperature
  logger stopped at a crash reboot and was not restarted, and status updates drifted. Rules, one-time setup,
  pre-flight checklist, set and run records, crash and reboot handling, a status at most 15 minutes apart with a
  template, and close-out.
- `bench/benchlog.sh`: two systemd services enabled at boot, so every boot is logged even after a crash: every 10 s
  all thermal zones, all hwmon temperatures (NVMe included), each policy's current and maximum clock, load and EDAC
  counts; every minute a `bench-t:` temperature line in the kernel log, so temperatures reach the serial console;
  the kernel log of every boot; pstore records of the previous crash. One folder per boot, never reused.
- `bench/preflight.sh`: kernel, caps read back per policy, SSD sensor, memory rate, fan (operator), loggers alive,
  disk space and clock; any failure stops the set.
- `bench/crash-repro.sh`: runs pre-flight, writes `results.csv` (pass/fail/panic, signature, peak CPU and SSD
  temperature per run) and `set.conf`, logs NVMe temperatures, never overwrites a run's log, and resumes a set after
  a crash (the unfinished run is recorded as a panic with its pstore signature).
- `bench/status.sh`: the status report body with live counts, peaks and logger health.
- `bench/pull-logs.ps1`: copies the board's log folders to the PC every minute, never shortening a PC copy.
  `bench/serial-log.ps1` marks the capture when the board goes quiet for 3 minutes. `bench/stability.sh` logs NVMe
  temperatures and caps with each event. Shared sensor code: `bench/lib-sensors.sh`.
- Tested off the board against a copy of the sysfs layout; the first board use waits for the running 6.18 set.

## 2026-11-28: the cpu10-11 cap on the 6.18 track

- 20 runs of the reproducer on the release 6.18.64 kernel with only cpu10-11 capped at 2.4 GHz: 1 failed (run 11, a
  build-tool segfault 2.9 min in, no kernel crash), 19 clean. CPU at most 57 C, SSD at most 68 C.
- With the 7.3.5 sets that is 64 clean runs of 65 at that cap, against 10 failures in 15 at 2.45 GHz and above. The
  2.4 GHz cap stays the light workaround; README, INSTALL and `STATUS.md` now give the counts and name the 2.2 GHz cap
  on all four big cores as the option with no failure seen. Details in `bench/CRASH-ANALYSIS.md`.

## 2026-11-28: SSD temperature in the bench loggers on the released kernels

- First install of the bench loggers on the board: `nvme=na`. My kernels were built without `CONFIG_NVME_HWMON`, so
  there is no hwmon `nvme` (the earlier NVMe logging used nvme-cli). `bench/lib-sensors.sh` now falls back to
  nvme-cli's SMART log, and leaves out a sensor stuck at the warning threshold (the Kingston NV3's Sensor 2 always
  reads 75 C, its WCTEMP). `scripts/02-fetch-patch.sh` enables `NVME_HWMON` on both tracks from the next build.

## 2026-11-28: evidence page for the cpu10-11 fault

- Added `bench/RMA-EVIDENCE.md`: a short case summary of the full-load crash for a warranty or return claim, with
  four images and their text in `bench/rma-evidence/` (a panic on Armbian's stock 6.18.45 kernel, a hard lockup on
  three CPUs, heap corruption in the build tools, and an A-B run set where only the cpu10-11 clock changes).
- Counts as of today: cpu10-11 at 2.4 GHz passed 64 of 65 runs (45 of 45 on 7.3.5, 19 of 20 on 6.18.64), against
  10 failures in 15 at 2.45 GHz and above. Linked from `bench/CRASH-ANALYSIS.md`.

## 2026-11-28: power supply used in the crash tests

- Clarified `bench/RMA-EVIDENCE.md` and `bench/CRASH-ANALYSIS.md`: a 65 W supply was used only in the single
  A-B-A check on 2026-11-25. All other crash and cap testing ran on the stock Orange Pi 100 W USB-C PD adapter.
  Removed the stale "try another supply" to-do, since that check is done.

## 2026-11-28: RTC battery fitted; "Restore AC Power Loss" has no effect

- Board flashed to firmware `opi6_bios_image_20261118` (`v1.0_for_opi6_linux-W47M261118`, BIOS date 11/18/2026,
  BL31 still `Beta_2.1.5_release`). Memory still trains at 6000 MT/s with no setup changes. Whether it changes the
  full-load crash is being tested; the docs still recommend 20261019 until then.
- A CR2032 is fitted on `JRTC1` (front edge, left of the corner hole by the power key; with the front edge toward
  you, + is the left pin; from `OPi_6-V11-SCH.pdf` p6 and `OPi_6-V11-DXF.pdf`). A fresh cell reads the factory
  default 10/15/2021 until set in the UEFI shell. Hold-over: RTC set 23:36:41 UTC, outlet off 65 s, read
  23:46:43 against 23:46:46 on the reference clock; memory rate and the power-loss setting survived.
- **Defect:** Platform Configuration > "Restore AC Power Loss" = `Power On` is saved and kept, but the board stayed
  off after power returned in 2 of 2 one-minute cuts (power button needed), as it always did on 20261019 without a
  battery. So a smart-plug cycle cannot restart a hung board; INSTALL, README, STATUS and TEST-PROCESS now say so.
  2026-11-29: reported to CIX as [cixtech/bios#9](https://github.com/cixtech/bios/issues/9). CIX's edk2-platforms
  source (`1a48c65`) applies the setting only through an IT5570 EC command, and that hook is commented out for boards
  without an EC; the Orange Pi 6 has none (power key straight to the SoC's `PWRBTN_L`). Linked from
  `bench/RTC-AND-POWER-LOSS.md` (likely cause and workarounds) and STATUS.
- Linux has no RTC device: `efi=noruntime` stops `rtc-efi`, and the RA8900CE isn't bound in ACPI mode (the same
  missing binding is cixtech/cix-linux-main#39 on the Orange Pi 6 Plus, where CIX's tree carries a driver patch).
- Searched for earlier reports (cixtech, Sky1-Linux, Radxa, Orange Pi and Armbian forums): none for the power-loss
  setting on any CIX P1 board. Write-up with diagrams: `bench/RTC-AND-POWER-LOSS.md`.

## 2026-11-28: the RTC in Linux on both tracks

- CIX's rx8900 driver (7.3 `0059`, 6.18 `post/0014`, from cix-linux-main) alone gave no `rtc0`: the ACPI tables
  list the chip (`\_SB.I2C3.RTC0`, `RX008900`, I2C address 0x32), but no I2C device was ever created for it, or for
  any other ACPI device on the I2C buses. The cadence I2C driver gave the adapter only the platform device's
  `of_node`, so in ACPI mode the adapter had no ACPI companion and `i2c_acpi_register_devices()` returned at once.
  New patch 7.3 `0060` / 6.18 `post/0015`: `device_set_node()` with the platform device's fwnode.
- With that, the other ACPI I2C devices appear too (`CIXH200D`, `CIXH3023`, `CIXH3024`), and CIX's RTS5453 USB-C PD
  driver probed and oopsed in `cdns_role_stop()` (NULL) on its first role switch, which panicked the boot (GRUB fell
  back to Armbian as designed). `TYPEC_RTS5453` is now off on both tracks; it never ran before.
- Tested on the board, 7.3.5 and 6.18.64: `rtc-rx8900 i2c-RX008900:00: registered as rtc0`, IRQ supplied, the
  system clock set from it at boot; `hwclock -r` matched the system clock to the second; after `hwclock -w` and a
  reboot the clock was right again before NTP. Both network ports up, no oops. Power-cut hold-over on 6.18.64: RTC
  00:31:51 against the system's 00:31:52 before the outlet went off for 64 s; at the next boot the driver set the
  system clock from it before NTP, and it read 00:35:37 against 00:35:38 on the reference clock.
- Armbian's `fake-hwclock load` (default `FORCE=false`) always sets the clock to the time it saved at the last
  shutdown, so it set the clock back by a minute or more after the RTC driver had set it right (seen on 7.3.5).
  `install.sh stage` (and so the .deb) now adds a drop-in that runs it with `force`, which only moves the clock
  forward; tested: at boot it logged "saved clock information is in the past" and left the RTC time alone.
- The "Restore AC Power Loss" defect is reported as [cixtech/bios#9](https://github.com/cixtech/bios/issues/9).

## 2026-11-29: USB on kernel 7, and fixes from CIX's tree (both tracks)

- Compared cixtech/cix-linux-main (`3d5f823`, patch sets for 6.18.65 and 7.3.6) with both my tracks. Write-up of
  every gap: project file `upstream/cix-linux-main/missing-patches-2026-11-29.md`.
- **Kernel 7 had no USB at all.** Since 7.x, `cdns_init()` no longer sets up the controller roles; each glue driver
  calls `cdns_core_init_role()` itself. The Sky1 USBSSP glue (`cdnsp-plat.c`) was forward-ported from 6.18 and never
  made that call, so no xHCI host was created on any port: 0 USB buses on every 7.3.5 boot in the serial log, against
  12 on 6.18.64. The same missing setup caused the RTS5453 oops in `cdns_role_stop()` (`roles[USB_ROLE_NONE]` was
  NULL), so `TYPEC_RTS5453` is on again on both tracks. New 7.3 `0061` makes the call (as CIX's 7.3 `0025` does);
  6.18 is not affected (its core still does it).
- USB fixes from CIX, both tracks (7.3 `0062`-`0067`, 6.18.64 `post/0016`-`0020`): no `cdns_resume()` under the
  spinlock (it can sleep, and the ports use runtime PM), controller reset on each role switch (Type-C orientation
  flips), the right `simulate` register on CDNSP V2 controllers, IRQ off before the clocks at shutdown, gadget released
  before shutdown (SError on `poweroff -f`).
- SBSA watchdog refresh fix (7.3 `0068`, 6.18 `post/0021`): the refresh write is 1 on Sky1. With it, a hardware
  watchdog (systemd `RuntimeWatchdogSec=`) could reset a hung board, which matters because the firmware does not
  power the board back on after an outlet cycle.
- SCMI mailbox reply timeout 30 ms to 300 ms (7.3 `0069`, 6.18 `post/0022`): the serial log has 66 SCMI timeouts,
  which failed the GPU probe and the VPU and USB clocks (all during the old AER interrupt storms).
- Not taken: CIX's `0033` regulator rework (Sky1 already has its own ACPI fixed-regulator support; the 6.18.65/7.3.6
  probe-guard part is only needed when I move to those releases).
- Full `Image` + `modules` builds pass on both tracks (clang, arm64, Sky1 configs); board test pending.

## 2026-11-29: the rest of CIX's fixes (both tracks)

I wanted every remaining CIX patch carried, since the board may not always run headless. New 7.3 `0070`-`0090` and
6.18.64 `post/0023`-`0044`, all from cixtech/cix-linux-main `3d5f823`. Each patch names its CIX source, and hand
ports say what changed.
- Suspend/resume: SMMU suspend/resume and IRQ re-arm on resume (0037, 0070), PWM, DMA-350 (DP audio after resume),
  the audss RCSU TIMEOUT re-arm (00054, hand-ported), OP-TEE not probed during shutdown (0059); 6.18 only: panthor
  suspend fix (0038).
- Thermal: CIX's IPA set (0052, 0060, 0063, 0064, plus the trip-order hunk of 0051; Sky1 already carries the rest of
  0051) and thermal-zone names taken from firmware (0042). Two visible effects: thermal zones are no longer all
  called `acpitz`, and on CIX `cpuinfo_cur_freq`/`scaling_cur_freq` report the requested CPPC performance level
  instead of the feedback-counter estimate (CIX says the counters are inaccurate on Sky1).
- Power domains: `dev_pm_domain_attach_by_name/_id` now work on ACPI devices that already have the ACPI PM domain
  (0041; the VPU uses this for its "perf" domain), and `scmi_perf_domain_freq_get()` (00115, 7.3).
- Display (built on 6.18; DRM_CIX is still off on 7): DP-to-HDMI bridge power GPIO across suspend (0047,
  hand-ported), NULL checks in the DP panel setup (0057), 64-bit plane masks (00102), `fwnode_drm_find_panel()`
  (1006), and ACPI brightness hotkeys for the PWM backlight (0067, hand-ported, with the notify handler removed on
  unbind).
- Other: `/proc/cpuinfo` model name from SMBIOS (0050), `device_syscon_regmap_lookup_by_property()` (0023); 6.18
  only: pinctrl PM ops unexported (00484).
- Not taken, with the reason:
  - Already in the Sky1 tree in its own form: 0045 (GPT timer), 0034 (mailbox IRQF_NO_SUSPEND), 2003 (SCMI shmem
    32-bit access), 00112/00114/00116 (panthor ACPI, coherency, SCMI DVFS), 0013/0071 and 6.18 00131-00135 (Sky1's
    HDA driver keeps the board verb tables and the auto-mic quirk; CIX's version is a rewrite of the whole driver).
  - Built for CIX's own SCMI-over-ACPI binding, which Sky1 replaces: 0002, 2004, 2005 (old-firmware quirks for
    HIDs my SCMI code doesn't use).
  - 0033 regulator rework: Sky1 has its own ACPI fixed-regulator support; the 6.18.65/7.3.6 guard part is needed
    only when I move to those releases.
  - 0053 (HPD fast replug) is superseded by Sky1's own disconnect handling; see the next entry. 00101 + 1007 were
    ported separately (next entry). 1009 is a CIX-tree build-warning fix only.
  - 0066 cix_dst (about 9,700 lines): CIX's crash "blackbox". Not applicable: it binds CIXH10F3/CIXH10F4, and
    neither exists on the Orange Pi 6 (not in the live ACPI device list on either kernel with firmware 20261118,
    nor in older DSDT/SSDT dumps). It would also rewrite `fs/pstore/ram.c`, which my crash capture uses.
- ACPI check (board dump, kernel 7 + the USB fix, 280 devices): every CIX device that has a driver in CIX's tree
  now has one in mine too. The present devices left without a driver have none in CIX's tree either: the camera/ISP
  blocks (CIXH3020-CIXH302B), CIXH4010, CIXH5001, CIXH5050, CIXH6060, CIXHA000, CIXHA012, CIXHA013, CIXHA023 and
  CIXHA026. CIXHA004/CIXHA005 are SCMI shared-memory regions, used through the SCMI transport, not bound on their
  own. Display (CIXH5010, CIXH502F, CIXH5040) is unbound on kernel 7 only, as expected. Two config items, not CIX
  patches: the TPM (MSFT0101) is present but unbound, and `TCG_CRB` is off in the Sky1 config; the RTL5682 entry
  matches no mainline driver (rt5682 knows only 10EC5682).
- TPM: `TCG_CRB` is now built (as a module) on both tracks. Board result (kernel 7, firmware 20261118): tpm_crb
  loads but finds no TPM, because the firmware has an MSFT0101 device but no TPM2 ACPI table to describe it. That is
  a firmware gap, not a kernel one; the module stays, as it is harmless, and the ask is on the firmware list.
- Full `Image` + `modules` builds pass on both tracks (clang, arm64, Sky1 configs, built-in firmware blobs left out); board test pending.

## 2026-11-29: firmware 20261118 passes the full-load reproducer

- 20 of 20 runs (plus 3 earlier) of the module-rebuild reproducer with all 12 cores at full speed passed on firmware
  `opi6_bios_image_20261118` (kernel 7.3.5 with the RTC and CIX batch A patches; CPU at most 66 C, SSD at most 84 C).
  On 20261019 the same load failed 2 to 5 of every 5 runs. Details: `bench/CRASH-ANALYSIS.md` ("Firmware
  20261118"). An A-B-A firmware swap is still to do before the docs drop the caps.

## 2026-11-29: CIX's display update ported to the 6.18 track

I want display covered too, so CIX's two remaining display patches were checked against Sky1's display stack.
- 00101 + 1007 (CIX's 26Q2 linlon-dp/trilin-dptx update, about 30 vendor fixes): ported by hand as 6.18.64
  `post/0045`. 164 of 193 hunks applied exactly or were already there; the other 29 were rewritten against Sky1's code. The port keeps
  Sky1's own choices: no render node on the DPU, fbdev always on, the DP-to-HDMI bridge power GPIO across
  suspend/resume/shutdown. What it brings: one DRM device per display cluster (DT or the CIXH50C0 ACPI device;
  the standard Orange Pi 6 firmware has no CIXH50C0, so it keeps one card per DPU as before), KMS polling stopped
  before DP teardown at suspend, the IRQ disabled before the HPD work is drained, a proper DP shutdown path, eDP
  panel probe deferral instead of failure, DP-to-HDMI converters limited by their TMDS clock, the DDC bus on the DP
  connector, and the SST source taken from the CRTC's pipeline. 1007's fixes for newer kernels are folded in.
- 0053 (HPD fast replug link train) is not taken: it only runs when the DP is still marked enabled with active
  streams after a disconnect, and Sky1's disconnect handling (its 0125/0126) clears both, so the new code could
  never run. Its other change, a shallow core power-on, has no effect because Sky1's core power-on ignores it.
- Kernel 7: not ported, because the CIX display drivers (DRM_CIX) still don't build there.
- Full `Image` + `modules` build passes on 6.18 (clang, arm64, Sky1 config). Board test (headless, firmware 20261118): same six DRM cards
  (panthor + five linlondp) and only panthor's render node, connectors unchanged, no new errors (DP-1's AUX and
  link-training errors are on every earlier boot too), a clean warm reboot, and 5 of 5 uncapped crash-repro runs
  passed on 6.18. Still to test: `poweroff`, and the display itself with a monitor.

## 2026-11-29: display test with a monitor (6.18.64, batches A-C)

- Monitor on the HDMI port (through the board's DP-to-HDMI converter on the fifth DP controller, `CIXH502F:04`,
  `card5-DP-5`): hotplug seen, EDID read (256 bytes, 1920x1080 modes), link trained at 4 lanes x 1.62 Gb/s.
- Problem: the boot console went to `fb0` on `card0-DP-1` (`CIXH502F:00`), which always reports "connected"
  (`init hpd high is 1`) but reads no EDID (AUX transfers time out, link training fails), so the monitor showed the
  firmware's text and then nothing. `con2fbmap` to `fb1` brought the console up on HDMI at once.
- HDMI unplug/replug 5 times: every replug gave "Plugged" and "main link training done", the picture came back, no
  errors or oops.
- `sudo poweroff` with batch C: clean "reboot: Power down", no SError; the power button brought it back with both
  NICs, 16 USB buses and the RTC right.

## 2026-11-29: DP ports with no sink no longer claim a monitor (6.18 `post/0046`)

- The DP-1 "monitor" was the test monitor's USB-C power cable: its Type-C port is power-only, but it still enters
  DisplayPort alt mode and raises HPD, so the board's USB-C DP port (`CIXH502F:00`) reported "connected", every AUX
  read timed out and fbcon took it, leaving HDMI blank after the firmware's text.
- `post/0046`: the trilin DP driver gives up the connect on any error reading the sink's DPCD (it only did on
  `-ETIMEDOUT`/`-ENOTCONN`; the DRM helper returns `-EIO` here), and detect reports "disconnected" when no sink
  answered. Board test with the USB-C cable in: "HPD high but no sink on AUX (-5), reporting disconnected", the
  console on HDMI from boot, link-training failures 33 -> 0, no oops. Kernel 7 has no CIX display drivers, so there
  is nothing to change there.

## 2026-11-29: docs: firmware 20261118 recommended, fixes on `main` listed

Docs brought up to date with the 2026-11-28/29 work (no code changes):
- README, INSTALL: firmware `opi6_bios_image_20261118` is now the recommended version (20261019 the minimum), with
  the full-load result (28 of 28 uncapped runs clean: 23 on 7.3.5, 5 on 6.18.64) and the caveat that no A-B-A swap
  has been done. The cpu10-11 2.4 GHz cap and the 2.2 GHz all-big-core cap stay, as the fallback for 20261019.
- README, INSTALL: the v2026.11.25 7.3.5 kernel has no USB (fixed on `main` by 7.3 `0061`); the CIX fixes, the RTC
  in Linux and HDMI on 6.18 are on `main` but not yet in a release; display rows and kernel 7 notes updated (CIX
  display port to 7.x in progress, USB-C DP untested).
- SSD temperatures: the SSD fan ran at 5 V for every set up to 2026-11-29 05:07 UTC, which explains the 80-84 C SSD
  peaks in the 20261118 sets; it runs at 7.5 V now (SSD idle about 61 C).
- STATUS: new section for the CIX fixes, display and RTC; the 20261118 result in the crash section.
- `bench/CRASH-ANALYSIS.md`: status line and the 6.18 set added; `bench/RTC-AND-POWER-LOSS.md`: the RTC works in
  Linux on `main`, and the 20261118 result.

## 2026-11-29: evidence page notes firmware 20261118

- `bench/RMA-EVIDENCE.md` now opens with the firmware 20261118 result (28 of 28 uncapped runs clean on both kernels,
  A-B-A not yet done) and says the evidence below it was recorded on 20261019, the latest firmware at the time. The
  evidence itself is unchanged.

## 2026-11-29: CIX display drivers on kernel 7 (7.3 `0091`-`0093`)

- New 7.3 patch `0091` moves the CIX display drivers to the 7.3 DRM API. `drm_atomic_private_obj_init()` no longer
  takes an initial state, so each linlon-dp private object type (layer, scaler, compiz, splitter, merger, improc,
  timing controller, pipeline) gets an `.atomic_create_state` hook, the same conversion mainline did for komeda.
  The eDP panel uses `devm_drm_panel_alloc()` instead of `drm_panel_init()`, and `drm_of_get_panel_orientation()`
  from `<drm/drm_of.h>` instead of `of_drm_get_panel_orientation()`.
- `kernel.conf`: track 7 now turns the drivers on (`DRM_CIX`, `DRM_CIX_EDP_PANEL`, `DRM_TRILIN_DP_CIX` built in,
  `DRM_LINLONDP` as a module) instead of off.
- Board test on 7.3.5: the full kernel builds with no warnings in `drivers/gpu/drm/cix`, boots, and creates the same
  DRM devices as 6.18 (panthor `card0` plus five linlondp cards, one render node, DP-1 and DP-5 connected, fbcon on
  `fb0`); the monitor test is below.
- 7.3 `0092`: CIX's 26Q2 display update (6.18 `post/0045`) ported to 7.3: 10 hunks rewritten for the 7.3 code and
  DRM API (`drm_atomic_commit`, `BIT(DRM_OUTPUT_COLOR_FORMAT_*)`, `drm_dbg_*`), one dropped (7.3 had already removed
  that unused local); it compiles with 0 errors (7 warnings, 6 of them in the code before the update).
- 7.3 `0093`: the no-sink DP fix (6.18 `post/0046`). Board test, 7.3.5 with 0091-0093 (firmware 20261118, monitor on
  HDMI with its power-only USB-C cable in the board): DP-1 "HPD high but no sink on AUX (-5), reporting
  disconnected", the console on HDMI (`fb0` on `CIXH5010:04`) from boot, link-training failures 0, both NICs, 16 USB
  buses, no oops.

## 2026-11-29: docs: kernel 7 HDMI works

- `docs/KERNEL-7.md`: the 7.3.5 monitor test passed with `0091`-`0093` (console on HDMI from boot, DP-1 with no sink
  reports disconnected, no link-training failures or oops). Open items: kernel 7 display closed; the USB-C DP output
  stays open on both tracks.

## 2026-11-29: release v2026.11.29

- Published 2026-11-29 16:17 UTC as Latest (tag on `4f970b3`): 7 assets and `SHA256SUMS`, download checksums checked.
- Both tracks from `main` `4f970b3` (7.3.5 with patches up to `0093`, 6.18.64 with `post/` up to `0046`): CIX's fixes
  from cixtech/cix-linux-main, USB on 7.3.5 (`0061`), the RTC in Linux, the watchdog and SCMI fixes, and the CIX
  display drivers with HDMI on both kernels. Assets: both kernel tarballs and sources, the two kernel .debs, the NPU
  .deb and `SHA256SUMS`. `kernel.conf` makes it the `--prebuilt` default on both tracks.
- Board test on firmware 20261118: kernel 7 .deb with the NPU package, 3 of 3 warm reboots (16 USB buses, RTC right
  to the second, console on HDMI, both NICs, no oops), 3 of 3 uncapped crash-reproducer runs clean. NPU MobileNetV2
  on 7.3.5 now 655-692 runs/s over 500-run benches (was 562/s); the packaged and locally built `libaipudrv` are
  byte-identical, and 200-run benches vary by about 15%. 6.18.64 .deb: the same per-boot results; 2 warm reboots
  fell back to Armbian in the first round (the confirm write lost in ext4's 2-minute commit window, fix in PR #68),
  then 4 of 4 good; NPU 555-590 runs/s; 3 of 3 uncapped crash-reproducer runs clean. Not tested: GPU benchmarks,
  cold boots, the USB-C DP output.

## 2026-11-29: build guardrails: a wrong-track, wrong-version or wrong-commit kernel can't be built or published

- **Incident:** during the v2026.11.29 release build, a build meant to be kernel 7 built 6.18.64. The commands
  didn't name a track, so `kernel.conf` used the one `setup.sh stage` had recorded in the build folder
  (`$WORK/.kernel-track`, 6.18), and nothing checked the result against the intended track. A person spotted it
  before packaging; it cost 25 minutes. The other stateful paths had the same weakness: step markers that meant
  "ran once" (a `git pull` with new patches skipped `source`/`build` and re-staged the old kernel), no record of which
  commit a tree came from, packaging that trusted file times, both tracks sharing one release folder and log names.
- **Change** (supersedes PR #66, which only printed a note): every check now fails hard.
  - The track must be named (`KERNEL_TRACK=7` or `6.18`) for every step that builds, fetches, stages or packages a
    kernel; the remembered track is only used by `setup.sh check` and `npu`. `package-release.sh` refuses even the
    default. Staging a different track than the installed one needs `FORCE=1`.
  - Each kernel tree carries a stamp (`scripts/lib-guard.sh`): track, version, repo commit, dirty flag, a hash of
    every kernel input (patches incl. untracked ones, `kernel.conf`, DTS, the source script), the linux-sky1 commit,
    and after the build the Image and `.config` hashes. Build, stage and package check it.
  - `02-fetch-patch.sh` checks the tarball's Makefile version and refuses an edited linux-sky1; `03-build.sh` checks
    `kernel.release`, the Image's `Linux version` string and a module's `vermagic`.
  - `setup.sh` skips a step only when it is done for the current inputs (stage/default record the Image installed).
  - `package-release.sh` needs a clean checkout at the tree's commit (and `EXPECT_COMMIT`), writes
    `$WORK/release-<track>/` with a MANIFEST, and records `track`, `tag`, full `commit`, `dirty` and `inputs` in
    BUILDINFO. `package-deb.sh` checks the tag format, the Image version and the BUILDINFO track.
  - New `scripts/assemble-release.sh` (combines the tracks, one commit, one NPU package) and
    `scripts/verify-release.sh` (the exact asset list per track, `SHA256SUMS`, BUILDINFO, deb Package/Version, the
    same Image in tarball and .deb, source version; `--download` checks a published release).
  - Build logs are per kernel (`$WORK/build-<KV>.log`, `patch-<KV>.log`); `bench/stability.sh` names its track.
  - Tests: `tests/run.sh` (track resolution and the incident itself, tree stamps, `setup.sh` staleness, and the
    package/assemble/verify chain on stub kernels for both tracks, with every way a wrong asset could get in).
    GitHub Actions runs it and `shellcheck` on every PR (`.github/workflows/ci.yml`).
  - The procedure: `docs/RELEASE-PROCESS.md`. Not used for v2026.11.29 (built from main before this change).
- For users: once a kernel is installed, `setup.sh` steps other than `check` and `npu` need `KERNEL_TRACK=...` again,
  and a tree made before this change is remade once (it has no stamp).
## 2026-11-29: the boot confirm survives a quick reboot (`sky1-grubenv`)

Fixes the open item "`sky1_pending` still set after a confirmed boot". In the v2026.11.29 6.18 release test, two
warm reboots made about 90 s after a confirmed boot fell back to Armbian (and two made about 30 s after boot on
2026-11-24, on kernel 7): GRUB still saw `sky1_pending=1`.
- **Cause:** the boot report confirmed with `grub-editenv - set sky1_pending=0`, which writes a new file and renames
  it over the old one, with no sync. Root is ext4 mounted `commit=120`, so the new inode and directory entry stay in
  memory and the journal for up to two minutes. GRUB reads grubenv with its own ext4 driver, which does not replay
  the journal, so until then it sees the old file, with its own `sky1_pending=1` still in it. Reproduced on a
  loop-mounted ext4 image (`commit=120`) by reading the file the way GRUB does (`debugfs -D`, raw disk, no journal
  replay): after the old confirm Linux reads 0 and the disk still says 1.
- **Fix:** new `scripts/grubenv.sh`, installed as `/usr/local/sbin/sky1-grubenv`. It rewrites the 1024-byte block
  in place (same inode and blocks that GRUB's `save_env` writes), fsyncs it, checks it by reading the disk past the
  page cache, and forces an ext4 journal checkpoint (`EXT4_IOC_CHECKPOINT`), which also lands any earlier
  `grub-editenv` rename. On the image, GRUB's view shows 0 straight after the new confirm.
- **New `sky1-boot-confirm.service`** (default boots only) confirms the boot, no longer behind the boot report's
  180 s network wait, and flushes grubenv again when it is stopped at reboot or poweroff (it is ordered after
  `local-fs.target`, so this happens before `/` is remounted read-only). The boot report and `nic-power.sh` confirm
  through `sky1-grubenv` too; `install.sh` (`default`, `undefault`, `arm`, `disarm`) edits grubenv only through it
  (`arm` sets `next_entry` itself instead of `grub-reboot`). Both tracks and both kernel .debs ship it; purge
  removes it.
- **Tests:** `tests/test-grubenv.sh` (format, in-place edits, refusals, confirm by boot mode, wiring, and the ext4
  reproduction when run as root), run by `tests/run.sh` and CI.
- **Board, 6.18.64 deb:** 5 of 5 warm reboots each at 30, 60 and 150 s after boot stayed on sky1, and 2 of 2
  `reboot -f` at 30 s. The negative check passed too: with `sky1-boot-confirm` and `sky1-boot-report`
  disabled, the boot came up with `sky1_pending=1` left set and the next one fell back to Armbian with
  `sky1_failed=1`. (`systemctl mask` cannot be used: the units are files in `/etc/systemd/system`.)
- **Kernel 7, first run:** 1 of 8 boots logged "sky1_pending is still not 0" from the confirm (the boot report's
  later confirm cleared it, and the next reboot stayed on sky1). Cause: Ubuntu's `grub-common.service` and
  `grub-initrd-fallback.service` run `grub-editenv` (read, modify, rename, no lock) at every boot. One that reads
  grubenv before my write and renames after it puts its stale `sky1_pending=1` back. Confirmed from that
  boot's journal: `grub-initrd-fallback` started at 11:35:39.588, the confirm at .666, the confirm's check failed at
  .828 and `grub-initrd-fallback` finished at .834 (`grub-common` did not run that boot). Fix: the confirm unit runs
  after those two; `confirm` re-checks after each write, both through Linux and on the raw disk the way GRUB reads
  it (`sky1-grubenv rawget`, `debugfs -D`), and retries up to 5 times, logging when the inode changed under it;
  `ExecStop` runs `confirm` again at reboot. Tests reproduce the race with a stale rename after the write.
- **Board helper `tools/reboot-cycle.sh`** (`sky1-reboot-cycle.service`, enabled only while a cycle runs):
  `sudo tools/reboot-cycle.sh start <N> <uptime-s> [clean|force|hard]` reboots N times, each at that uptime (SSH
  comes up only about 40 s after boot on kernel 7, too late for a 30 s test from outside). Every boot and reboot is
  logged to `/var/log/sky1-reboot-cycle.log` with the kernel, the confirm's state and the marks as Linux and GRUB see
  them; a fallback stops the cycle. Shipped in the kernel .debs under `/usr/share/orangepi6/tools/`.
- **Kernel 7 board run at `ac7f5d9`** with `tools/reboot-cycle.sh`: 10 of 10 reboots at 20 s, 9 at 30 s (4, then 5 of
  5 on a rerun), 5 of 5 at 150 s and 3 of 3 forced (`reboot -f`) at 30 s came back on sky1. `sky1-boot-confirm` never
  failed and never needed a retry, and every reboot logged `sky1_pending=0` both through Linux and on the raw disk.
  The only fallbacks were 2 boots where the NVMe SSD failed to probe (a separate bug), and the fallback handled
  them as designed.
- **6.18 re-run at `ac7f5d9`:** 5 of 5 reboots at 20 s and 5 of 5 at 30 s, no confirm failure or retry. Board testing
  is complete on both tracks.

## 2026-11-29: INSTALL: re-running setup.sh after the build hardening

- INSTALL step 4 now says what a re-run skips (only steps done for the same inputs) and that a board with a sky1
  kernel installed needs `KERNEL_TRACK` named for every step except `check` and `npu` (PR #67).

## 2026-11-29: NVMe probe timeout after a warm reboot; the crash on a Radxa O6N

- On 7.3.5 (v2026.11.29), about 1 in 40 warm reboots failed the NVMe probe (`I/O QID 0 timeout, disable controller`,
  error -4); the boot fallback recovered to Armbian's kernel. README known issue and STATUS item added; under
  investigation.
- cixtech/bios#7: a Radxa Orion O6N owner reproduced the full-load crash with an int8 `llama-bench` on the A720 cores
  at 2.3 GHz and above, on Radxa firmware 1.3.3, whose CPU rail table matches my 20261019. So the fault is not
  specific to this board, and 20261118's fix is probably not in the guard bands. `bench/CRASH-ANALYSIS.md` and
  STATUS updated; the same load on 20261118 is next.

## 2026-11-29: what firmware 20261118 changed

- Diff of the two `bios_v1.0.bin` images: the CPU rail table, the OPP tables, BL2, BL31, OP-TEE, ACPI, DT and the
  UEFI drivers are unchanged. The PM firmware was rebuilt from a `fix_pwr_bind` branch and adds a voltage-regulator
  retry on a bad read-back; the SPT power/thermal limiter is now enabled (32 W fast, 28 W slow, 90 C); the fan
  tables changed. Either the retry is the fix or the limiter throttles the big cores; the next test measures their
  clock under load. Details: `bench/CRASH-ANALYSIS.md`.

## 2026-11-29: findings write-up: firmware diff, boot fallback, NVMe hang

- New `bench/FIRMWARE-20261118-DIFF.md`: offsets and strings of the 20261019 vs 20261118 comparison (PM firmware
  `fix_pwr_bind` rebuild with a VR retry; SPT limiter 32/28 W, 90 C enabled; rail and OPP tables unchanged), the two
  explanations, the Radxa O6N reproduction and the pending tests. `CRASH-ANALYSIS.md` now summarises and links it.
- Boot fallback root cause documented (README known issue, STATUS): `grub-editenv`'s rename not yet on disk under
  ext4 `commit=120` when GRUB reads grubenv, plus an unlocked race with `grub-initrd-fallback.service` (timings from
  the failing boot). Seen on both tracks. Fix pending in PR #68.
- NVMe warm-reboot timeout analysis (README, STATUS): the NV3 never completes Set Features (HMB) after a warm reset;
  admin timeout with CSTS=0x1, CQ polled. Mitigation pending in PR #71.
- NPU numbers (7.3.5 655-692 runs/s, 6.18.64 555-590 runs/s, 500-run benches) were already in README and
  `docs/npu.md` (PR #65); unchanged.

## 2026-11-29: NVMe warm-reboot hang: root cause

- Confirmed: the sky1 PCIe probe asserts PERST# on the NVMe controller the firmware left running, with no NVMe
  shutdown first, so every sky1 boot adds 1 to the drive's SMART Unsafe Shutdowns (Armbian kernel boots add 0;
  446 in total). About 2% of boots on both tracks then take 17-19 s to come ready, and some hang on Set Features
  (HMB): 3 of about 60 warm reboots on 7.3.5. README known issue and STATUS updated; the fix (clean shutdown before
  the reset, plus the initramfs retry) is in PR #71, board test in progress.

## 2026-11-29: quick-reboot fallback fixed on main

- PR #68 merged: README known issue now says fixed on main (v2026.11.29 and earlier still affected) and STATUS marks
  the fix done; it ships in the next release.

## 2026-11-29: upstream status; NVMe fix not ready

- armbian/build#11597 opened: the 21 CIX patches plus the DisplayPort no-sink fix for Armbian's 6.18 `current`.
  STATUS has a new "Upstream submissions" section listing every open and merged upstream item.
- PR #71's first NVMe fix panicked 7.3.5 with an SError at probe on the board; it is being reworked. README and
  STATUS no longer describe it as a fix.

## 2026-11-29: the O6N crash load on firmware 20261118

- The `llama-bench` load that resets a Radxa O6N in about 15 s (cixtech/bios#7; int8 KleidiAI, Qwen3-4B Q4_K_M, 8
  A720 threads) ran clean 3 times back to back on 20261118, 7.3.5, uncapped: about 17 minutes, pp512 47.2-47.3
  t/s, no reset or kernel error, CPU peak 64 °C.
- Delivered clocks from the CPPC counters were 98-100% of max on every cluster (cpu0 2.599, cpu6 2.277, cpu8 2.159,
  cpu10 2.500 GHz), so the new power limiter is not throttling; the PM firmware's VR retry is the likely fix. No
  20261019 control on this load yet. `bench/FIRMWARE-20261118-DIFF.md`, `CRASH-ANALYSIS.md` and STATUS updated.

## 2026-11-29: review fixes for the CIX RTC, cpuinfo and HDMI bridge code (both tracks)

A code review of the same CIX patches in Armbian (armbian/build #11597) found bugs that are in my copies too. New
patches, applied after the CIX ones so those stay identical to cixtech/cix-linux-main:
- `rtc: rx8900` (6.18 `post/0047`, 7.3 `0094`): `RTC_DRV_RX8900` is a bool with no I2C dependency (a kernel with
  `I2C=m` failed to link), so it now depends on `I2C=y`. The work item is always set up and cancelled on unbind (suspend
  flushed it even without an IRQ, and a queued work could run after unbind). The raw register-write ioctl needs
  `CAP_SYS_TIME`.
- `arm64: cix: model name` (6.18 `post/0048`, 7.3 `0095`): falls back to "UNKNOWN-CPU" when the firmware has no
  processor name (it started as "Version", so the fallback was never used), and checks the SMBIOS type 4 record length.
- `drm/cix: dptx` (6.18 `post/0049`, 7.3 `0096`): a DP-to-HDMI bridge GPIO that isn't ready yet now defers the probe
  instead of leaving the bridge undriven. My hand port of CIX 0047 (6.18 `post/0043`) already had the suspend/resume
  code in the right place; the Armbian copy did not, and is fixed in that PR.
- Not changed (vendor code, reported upstream instead): RTC alarm/wake and suspend paths, which this board doesn't use.
- Both tracks apply strictly; the touched objects build with no warnings (clang, arm64, Sky1 configs). No board test:
  timekeeping and the model name are unchanged on this board, which has I2C built in and the RTC IRQ wired.

## 2026-11-29: NVMe missing after about 1 in 40 warm reboots: retry in the initramfs (both tracks)

- Seen on 7.3.5 (v2026.11.29): the Kingston NV3 never answered the Set Features (Host Memory Buffer) command at probe,
  the 60 s admin timeout disabled it (CSTS=0x1, shutdown not finished), probe failed with -4, and the boot fell back to
  Armbian. A second one the same day (2 of about 70 warm reboots, both 7.3.5) took 17 s from "enabling device" to
  the HMB, a sign the drive (SNV3S1000G, fw P3IR3A27) was recovering from an unclean stop. Analysis:
  `docs/nvme-warm-reboot.md`, test plan `docs/nvme-warm-reboot-board-test.md`. 6.18 not yet known.
- Mitigation, not a root-cause fix: `initramfs/sky1-nvme-retry` (local-block) binds the driver again after a failed
  probe, at most twice, admin timeout 15 s per attempt; the second attempt adds an FLR (if the drive has one) and
  turns the HMB off for that boot. `rootdelay=180` on the sky1 command line keeps the initramfs waiting long enough.
  Kernel patch 7.3 `0097` / 6.18.64 `post/0050` makes `nvme.max_host_mem_size_mb` writable for that. `install.sh
  verify` checks the retry is in the initrd; new test `tests/test-nvme-retry.sh`; CI shellchecks `initramfs/`.
- Root cause (confirmed by the counter): every sky1 boot stops the drive uncleanly. SMART "Unsafe Shutdowns" +1 on each
  of 10 sky1 -> sky1 reboots and on Armbian -> sky1, unchanged on sky1 -> Armbian and Armbian -> Armbian. The firmware leaves the NVMe controller enabled and the sky1 probe asserts PERST# and resets the
  PCIe controller without shutting it down. Fix: 7.3 `0099` / 6.18.64 `post/0052` shut that controller down (CC.SHN)
  before the probe resets it (ACPI only, `sky1_pcie_nvme_handoff=0` to turn off); 7.3 `0098` / 6.18.64 `post/0051` log
  the result of `nvme_shutdown()` at every reboot. Both compile (clang, W=1) on both trees.
  The first version panicked at boot (SError reading the registers of a controller the firmware left in reset); the
  hand-off now runs in `sky1_pcie_really_probe()`. The second (`5880a81`) booted but skipped silently (counter still
  +1); the gate is now the RCSU LTSSM alone (L0-L1) and every decision is logged at warning level. `install.sh`
  one-shot test entries now log to the debug UART too (`console=ttyAMA2,115200`, earlycon).
- Third version (`cfa3e5d`): the NVMe port's link was already down (LTSSM 0) when the hand-off ran, the reboot-side
  shutdown is clean (220 ms), and a sky1 boot adds 2 SMART power cycles and 1 unsafe shutdown (Armbian: 1 and 0). Under
  ACPI the driver has no regulators; the platform core powers the root complex node off (ACPI D3) on every failed or
  deferred probe. 7.3 `0100` / 6.18.64 `post/0053` keep the firmware's power across a failed probe under ACPI
  (`sky1_pcie_keep_power=0` to turn off) and log a "link trace" (PERST#, RCSU status and LTSSM, ACPI power state) at
  each probe step (`sky1_pcie_link_trace=0` to turn off).
- Board result for `d95bb8c`: no deferral, node not ACPI power-manageable, and pcie.2 is already at LTSSM 0 at the first
  line of `sky1_pcie_probe()`; the x4 PHY (`CIXH2023:00`) probed 0.16 s before. 7.3 `0101` / 6.18.64 `post/0054` poll
  the RCSU LTSSM from the ACPI scan to each controller's probe and log every change (`sky1_pcie_link_poll=0` to turn
  off), with markers from the PHY driver.
- Board result for `01cd055`: the firmware hands over the NVMe link in L0; it drops at 5.167 s, 4 ms after the
  cix-pcie-phy devices bind and before the sky1 probe. 7.3 `0102` / 6.18.64 `post/0055` do the NVMe hand-off at the
  ACPI scan (subsys_initcall_sync), while the link is still up; the probe-time one stays as a fallback.
  First board run (`0be859f`): skipped, "BAR 0x60000000 outside the bridge windows"; the windows are now all `_CRS`
  memory address-space descriptors (not only producer-marked ones), and the `_CRS` is logged.
  Second run (`3fe7201`): the firmware's BAR0 is at 0x60000000, in the 1 MB `_CRS` range below the windows; the scan
  hand-off now accepts that range, after checking the NVMe version register.
  Third run (`666b7f9`): the scan hand-off shut the NVMe down (48 ms, then 20 ms); the probe-time pass aborted once on a
  NIC port (synchronous external abort, panic) and is removed.
- Board result for `215ffb1` (k7): passes. unsafe_shutdowns flat over 6 boots (458), +1 with the hand-off off;
  shutdowns 20-288 ms. 6.18 boot, 50-reboot cycles and the forced retry still to run.
- 6.18 gate: the hand-off passed; the forced retry worked but only after the 180 s root delay, because Ubuntu's
  initramfs waits in `wait-for-root` before it runs local-block scripts. The retry now also runs as a background
  watcher started from local-top (`sky1-nvme-retry watch`, lock shared with the local-block fallback); new tests.
- Board test still pending: 6.18 boot, warm-reboot cycles on both kernels, the forced retry with
  `sky1_nvme_retry=test`.

## 2026-11-29: STATUS: review fixes from armbian/build #11597

- STATUS's upstream section notes the PR #78 review fixes (on main, build-tested, not yet board-tested) and that the
  Armbian push waits on me; open item added for their boot test.

## 2026-11-29: NVMe fix v2 finding; SPI flash recovery note

- PR #71 v2 (renumbered 7.3 `0097`-`0099`, 6.18 `post/0050`-`0052`) boots, but the NVMe port's link (pcie.2) is
  already down (LTSSM 0, DETECT_QUIET, PERST# released) by the time the driver probes, while the NIC ports stay in
  L0; something earlier in my boot drops it, so the clean hand-off can't run. Unsafe Shutdowns still +1 per sky1
  boot. STATUS updated; an instrumented build is next.
- New `bench/SPI-FLASH-RECOVERY.md`: the firmware flash (1.8 V W25Q64JW-family SOIC-8, `JSPI1`, one copy, no recovery
  mode) and how to reprogram it with a CH341A plus a 1.8 V adapter (not yet tried). The test of HeyMeco's community
  firmware image (old 20261019 PM firmware) waits for that programmer. Read-only baseline on 20261118 recorded: no
  TPM2 table, MSFT0101 present with no driver.

## 2026-11-29: NVMe link drop: PHY probe suspected

- Instrumented PR #71 build: the NVMe port pcie.2 is already in DETECT_QUIET (LTSSM 0) at `sky1_pcie_probe` entry,
  with no deferral, so the link drops before my controller probe. Prime suspect: the `cix-pcie-phy` probe of
  `CIXH2023:00` at about 3.52 s resetting the lanes. Next: trace at PHY probe entry. STATUS updated.

## 2026-11-29: NVMe link drop: PHY probe only a timing suspect

- Correction to the entry above: the `cix-pcie-phy` probe writes no PHY register (its init sequence runs at
  `phy_power_on`, 3.68 s, after the hand-off point), so it is a suspect by timing only. A read-only link-poll patch
  (7.3 `0101`, 6.18 `post/0054`, in PR #71) will show whether the link is lost before Linux's ACPI scan (firmware)
  or during boot. STATUS updated.

## 2026-11-29: NVMe link drop follows the PCIe PHY bind

- Link poll on the board (PR #71 build): the firmware hands over a live link (pcie.2 in L0 at the ACPI scan, 0.156 s,
  and still up later), so the firmware is ruled out. The link drops to LTSSM 11 (RECOVERY_RCVRLOCK) about 4 ms
  after `cix-pcie-phy` binds `CIXH2023:00` (5.163 s). The PHY probe writes no register, so the suspect is what the
  bind brings with it (power domain or ACPI power, clocks, reset). Corrects the "timing only" note above. STATUS
  updated.

## 2026-11-29: NVMe hand-off moved to ACPI scan time (in progress)

- PR #71 now shuts the firmware's NVMe controller down at ACPI scan time, while its link is still up: 20-48 ms at
  about 0.22 s, and the enable-to-HMB gap fell from about 0.4-0.5 s to 8 ms. The probe-time hand-off hit an
  intermittent synchronous external abort on a NIC port once and is being removed. Not yet a fix: waiting on the
  clean-reboot Unsafe Shutdowns counts. STATUS updated.

## 2026-11-29: cixtech/bios#7 follow-up

- Posted the 20261118 `llama-bench` result on cixtech/bios#7 and asked CIX to confirm the VR retry is the fix and
  whether O6/O6N firmware gets it. STATUS upstream section updated.

## 2026-11-29: NVMe hand-off confirmed on 7.3.5

- PR #71 at `215ffb1` (probe-time path removed after it crashed 2 of about 5 boots on `666b7f9`): one-shot boot
  clean, 5 warm reboots with SMART Unsafe Shutdowns flat at 458, and the A/B with the hand-off off added 1 (459),
  flat again with it on. Shutdown 20-288 ms. Confirmed as the fix on 7.3.5; 6.18.64, the 50-reboot cycles and the
  forced retry are next. README and STATUS updated.

## 2026-11-29: NVMe link drop: shared reset suspected

- The PHY probe itself writes no hardware register, but binding the PHY lets the NIC ports probe, and their bring-up
  asserts PERST#, pulses the controller reset and resets the PHY. Leading suspect for the SSD link dropping into
  recovery: a reset or power bit shared with those ports. Diagnostic markers queued for the board. STATUS updated.

## 2026-11-29: NVMe link drop: reset lines 51-60

- Diagnostic build #12: reset lines 51-60 (reset controller register 0x408, bits 0-9) are asserted in pairs right
  after the PHY probes; the NVMe port pcie.2 leaves L0 2.5 ms later. The consumer that asserts them is next to
  find. Unsafe Shutdowns flat at 459. STATUS updated.

## 2026-11-29: armbian/build #11597: patch splitter issue

- Armbian's patch splitter treats a body line starting with "From " as an mbox separator, so it breaks
  `cix-6.18/0047-drm-cix-fix-hdmi-str.patch` in #11597. A reworded patch is being prepared. STATUS updated.

## 2026-11-29: NVMe link drop: the reset burst is the USB PHYs

- Reset ids 51-60 are USB PHY resets: 51-58 from `cix-usbdp` (`CIXH2033`, PHY0-3 at probe), 59-60 from `cix-usb3`
  (`CIXH2034`, end of probe). Theory: a reference clock or PLL shared with the NVMe PHY; a blacklist A/B test is
  next. STATUS updated.

## 2026-11-29: armbian/build #11597 kernel hangs at boot

- The #11597 build (`6.18.65-current-cix-p1`) hangs right after `CPU features: detected: Branch Target
  Identification` (0.007 s) on firmware 20261118; stock Armbian 6.18.45 and my 6.18.64 boot. Under
  investigation. Installing it made `update-grub` put it at entry 0, the sky1 fallback slot. The `From ` line fix
  for 0047 is ready to push. STATUS updated.

## 2026-11-29: correction: the VR retry is not the crash fix on its own

- On cixtech/bios#7 the O6N owner showed that Radxa firmware 1.3.3 (a May 2026 `cix_trunk` build) already has the
  `VR retry` string, and the O6N still resets. So the earlier "VR retry is the likely fix" no longer holds. Still
  true: 20261019 lacks it, 20261118 has it and runs clean; the SPT limiter is enabled on 20261118 but not
  throttling. What in 20261118 fixes the fault is open again. Firmware diff doc, `CRASH-ANALYSIS.md` and STATUS
  corrected.

## 2026-11-29: armbian/build #11597: correction on the 6.18.65 hang; 0047 fix pushed

- The 0.007 s stop was the console handover, not the hang: with debug console options 6.18.65 boots to `Freeing
  unused kernel memory` (40.2 s), then a hard LOCKUP on cpu 0 at 49 s after userspace starts. Backtrace pending.
- The reworded 0047 patch (no body line starting with "From ") was pushed to #11597 with an explanatory comment.
  STATUS updated.

## 2026-11-29: armbian/build #11597 lockup: clk_disable_unused

- Root cause of the 6.18.65 lockup at about 49 s: with `scmi-clocks` bound under ACPI and no clock consumers,
  `clk_disable_unused` gates live DDR, CI-700, DSU and CPU PLL clocks. `clk_ignore_unused` boots to login; my
  kernels always pass it (`scripts/install.sh`). Fix proposal for #11597 being drafted. STATUS updated.

## 2026-11-29: correction: the armbian/build #11597 kernel is not at fault

- The 6.18.65 lockup came from my test GRUB entry, which dropped `clk_ignore_unused` (and everything else after
  `loglevel=3`); Armbian's `cix-p1.conf` already passes it. The previous entry's "root cause in the kernel" is
  wrong. The underlying fragility (SCMI clocks gated with no ACPI consumers) is real on both tracks; a fix marking
  ACPI SCMI clocks `CLK_IGNORE_UNUSED` (cix-6.18 `2011`, cix-7.3 `4021`) is drafted, boots pending. STATUS corrected.

## 2026-11-29: NVMe link drop: either USB PHY driver triggers it

- Blacklist A/B: the pcie.2 link drop follows either USB PHY driver's reset writes to register 0x408 by about 2.3 ms
  (ids 51-58 usbdp, 59-60 usb3). Likely a side effect of the shared reset register. The PR #71 hand-off keeps the
  SSD safe regardless. STATUS updated.

## 2026-11-29: armbian/build #11597 kernel boots to login

- Confirmed: with Armbian's full cix-p1 command line, `6.18.65-current-cix-p1` boots to login on the board. The
  lockup was only from my test entry inheriting the generic image's `/etc/default/grub` (no `clk_ignore_unused`).
  Test kernel removed afterwards. STATUS updated.

## 2026-11-29: NVMe hand-off passes on 6.18.64

- PR #71 on 6.18.64: default boot clean (Unsafe Shutdowns flat at 461) and forced retry passed. The retry first sat
  out the whole `rootdelay=180` because Ubuntu's wait-for-root runs before `local-block`; `b0cdda8` starts a
  background watcher from `local-top` instead. 50-reboot cycles running. STATUS updated.

## 2026-11-30: rare SMMU wedge during the 6.18.64 reboot cycles

- Reboot 6 of 50 on 6.18.64 (PR #71 build): SMMU `CMD_SYNC` timeouts from 1.56 s on the stream table setup for the
  Ethernet slot (0000:60:00.0), then the NVMe probe failed and the boot fell back to Armbian. Likely pre-existing
  and not from the hand-off; first time in about 66 MB of serial history. Suspected trigger (unproven): the
  USB-PHY-induced link drop plus CIX's ATS override. STATUS updated.

## 2026-11-29: NVMe 6.18 reboot cycle: one fallback from a stuck SMMU command queue

- Boot 6 of the 6.18 50-reboot cycle (PR #71) fell back to Armbian. The scan hand-off worked (drive shut down in
  16 ms at 0.64 s), but from 1.56 s `arm-smmu-v3.0` stopped consuming commands (`CMD_SYNC timeout`, hwcons stuck at
  7, every second until the reboot); no translation entry could be installed, so the NVMe's DMA went to unmapped
  addresses, its probe failed and both retries failed too. Not seen in any earlier serial log. Assessed as not
  caused by the hand-off (it runs before the SMMU probe and sends it nothing; the first stuck sync came while
  attaching pcie.3's root port, about 7 ms before pcie.2 re-trained after the USB PHY reset). The retry only ran
  attempt 1 because the old local-block path waited for the 180 s root delay; the watcher in `b0cdda8` would run both
  attempts, but an SMMU in this state needs a reboot. Diagnostic patch on branch `diag/smmu-cmdq-dump` (7.3 `0199`,
  6.18.64 `post/0199`, not for merge) dumps the stuck queue entries and error registers on the next occurrence.

## 2026-11-29: NVMe 6.18 reboot cycle: link-poll use-after-free fixed

- Boot 19 of the restarted 6.18 cycle fell back to Armbian with a panic: the link-poll kthread (7.3 `0101`,
  6.18.64 `post/0054`) returns by itself once every port has probed, and the later `kthread_stop()` at
  late_initcall_sync then ran on a reaped, freed task (`refcount_t: addition on 0; use-after-free`, Oops in
  `kthread_stop`). About 1 boot in 25. New 7.3 `0103` / 6.18.64 `post/0056`: the thread now holds a task reference
  from creation until after `kthread_stop()`, and waits for `kthread_should_stop()` instead of returning.

## 2026-11-30: link-poll use-after-free found in the 6.18.64 gate

- PR #71's diagnostic link-poll kthread had a use-after-free (panic about 1 in 25 boots; fallback at reboot 19 of
  the 6.18.64 cycle). Fixed in `382ae75` (7.3 `0103`, 6.18 `post/0056`); full re-gate on the board. STATUS updated.

## 2026-11-30: SMMU stall is specific to PR #71 on 6.18.64; PR on hold

- 3 SMMU stalls in about 85 PR #71 boots on 6.18.64, none in 118 earlier 6.18.64 boots or 190 7.3.5 boots. The
  command-queue dump: waiting on `CMD_SYNC` after `CFGI_CD` for the NIC (SID 0x3000), MSI-poll completion, no error.
  Next: cycles with PR #71's early-boot switches off, then with `arm_smmu_v3.disable_msipolling=1`. PR #71 on hold.
  README and STATUS updated.

## 2026-11-30: upstream SIS_UTIL fix

- Chen Yu's final scheduler fix for the SIS_UTIL regression (small LLCs scanned as if they had 32 CPUs; Fixes
  61ea17a63719) carries my Reported-by and Tested-by and reviews from Vincent Guittot and Christian Loehle,
  and fixes the regression on the Orange Pi 6 and Radxa O6. It replaces my stop-gap on the 7.3 track (below); 6.18
  doesn't need it. STATUS updated.

## 2026-11-30: 0055 replaced by the upstream SIS_UTIL fix

- `patches/7.3/0055-sched-fair-scan-the-whole-asym-capacity-domain-on-wakeup.patch` (my stop-gap, which removed the
  SIS_UTIL limit from `select_idle_capacity()`) is replaced by Chen Yu's
  `0055-sched-fair-Expand-SIS_UTIL-scan-depth-for-small-LLC-system.patch`, taken as posted on 2026-11-30
  (https://lore.kernel.org/all/20261130081607.3814336-1-yu.c.chen@intel.com/) with his authorship and trailers. It
  keeps the limit but scales `nr_idle_scan` as if the LLC had at least 32 CPUs, capped at the LLC size; on this
  board's 12-CPU LLC the scan covers the whole domain up to about 65% utilization. It applies unchanged to v7.3.5.
- Measured with the 2026-11-27 posting on 7.3.5 without the stop-gap (llama-bench pp512/tg128): 121.7/35.8 tok/s, 121.8/35.7 with SIS_UTIL off;
  stop-gap 121.7/35.7; stock 7.3.5 109.2/30.0; 6.18 123.5/36.5. Chen Yu's idle-CPU-floor follow-up made no further
  difference here (121.6/35.8) and is not carried.
- 6.18 track: not added. 6.18 doesn't have `61ea17a63719`, so `select_idle_capacity()` already scans the whole
  domain; the patch would only change `select_idle_cpu()`, which this board doesn't use for wakeups.
- Not yet in tip/sched/core or mainline. Drop `0055` at the first 7.3.y that carries it. Armbian's `cix-7.3` set
  and cixtech/cix-linux-main#105 still carry the stop-gap (as 4017); they can switch to this patch.
- Board check due on the next 7.3.5 build: `bench/cpu-diag.sh` base should stay about 121.7/35.7 (passed, see
  below).

## 2026-11-30: board check of the upstream SIS_UTIL fix (PR #102)

- 7.3.5 built with the new `0055` (Chen Yu's fix as posted on 2026-11-30) passed on the board. `bench/cpu-diag.sh`
  llama-bench pp512/tg128 in tok/s: base 121.99/35.59, matching the 121.7/35.7 baseline; nollc 121.64/35.72, noeas
  121.63/35.83, perf 124.83/36.53, pin-big 121.72/35.64.
- `docs/KERNEL-7.md` and `docs/kernel7-cpu-scheduling.md` updated with the result.

## 2026-11-30: boot logger stalled boots for minutes (klibc dd does not seek)

- Boots on v2026.11.29 (and `main`) could stall for minutes in the initramfs. The boot logger wrote its raw area
  with the initramfs `dd`, which is klibc's, and klibc `dd` implements `seek=`/`skip=` by reading through the disk.
  The installer had put the area about 909 GiB into a 1 TB NVMe, so the final dump took 3.8 s to 238 s and the
  start dump never finished. GNU `dd`, or a small `skip=`, takes 0.04 s.
- Fix: the initramfs hook now ships a busybox whose `dd` seeks (at `/usr/lib/sky1/busybox`, clear of the
  initramfs-tools one), and the logger uses it (or GNU `dd` on Armbian). With only klibc `dd` it writes nothing
  and says so in the kernel log instead of stalling. A dump that takes over 5 s logs a warning with its time, and
  a slow writer stops the 2 s loop. `busybox` added to the package dependencies and to `setup.sh`.
- `install.sh verify` checks the initrd carries that busybox and times a self-test write 1 TiB into a sparse
  file (20 s limit). New `tests/test-bootlog.sh` covers GNU dd, busybox dd, klibc-only and the slow-dump warning.
  STATUS updated.
- Board check (2026-11-30, PR #103 build): `install.sh verify`'s 1 TiB self-test passed, and the boot finished its
  initramfs in 2.85 s with a fresh boot log, against about 4 minutes per boot before. Merged as `f9d22d6`; ships in
  the next release. README known issue added.

## 2026-12-01: PR #71 SMMU stall traced to the NVMe hand-off; quiesce fix

- The rare 6.18.64 SMMU `CMD_SYNC` stall happens only with PR #71's NVMe start-up hand-off on: 0 stalls in 45 boots
  with it off, 8 in about 280 with it on. Turning off ATS or the PERST# change made no difference.
- Fix on PR #71 (branch at `82606a1`): fully quiesce the SSD after the hand-off (`quiesce=3`). 85 of 85 reboots clean
  on 6.18.64; Unsafe Shutdowns rose by 1 over the run, not attributable to a boot.
- Final gate in progress: 50 reboots on each kernel plus the forced-retry test. STATUS and README updated.

## 2026-12-01: SIS_UTIL fix tested on a large server

- K Prateek Nayak (AMD) tested Chen Yu's SIS_UTIL small-LLC fix on a 2x128-core (256-thread) Zen4c server
  (hackbench, tbench, stream, netperf, schbench) and gave a Tested-by. The stable results are neutral or better, and
  the negative data points sit within run-to-run variation, so the larger-system side shows no regression. STATUS
  updated.

## 2026-12-01: NVMe warm-reboot fix (PR #71) passes its final gate and is merged

- Final gate at `82606a1`, on both 7.3.5 and 6.18.64: clean default boot and 50 of 50 warm reboots with no
  `CMD_SYNC` timeout, UAF, Oops or fallback. Hand-off 52 ms on 6.18.64 and 20 ms on 7.3.5; the 6.18.64 forced retry
  recovered in about 1.1 s; the 7.3.5 boot log's final uptime was 3.23 s. Unsafe Shutdowns stayed flat over each run (597, later
  599). 6.18.64 with the quiesce (`quiesce=3`) stands at 135 of 135 clean boots.
- Merged to main as `421df9f` (both tracks: scan-time hand-off, quiesce, initramfs retry); CI green. It ships in
  the next release. The link-poll and link-trace diagnostics can be dropped later. STATUS and README updated.

## 2026-12-01: NVMe warm-reboot fix posted upstream

- The NVMe hand-off fix (PR #71 here) is posted to CIX as cixtech/cix-linux-main#106
  (https://github.com/cixtech/cix-linux-main/pull/106). The same day it went to Armbian as armbian/build#11628 and to
  Sky1-Linux as Sky1-Linux/linux-sky1#49. STATUS updated.

## 2026-12-01: release v2026.12.01 prepared

- Release v2026.12.01 is built from main `c13f345` (kernel inputs as `421df9f`, the PR #71 merge), both tracks,
  7.3.5 and 6.18.64; no kernel.org bump. It carries everything merged since v2026.11.29 (`4f970b3`): the NVMe
  warm-reboot fix (PR #71: scan-time hand-off, quiesce, initramfs retry; both tracks), the boot fallback fix after a
  quick reboot (PR #68), the boot logger stall fix (PR #103), Chen Yu's upstream SIS_UTIL fix in place of the 7.3
  `0055` stop-gap (PR #102; 6.18 does not need it), the review fixes for the CIX rx8900 RTC, cpuinfo model name and
  DP-HDMI bridge GPIO (PR #78, both tracks), and the build guardrails (PR #67).
- The NVMe link-trace and link-poll diagnostics (7.3 `0100`/`0101`, 6.18 `post/0053`/`0054`) stay in for this
  release. The later hand-off patches are written on top of them (`0103` fixes the poll thread itself), `0100` also
  keeps the slot powered across a deferred probe, and every board gate of PR #71 ran with them in, so dropping them
  now would ship an untested series. They are listed as a known issue (a few warning lines at boot) and go in a
  later release, together with the upstream single-patch form of the hand-off once it has its own gate.
- This change points `RELEASE_TAG_DEFAULT` at v2026.12.01 for both tracks and updates README, INSTALL, STATUS and
  the NPU and package docs. Merge it only after the release is published (before that `--prebuilt` would 404).
- `scripts/assemble-release.sh` was committed without its executable bit (mode 644), so step 3 of the release
  process failed as written on the board; it is executable now. At the release commit run it with `bash`.
- **Published 2026-12-01 22:23 UTC and marked latest**, 8 assets. `verify-release.sh --download v2026.12.01`:
  VERIFIED, 7 assets, tracks 7 and 6.18, commit `c13f345`, SHA256SUMS
  `c7226c551019a615bc9d37ca2ba185ef3a495eb6086142d878b10f9ed806a1b4`.
- Release board test, both kernels passed. 6.18.64 final: crash reproducer 3 of 3 passed (CPU max 63 C, NVMe
  controller max 65 C with the fan), 3 of 3 quick reboots, and Unsafe Shutdowns flat at 600.

## 2026-12-01: docs audit after the NVMe merge

- STATUS: the superseded probe-time NVMe fix and the scan-time approach are ticked (merged as `421df9f`), and the
  re-run gate marked passed. `docs/nvme-warm-reboot-board-test.md` no longer says PR #68 may be unmerged. Open
  items: the NVMe item also tracks the three upstream PRs.

## 2026-12-01: the O6N resets were its power supply; VR retry back in the running

- On cixtech/bios#7 the Radxa Orion O6N owner found his resets came from his power supply (one 30 W port of a
  multi-port USB-C charger through a 12 V trigger cable). On Radxa's 12 V adapter the O6N runs uncapped at stock clocks
  with no resets (Qwen3-4B 30 runs at 51.6 t/s, gemma-4-26B-A4B clean, 9+ hours up). It is not a second reproduction
  of this board's fault, which failed on 100 W and 65 W supplies and showed Oopses.
- He also found the limiter appears disabled in Radxa 1.3.3 (PMCF at 0x404000, layout shifted about 0x24; the slot
  matching my enable mask is `ff ff ff ff`). His objection to the VR retry is withdrawn, so both the VR retry and the
  limiter remain candidate fixes in 20261118; the A-B-A run on 20261019 is the next test (needs a 1.8 V programmer).
- I replied on cixtech/bios#7 (https://github.com/cixtech/bios/issues/7#issuecomment-7309734333): agreed it is a
  different fault; the A-B-A run on 20261019 waits for a 1.8 V programmer.
- `bench/FIRMWARE-20261118-DIFF.md`, `bench/CRASH-ANALYSIS.md` and STATUS corrected.

## 2026-12-01: board would not power on; recovered after hours unplugged

- After a warm reboot from 6.18.64 the firmware stopped at the UEFI boot-manager stage, and from then on the board
  showed only the blue standby LED with no UART output. The button, outlet cuts, another charger, a 1-minute drain
  with the RTC battery out, and running out of the case with nothing attached did not help.
- After about 9 hours unplugged it booted normally, firmware intact, so SPI flash corruption is ruled out. Likely a
  board-side protection latch (power controller, PMIC or regulator); heat is plausible (NV3 controller 81-82 C in a
  closed aluminium case that morning). New `bench/NO-POWER-ON.md` with a troubleshooting note and case cooling
  advice; README hardware notes updated.

## 2026-12-01: NVMe fix merged in Armbian; another SIS_UTIL Tested-by

- armbian/build#11628 (the NVMe warm-reboot hand-off fix for Armbian's CIX kernels) was approved by igorpecovnik and
  merged into Armbian main. cixtech/cix-linux-main#106 and Sky1-Linux/linux-sky1#49 are still open.
- LKML: Li kunyu tested Chen Yu's SIS_UTIL small-LLC fix on a 384-core Hygon server and gave a Tested-by. Results
  were mostly good, with some hackbench regression on that machine; Chen Yu asked about its LLC size. STATUS updated.

## 2026-12-01: audit of UEFI variable (NVRAM) writes

- The board hung in the firmware's boot manager (`BmAfterConsole`) during a quick reboot test. SPI flash corruption
  was suspected at first and later ruled out (see the no-power-on entry above), but the audit stands. Audit of the repo: nothing here writes UEFI variables. Every sky1 entry boots
  with `efi=noruntime` (the kernel logs "EFI runtime services will be disabled."), the boot confirm and one-shot
  entries use grubenv on the root disk, and pstore is ramoops in RAM. What can still write the flash: the firmware at
  every boot, Armbian's fallback kernel (runtime services on), GRUB package upgrades (`grub-install`), firmware setup.
  See docs/UEFI-NVRAM.md.
- `tools/reboot-cycle.sh` refuses an uptime under 120 s unless `--quick` is given (routine checks no longer use quick
  cycles); its help text no longer prints two lines of code. `tests/test-nvram.sh` keeps `efi=noruntime` on the sky1
  command line and checks no script calls `efibootmgr`, `efivar` or `grub-install`.

## 2026-12-01: empty DisplayPort port no longer floods the console (7.3 `0105`, 6.18 `post/0058`)

- With nothing in the USB-C DisplayPort port (or the monitor's power-only USB-C cable in), HPD reads high and each
  probe and hotplug check printed "failed to do aux transfer (-110)" 7-10 times plus "read dcpd caps failed..." at
  error level before the port was reported disconnected (behaviour since the no-sink fix, `0093` / `post/0046`).
- New patch on both tracks: the driver tracks whether a sink has answered a DPCD read since HPD last went high. Until
  one has, AUX and DPCD-caps failures go to `dev_dbg`; once a sink has answered they stay errors, so link problems
  with a monitor attached are still reported. "HPD high but no sink on AUX ..., reporting disconnected" now prints
  once per HPD-high period, not on every detect.
- Also fixed: `trilin_dp_aux_transfer()` treated a failed AUX command as success when `printk_ratelimit()` suppressed
  the message (the error exit sat inside the ratelimit test), returning the full size with an unfilled buffer.
- Not in v2026.12.01; targets the next release. Developed on branch `fix/dptx-quiet-no-sink-aux` against 6.18.64;
  carried on the kernel bump branch below (the 6.18 patch lives in `patches/6.18.66/post/`), since the board tests
  the two together.
- Board test (2026-12-02, on the 7.3.7/6.18.66 bump builds): passed case A (monitor's power-only USB-C cable in: no
  AUX or DPCD error lines, one "no sink" info line, DP connector disconnected, HDMI fine) and case B (USB-C port
  empty: no DP error lines) on both kernels, and case D (re-plug: one new info line per insert, no errors) on 6.18.66. Case C (a real DP monitor) not run: none available.

## 2026-12-01: kernels bumped to 7.3.7 and 6.18.66

The newest stable kernels when this was prepared were 7.3.7 and 6.18.66, one past the planned 7.3.6/6.18.65.
Every patch now applies exactly on both (7.3: 106 patches; 6.18: the 139 Sky1 patches, 7 of them rebased here, and
52 `post/` patches); the files each fix touches were compiled for arm64 with the track's config, with no warnings.
Both kernels were then built on the board and passed the full release-level board test (2026-12-01/02), including
the fixed-regulator and DP checks; 6.18.66 also showed the HDA pool panic, fixed in the 2026-12-02 entry below.

- Fixed regulators under ACPI (both tracks): stable 7.3.6 and 6.18.65 picked up "regulator: fixed: reject
  incompatible platform devices" (upstream f7396c2dbbc1). It turns away any device without a DT node not named
  `reg-fixed-voltage`, which is every Sky1 fixed regulator: they are ACPI PRP0001 devices. New patches 7.3 `0106` and
  6.18 `post/0059` also accept devices with an ACPI companion, the same check Armbian's `cix-7.3` 0033 carries.
- 7.3 `0018`: only its `fixed.c` context changed (the new `<linux/string.h>` include).
- 7.3 `0047` (SCMI hwmon): 7.3.6 now enables each sensor by its id, which was half of my fix, but still drops a
  sensor whose enable call fails. The Sky1 firmware fails it for every sensor, so `0047` now only keeps the sensor
  (and its thermal zone) when the call fails.
- 6.18 Sky1 `0007` (audio, DSP): 6.18.65 removed the rpmsg "sleepers" logic and keeps TX-complete callbacks on all
  the time, so the CIX DSP quirk no longer needs to keep them on itself; the rebased patch only logs that the quirk
  is active. The rest of its rpmsg changes are unchanged.
- 6.18 `0056` (audio fixes) and Sky1 `0093` (PCIe, also the fwnode fixed regulator): context only.
- `patches/6.18.64/` is now `patches/6.18.66/`; scripts, tests and comments follow.
- Chen Yu's SIS_UTIL fix is not in 7.3.7, so 7.3 `0055` stays.
- The open "add the fixed-regulator ACPI fix" item is done by this change.
- Also carries the quiet no-sink DP fix above (7.3 `0105`, 6.18 `post/0058`), applied exactly on both new
  kernels, so the branch matches what the board is testing.
- Merge this only together with the release that ships these kernels: `setup.sh --prebuilt` looks for a tarball
  named after `KV`, and v2026.12.01 has only 7.3.5 and 6.18.64.

## 2026-12-02: work in progress recorded in STATUS

- New STATUS section for work on branches: the 7.3.7/6.18.66 kernel bump passed its full board tests (with the quiet
  no-sink DisplayPort fix confirmed on both kernels); the HDA boot panic (1 in about 9 boots on 6.18.66; a latent
  bug in all my kernels, where the firmware's HDA DMA region is ordinary RAM and the kernel image can land on it)
  has a CMA-based fix under board test; a patch and script audit (2 high, about 20 medium, about 30 low findings) is
  being fixed; `tools/reboot-cycle.sh stop` misses an already-running cycle service. Details go in each branch's
  own HISTORY entry when it merges.
- STATUS headings brought up to date (NVMe fixed and released; upstream state as of 2026-12-02).
## 2026-12-02: review of the install, build and test scripts

- **Boot logger wrote to the raw disk on trust.** The initrd carried `DEV=/dev/<kernel name>` and an offset and
  wrote up to 8 MiB there every 2 s. A `stage` that stopped between `bootlog-area.sh setup` and `mkinitramfs`, a
  deleted or defragmented log file, a root filesystem copied to another disk, or a second disk taking the kernel
  name would have put dmesg over other data. Now the area's first 4 KiB block is a header with a random id, the
  conf carries the id and the disk's stable id from sysfs (WWID, card id), and the logger finds the disk by that id
  and reads the header back before every write; without it nothing is written (said once in the kernel log).
  `setup` keeps an existing area where it is and zeroes the header before it ever removes the file; the file is
  immutable; `prove` no longer writes. `install.sh verify` runs the check with the initrd's own tools.
- `install.sh stage --prebuilt` left `/lib/modules/<release>` owned by the user who unpacked the tarball; the tree
  is now root's, and `verify` checks it.
- Releases no longer carry the builder's `user@host` (`KBUILD_BUILD_USER/HOST` = `build@orangepi6`) or uid and login
  name in the tarballs (`--owner=0 --group=0 --numeric-owner`); `verify-release.sh` refuses both.
- GRUB: the default entry checks that `linux` and `initrd` load and otherwise marks the boot failed and reloads the
  menu, which boots Armbian (before, GRUB stopped at its menu); kernel, initrd, DTB and `grub.cfg` are replaced by
  rename; `grub-mkconfig` errors are shown; the package's prerm keeps the kernel when the default could not be
  handed back; a separate `/boot` partition is refused. The docs say what a confirmed boot means (userspace up).
- Sources are pinned exactly: `SKY1_COMMIT` is the full commit, and the kernel.org tarball must carry a valid
  signature by the key fingerprint in `kernel.conf` (`gpg --status-fd`, not the signer's name). A failed download
  no longer leaves a partial tarball.
- One board check (`board_problem`: CIX board, RTL8125 present) for `setup.sh`, `install.sh stage`/`default` and
  the `.deb` preinst; `SKY1_FORCE=1` overrides.
- The dead `arm-smmu-v3.disable_bypass=0` is gone from the ACPI entries (SMMUv3 has no such parameter).
- Kernel config: `EFI_VARS_PSTORE` and `EFI_CAPSULE_LOADER` off, so `efi=noruntime` is no longer the only guard
  against NVRAM writes (docs/UEFI-NVRAM.md). Takes effect with the next kernel build.
- NPU: udev rule `60-sky1-npu.rules` makes `/dev/aipu` `root:render 0660`; `setup.sh npu` and `npu-run` say how to
  join the group.
- Boot report, boot log and their confs are 0640 `root:adm`; INSTALL.md says what to redact before posting logs.
- `install.sh` refuses `env.sh` and `netconsole.conf` that others can write, and reads `netconsole.conf` as data.
- Tools: `netconsole-listener.py --bind/--from`; `plug-powercycle.sh` keeps the token off the command line and
  turns the plug back on when interrupted; `plug-watch.ps1` reads `token_file`; `reboot-cycle.sh --quick` has a
  20 s floor.
- `reboot-cycle.sh stop` did not stop the unit already waiting in that boot: it rebooted 150 s later, wrote its
  state back and carried the cycle on (seen on the board, during a kernel build). `stop` now stops the unit, and
  the script re-reads its state under a lock before it saves and before it reboots.
- The kernel packages install `orangepi6-install` (`sudo orangepi6-install default|arm acpi|...`): the bare
  `install.sh` the texts named does not work on a packaged install. `gpu-test.sh` reads the kernel log through
  sudo and no longer reports a clean result when it could not.
- New tests: `test-install.sh`, `test-source-pin.sh`, `test-tools.sh`; `test-bootlog.sh` covers the header and
  disk-id checks and `bootlog-area.sh` on a real ext4 image.
- To confirm on the board: `stage` on an existing install (the area is kept, header written in place), a boot log
  after it, the NVMe WWID is the same under Armbian's and the sky1 kernels, `grub-script-check` on the new entries,
  a default boot with `/boot/sky1/vmlinuz` renamed away (must reach Armbian), `/dev/aipu` group after boot.
- `verify-release.sh`: the builder-identity checks (user@host in the Image's "Linux version" string, user ids and
  names on tar members) only warn for v2026.12.01 and older, which were published with them; newer tags fail.
  Installing a prebuilt release never ran these checks. The owner check no longer dies of SIGPIPE under pipefail.
- Found on the board: with umask 002 (the Armbian default) `setup.sh` wrote a group-writable `env.sh`, which the
  new check in `install.sh stage` refused, so `setup.sh` stopped at its own stage step. `setup.sh` and
  `01-toolchain.sh` now take the write bit off after writing, and `setup.sh` repairs an existing `env.sh` or
  `netconsole.conf` of the user's before it calls `install.sh`.
- Found in the .deb board test: the new separate-/boot check asked `findmnt` about `/boot/sky1`, which does not
  exist on a first install or after another kernel package's prerm removed it, so the package was left half
  installed. It now asks about the nearest directory that exists; a separate /boot is still refused.
- `install.sh disarm` run from a sky1 kernel (a package removal) stopped at "first entry is not the running Armbian
  kernel" before it cleared `next_entry`. It now clears `next_entry` first, and from a sky1 kernel only requires
  entry 0 to be an Armbian kernel. The prerm shows disarm's own message instead of hiding it.

## 2026-12-02: HDA audio pool sat on unreserved RAM; a 6.18.66 boot panicked on it (7.3 `0107`, 6.18 `post/0060`)

- Board test of the 7.3.7/6.18.66 bump: 1 boot in about 9 on 6.18.66 panicked about 9.5 s in, "Unable to handle
  kernel write to read-only memory at ffff000050700000" (level 2 permission fault) in memset from
  `dma_alloc_from_dev_coherent()` under `cix_ipbloq_hda_probe_work()`. Logs: project files `bump/`.
- Cause: under ACPI the HDA driver (Sky1 `0083`, my 7.3 `0014`) declares the firmware's RSVL region (0xd0700000,
  7 MB) as its coherent DMA pool. The UEFI memory map lists that range as ordinary usable RAM and nothing reserves it,
  so the "reserved" pool is just a linear-map view of pages the kernel also owns. The A720/A520 have no
  BBML2_NOABORT, so with `rodata=full` the only block (level 2) mappings in the linear map are the read-only alias of
  the kernel image: the EFI stub (physical KASLR) had loaded the kernel over the RSVL range.
- Not a 6.18.65/6.18.66 change: nothing in arm64 mm, dma-direct's coherent pool or memremap between 6.18.64 and
  6.18.66 explains it (the only dma-direct change is the `DMA_ATTR_NO_KERNEL_MAPPING` case, not this path), and the
  EFI stub changes are cosmetic. Kernel 7.3.7, 7.3.5 and 6.18.64 have the same exposure; that 6.18.64 never hit it in
  hundreds of boots is placement luck. On boots where the kernel image is elsewhere, the pool can share pages with
  whatever the kernel allocated there, silently.
- Fix (both tracks, new 7.3 `0107`, 6.18 `post/0060`): keep only the size from RSVL; make one contiguous DMA
  allocation for the device (CMA through dma-direct, kept inside the controller's DMA window by the probe's
  `dma_range_map`) and declare that as the pool. The probe fails, rather than use memory the driver does not own, if
  none is available. The boot log line is now "RSVL: 7MB DMA pool at ... (bus ...; firmware suggested 0xd0700000)".
  Compiled for arm64 on both trees with W=1, no warnings; under board test (commit cb75a46).
## 2026-12-02: review fixes for the kernel patch sets (7.3 `0108`-`0134`, 6.18 `post/0061`-`0084`)

A review of both patch tracks on the 7.3.7 / 6.18.66 bump found two high and about twenty medium problems. The
kernel-side fixes are below; every fix is on both tracks unless noted. Both series apply exactly on fresh v7.3.7 and
v6.18.66 trees and the touched directories compile with no new warnings. **None of it is board-tested yet.**

- **NPU** (7.3 `0134`, 6.18 `post/0084`): `/dev/aipu` was mode 0666 and several ioctls trusted user input. The node
  is now 0660; job partition/core ids are range-checked as unsigned; a dma-buf fd is checked to be one of the
  driver's own before use; the dma-buf's memory is freed when the last reference goes, not while it can still be
  mapped; freeing a buffer by address is limited to its owner. Users need group access to the node (udev rule in
  the install scripts).
- **PCIe / NVMe** (7.3 `0108`-`0115`, 6.18 `post/0061`-`0068`): the AER handler restores the Root Error Command at
  the AER capability (it wrote to a fixed offset); AER prints are rate-limited; the storm guard is set up once per
  controller and only frees what it requested; the NVMe hand-off checks the register window and skips a controller
  that reports a fatal status; the re-arm counter forgets after 10 minutes; probe returns the kthread error and
  checks for a missing bus; the debug register dump is gone; nvme-pci no longer reads CSTS from a device that is
  not enabled.
- **SMMU** (7.3 `0116`-`0118`, 6.18 `post/0069`-`0071`): the Sky1 bypass / ATS override applies only on CIX
  firmware (same MCFG test as the PCIe driver) and never to untrusted (external) devices; streams abort instead of
  bypassing while suspended, the MSI setup is restored and a failed reset on resume is reported; the per-device
  event suppression recovers after a quiet period.
- **Other drivers** (7.3 `0119`-`0123`, 6.18 `post/0072`-`0075`): arm-dma350 resets only on system resume;
  rpmsg-virtio keeps TX callbacks for every device (7.3 only, the code is not on 6.18); the arm64 Kconfig gets
  `ARCH_DEFAULT_KEXEC_IMAGE_VERIFY_SIG` back and loses the duplicate `ARCH_CIX`; cppc-cpufreq skips a repeated
  request only if the last one succeeded; rx8900 IRQ handling.
- **Display / GPU** (7.3 `0124`-`0133`, 6.18 `post/0076`-`0083`): the panthor Sky1 reset and Q-channel sequence
  is redone on system resume on 7.3 (6.18 had it as `post/0035`); the cold-plug DPCD read is retried on the error
  that really occurs, once per plug; streams are turned off on HPD disconnect (video clock leak); the HPD-bounce
  recovery ends in a modeset; the audio codec is unregistered when bind fails; the ELD read is locked and the
  audio shutdown leaves a powered-down core alone; hdmi-codec parses the ELD at startup again on 7.3; ACPI thermal
  NULL check; pwm_bl hotkey goes through the backlight core (the PWM now really changes); linlon-dp plane error
  path.
- **Dropped**: `fwnode_drm_find_panel()` and `device_syscon_regmap_lookup_by_property()` (7.3 `0079`/`0080`,
  6.18 `post/0032`/`0033`): nothing calls them.
- **Left as they are, on purpose**: the thermal IPA patches (7.3 `0083`/`0086`/`0087`, 6.18
  `post/0038`/`0040`/`0041`) are mostly unused code, but they also change how cppc-cpufreq reads the current
  frequency and make CPU throttling per-CPU on CIX, so dropping them changes tested behaviour; `0050` stays until
  the reboot work is closed; the 7.3-only built-in display drivers (`KCONFIG_EXTRA`) are unchanged, only the comment
  was corrected; the SMMU bypass for controllers that never enumerate is unchanged (it protects the boot disk).
- Board tests needed: NPU inference as a non-root user in the node's group; warm reboots and the NVMe hand-off
  log lines; suspend/resume with GPU and NVMe; DP cold plug, unplug and a dock; HDMI audio.

## 2026-12-02: NPU access stays limited to the render group (decision and documentation)

- Decision (mine, 2026-12-02): keep `/dev/aipu` at `root:render 0660` (udev rule `60-sky1-npu.rules`, from the
  audit work) rather than reopening it to every account. Reason: the NPU driver's ioctls are not memory-safe, so with
  the old `0666` node any local account could crash or compromise the kernel through it.
- `docs/npu.md` now explains why, what it means (only `render` members and root can use the NPU) and the possible
  issues with their fixes: services under their own account (`usermod -aG render` or `SupplementaryGroups=render`,
  then a restart), containers (pass the device and map the `render` GID), new users (not added automatically), group
  changes needing a fresh login, and the "Permission denied" symptom. README gets a known-issue entry.

## 2026-12-02: release v2026.12.02 prepared

- Release v2026.12.02 is built from `2a519d4` (the head of PR #117, docs only on top of PR #115's head `e06856e`;
  both merge to main with this release), both tracks, 7.3.7 and 6.18.66 (v2026.12.01 had 7.3.5 and 6.18.64). It
  carries the kernel bump with the fixed-regulator ACPI fix (7.3 `0106`, 6.18 `post/0059`); the quiet no-sink
  DisplayPort fix (7.3 `0105`, 6.18 `post/0058`); the HDA boot panic fix, which takes the audio DMA pool from CMA
  instead of the firmware's unreserved RSVL region (7.3 `0107`, 6.18 `post/0060`); the review fixes for both patch
  sets (7.3 `0108`-`0134`, 6.18 `post/0061`-`0084`), including `/dev/aipu` as `root:render 0660`, so NPU users must
  be in the `render` group; and the review fixes for the install, build and test scripts (boot logger header and
  disk-id check, GRUB fallback when the kernel or initrd fails to load, exact source pinning with the signature
  check, one board check, no builder identity in the assets, the `orangepi6-install` command in the packages, the
  `reboot-cycle.sh stop` fix, the `env.sh` permission fix and the rest of that review).
- Board test of the tree at `0a67581` (2026-12-02; its kernel inputs are those of the release commit, the later
  commits change only scripts and docs): both kernels built from it with every patch applied exactly (7.3: 132
  patches; 6.18: 214 Sky1 and `post/` patches). All 12 test suites pass on the board, and CI is green.
- HDA pool from CMA on both kernels: at 0xfe900000 on 7.3.7 and 0xfeb00000 on 6.18.66 (firmware suggested
  0xd0700000).
- NPU, MobileNetV2, 500 runs as a `render` member: 642 runs/s on 7.3.7 and 583 runs/s on 6.18.66. A user outside
  `render` is refused.
- `install.sh stage` over an existing install kept the boot-log area and wrote its header in place;
  `grub-script-check` passed on the new entries; with `/boot/sky1/vmlinuz` renamed away the boot reached Armbian
  (`sky1_failed=1`); `reboot-cycle.sh stop` stopped the waiting unit.
- 25 of 25 warm reboots at 150 s uptime on each kernel, with no panic, Oops or WARN; NVMe Unsafe Shutdowns flat.
- Found in this test and fixed before the release: `setup.sh` wrote `env.sh` with the user's umask (664 under
  Ubuntu's 0002), so the new permission check stopped the repo install at `stage`. Fixed in `0a67581`.
- Found in the .deb test of the first release build (`bcc798b`) and fixed before the release: switching tracks with
  the packages failed. The kernel-7 package's prerm removes `/boot/sky1`, and the 6.18 package's postinst then
  refused to install because the new `/boot` check (`findmnt --target`) could not find the missing directory and
  reported "not on the root filesystem". The board fell back to Armbian, as the new GRUB fallback should. Fixed in
  `e06856e` (the check uses the nearest existing parent); the release was rebuilt from `2a519d4`.
- Not tested: suspend/resume, a real DP monitor or a dock, HDMI audio playback.
- This change points `RELEASE_TAG_DEFAULT` at v2026.12.02 for both tracks and updates README, INSTALL, STATUS and
  the NPU and package docs. Merge it only after the release is published (before that `--prebuilt` would 404).
- Release board test of the .debs as uploaded (2026-12-02): `apt install` switched 6.18.66 to 7.3.7 and 7.3.7 to
  6.18.66 cleanly (the kernel-7 prerm no longer warns about the one-time test entry). On each kernel
  `orangepi6-check` passed; NPU 647 runs/s on 7.3.7 and 585 on 6.18.66 as a `render` member, refused for others;
  HDA pool from CMA; both NICs, `rtc0`, the cpuinfo model name, `build@orangepi6` in `/proc/version`; no Oops or
  WARN; 4 of 4 warm reboots at 150 s back on sky1; Unsafe Shutdowns flat at 601. The test also ran 2 reboots at
  40 s uptime per kernel (all fine), against the rule from the NVRAM audit; later release tests leave them out.
- **Published 2026-12-02 18:44 UTC and marked latest**, 8 assets. `verify-release.sh --download v2026.12.02`:
  VERIFIED, 7 assets, tracks 7 and 6.18, commit `2a519d4`, SHA256SUMS
  `428891a5ddc3d42d9fdc761b653b35ec008d23c44c60b02cb5eff9a1f3ba1816`.

## 2026-12-02: decisions on debug patches, firmware tests and hands-on tests

- Debug and diagnostic patches (the NVMe link-trace and link-poll diagnostics, 7.3 `0050`/`0051`) stay in the series
  until the fixes are fully in mainline Linux. Builds keep following mainline releases; building from an -rc is a
  possible later experiment.
- All firmware rollback work is dropped for good, not just blocked: the A-B-A swap to 20261019, the control runs on
  20261019, a 1.8 V programmer, and the HeyMeco community firmware test. The flash chip is soldered to the board,
  a programmer clip does not fit its leads and desoldering it is not an option, so a bad flash could not be
  recovered. Which 20261118 change fixes the full-load crash (VR retry or limiter) is left to CIX on cixtech/bios#7.
- Hands-on board tests (suspend/resume, a real DP monitor or dock, HDMI audio, USB-C data, a watchdog reset) wait
  until I'm at the board.
- STATUS, the open items, README's roadmap line and the firmware docs updated to match.

## 2026-12-02: v2 of the NVMe and AER fixes upstream

- v2 pushed, each with a changelog comment, to cixtech/cix-linux-main#106 (NVMe hand-off) and #103 (AER storm guard)
  and to Sky1-Linux/linux-sky1#49 (NVMe) and #47 (AER). All four were build-tested on the board with no new
  warnings.
- Sky1-Linux `patches-next` 0001 (device tree) no longer applies to 7.4-rc5 because of upstream drift, and that
  repository has had no pushes since 2026-02-28. My 7.3 series is not affected; my own `0001` gets rebased when
  7.4 is released. STATUS updated.

## 2026-12-02: probe-thread error fix prepared for upstream

- The Sky1 PCIe host driver's probe returns 0 when `kthread_run()` fails, so the device stays bound with nothing set
  up behind it. My trees already fix this (7.3 `0113`, 6.18 `post/0066`, from the 2026-12-01 audit).
- The same bug is in every upstream copy of the driver: `pci-sky1-cix.c` in cixtech/cix-linux-main (patches-6.18,
  -7.0, -7.3) and `pci-sky1.c` in Sky1-Linux/linux-sky1 (patches, -latest, -rc, -next). A one-line standalone fix
  (return `PTR_ERR(tsk)`) is drafted for each, as cix-linux-main `4023` and Sky1 `0142` (LTS) / `0046` (next).
  Each applies to the current tree and on top of my open NVMe and AER PRs (v1 and v2). Posted later the same day
  (see below).
- The missing-bus check that is the other half of my `0113`/`post/0066` is left out of this upstream patch, to keep
  it small; it can follow on its own.

## 2026-12-02: Armbian edge update, decisions, and a spec check of 20261118

- armbian/build#11652 opened: it updates the `cix-7.3` (edge) copies of 4016 (AER storm guard) and 4022 (NVMe
  hand-off) to v2.
- Decisions (mine): signed release checksums are a later objective; the CIX thermal patches and the built-in
  display support on 7.3 stay; a low-risk kernel hardening subset is approved for both tracks once a benchmark shows
  its cost; `grub2/update_nvram=false` plus `efi=noruntime` on Armbian's own boot entries is approved and being
  applied on the board.
- Spec check of firmware 20261118 against 20261019: same CPU clocks, voltages and 6000 MT/s memory rate; the one
  new ceiling is the 32 W / 28 W, 90 C limiter, which has not throttled anything measured so far. Summary in
  `bench/FIRMWARE-20261118-DIFF.md`.

## 2026-12-02: docs in the first person singular

- Repo prose now says "my" and "I" instead of "our" and "we" (README, INSTALL, STATUS, HISTORY, bench and docs pages,
  and the old-firmware warning in `setup.sh`). Quoted upstream text and patch files are unchanged.

## 2026-12-02: old work-branch names removed from HISTORY

- Two early entries named their work branches by their temporary names; they now say "an unmerged work branch" and
  "given that name on 2026-11-21" (`kernel-7`).

## 2026-12-02: probe-thread error fix posted upstream

- Opened cixtech/cix-linux-main#107 (`4023` in patches-6.18, -7.0 and -7.3) and Sky1-Linux/linux-sky1#50 (`0142` and
  `0046`, linking #107) for the probe-thread error fix. STATUS updated.

## 2026-12-02: GRUB no longer writes UEFI variables on my board

- Applied on the board: debconf `grub-efi-arm64 grub2/update_nvram=false` (GRUB's package scripts now run
  `grub-install --no-nvram`) and `/etc/default/grub.d/99-sky1-efi-noruntime.cfg` adding `efi=noruntime` to
  `GRUB_CMDLINE_LINUX`, then `update-grub`, so both Armbian entries carry it. Test boot of Armbian 6.18.45 passed:
  "EFI runtime services will be disabled", efivars empty, `efibootmgr` unsupported, no failed units. On the Armbian
  kernel `efibootmgr`, the EFI RTC and efivars are therefore unavailable, as expected.
- New INSTALL step "Recommended: stop GRUB writing UEFI variables" (with how to undo it); docs/UEFI-NVRAM.md moves
  it from "proposed" to done. Open items: a small 7.3.7 sensors bug (`bench-t` shows empty `mhz=`/`cap=`).

## 2026-12-02: setup.sh --prebuilt asks only for what it needs

Script changes from the first-time-user walkthrough of the install guide (`scripts/setup.sh`, tests in
`tests/test-setup.sh`):

- `--prebuilt` checks github.com instead of kernel.org, asks for 3 GB free instead of 20, and installs only what
  staging and checking a kernel need (no compiler, kernel build tools or gpg). The `packages` marker records the
  package list, so a board set up with `--prebuilt` gets the build tools before its first source build.
- `setup.sh npu` installs its own build tools (`build-essential`, `git`), because a `--prebuilt` board has none.
- Missing Mali firmware names the package to install (`armbian-firmware-full` on Armbian, `linux-firmware`
  elsewhere).
- Running as root says how to make a normal user with `sudo`.
- Preflight warns (does not stop) on firmware other than 20261118, pointing at INSTALL step 1; the V0.8 warning now
  points at 20261118 too.
- `setup.sh` can be loaded for tests without running a step (`SETUP_SH_LIB=1`).

## 2026-12-02: RMA evidence images removed; links fixed

- `bench/rma-evidence/` (four log excerpts and their images) was removed from the repo, and the two RTC images in
  `bench/rtc/` were replaced. `bench/RMA-EVIDENCE.md` and `bench/CRASH-ANALYSIS.md` no longer link to the removed
  files; the written summary stays.

## 2026-12-02: bench logger now records CPU clocks from boot

- Cause of the empty `mhz=` and `cap=` in the `bench-t` kernel-log lines: the sensors service starts about 8.5 s
  into boot, but `cppc_cpufreq` is a module and makes the cpufreq policies a moment later. `bench/lib-sensors.sh`
  listed the policies once, when the service started, so the list stayed empty for the whole boot. The board's
  serial logs show it on both kernels (`bench-log: start 6.18.64-sky1 ... caps  folder`), not only on 7.3.7. My
  separate 1 s clock logger was started by hand later, so it saw the policies.
- `bench/lib-sensors.sh`: new `sensors_scan` reads the thermal, hwmon and policy lists again; `caps_line` and
  `freqs_line` look again while no policy has been found and print `none` instead of an empty value; unreadable
  clocks print `na`.
- `bench/benchlog.sh`: the sensors service rescans every sample. When sensors appear (the policies, a late hwmon) it
  starts `sensors-<time>.csv` with the new columns and notes it in the kernel log, so no CSV mixes two column sets.
  `status` and `bench/preflight.sh` check the newest `sensors*.csv`; preflight also fails a `bench-t` line with no
  clocks.
- Tested off the board with a copy of /sys where the policies appear after the start. The board picks this up with
  `sudo bench/benchlog.sh install` after the current stress campaign.

## 2026-12-02: install guide walked through as a first-time user

I read README, INSTALL and `setup.sh` as someone who has never seen the repo and followed the path from a new board
to a running kernel with the v2026.12.02 release (`setup.sh --prebuilt`). Doc changes:

- INSTALL now leads with `setup.sh --prebuilt` (building on the board is the alternative), opens with the path
  through the guide, and has a separate "Reboot and check" step (`cd ~/orangepi6`, the expected `uname -r`, what to
  do if GRUB fell back to Armbian).
- "What you need" adds SSD cooling, a USB stick and a second computer, internet access and the free space `setup.sh`
  checks for.
- Firmware: the step no longer reads as V0.8-only (the 20261118 version string is given), the `.img` can be
  written to the stick as it is, and the memory setting on 20261118 is `Auto`.
- Armbian: where the generic UEFI image is, two ways to put it on the NVMe SSD (an M.2-to-USB adapter on another
  computer, as I did, or from a USB stick on the board), creating the normal
  user, taking the stick out (duplicate file system UUIDs), and `/boot` staying on the root file system.
- "Stop GRUB writing UEFI variables" moved to right after the Armbian install, before the first `apt upgrade`.
- README quick start: link to the Armbian image, the UEFI-variable step, `cd ~/orangepi6` after the reboot; fixed
  the INSTALL step 1 link.
- docs/packages.md: download and checksum commands for v2026.12.02, the default kernel-7 package in the example,
  and Armbian package holds described as optional (they are my board's, not a fresh image's).

## 2026-12-02: netconsole as a runtime service; 1 s clock logger as a bench service

- The `netconsole=` kernel command-line option does nothing on these kernels: its target starts at about 0.96 s,
  before the r8169 NIC exists, and aborts. New `scripts/netcon.sh` (installed as `/usr/local/sbin/sky1-netcon`) and
  `systemd/sky1-netcon.service` create a configfs netconsole target after `network-online`, from the same checked
  `/etc/sky1-netconsole.conf` (the four addresses, read as data, never sourced; the interface is the one with
  `LOCAL_MAC`; an already enabled target is left alone). `install.sh stage` installs it and enables it only when the
  conf exists; the kernel packages ship it and remove it on purge. New `tests/test-netcon.sh`.
- The 1 s clock and limiter logger from the 2026-12-02 stress campaign is now `bench/clklog.py`, run on every boot by
  `bench/benchlog.sh install` as `opi6-bench-clk` (Restart=always) into the boot's bench folder: `clk1s.csv` (per-CPU
  delivered clock, busy %, cap, hottest zone, NVMe temperature, cooling states) and `flags.log` (a busy big core under
  95% of its maximum below 90 C, cap or cooling changes; also `bench-flag:` in the kernel log). Docs:
  bench/TEST-PROCESS.md (log host setup, the governor caveat for limiter tests) and README.

## 2026-12-02: netconsole addresses off the kernel command line; script comments in the first person

- `install.sh` no longer writes `netpoll.carrier_timeout=15 netconsole=...` into the sky1 GRUB entries. The option did
  nothing (it starts before the r8169 NIC exists) and put the log host's and the board's IP and MAC addresses into
  `grub.cfg`, `/proc/cmdline` and the command line printed at the top of every boot log. `sky1-netcon.service` sets
  up netconsole instead (the kernel still logs the target's addresses when it is enabled, readable by root and `adm`). The test now checks
  the addresses stay off the command line; INSTALL, README, bench/TEST-PROCESS.md and `bootlog-area.sh` updated.
- Script, unit and test comments say "my", "this script's" or "this repo's" instead of "our"/"we".

## 2026-12-02: STATUS section for the first-time install path

- STATUS now has a section for the newcomer walkthrough (PR #132) and the leaner `setup.sh --prebuilt` (PR #131),
  with the open board check of `setup.sh --prebuilt packages`, also listed in the open items. README needed no change.

## 2026-12-03: firmware 20261118 crash-hunt campaign: 0 crashes in 11.7 hours

- On firmware 20261118 with the release 7.3.7 kernel, uncapped: the crash reproducer passed 20 of 20; everything at
  once (crash reproducer, GPU, memory test and NPU, CPU governor pinned) passed 12 of 12; the overnight soak passed 15
  of 15 rounds, each a full kernel build plus memory stress, with 0 memory errors.
- All cores held their rated clocks, cpu10-11 at 2.5 GHz. No throttle or cap events; the 32 W / 28 W limiter never
  engaged, even under the combined load. Peaks: 70 C CPU, 37 W at the wall.
- These sets are the "before" baseline for an A/B of re-pasting the SoC. STATUS and
  `bench/FIRMWARE-20261118-DIFF.md` updated.

## 2026-12-03: armbian/build#11652 merged; board notes

- armbian/build#11652 was approved by igorpecovnik and merged by EvilOlaf (04:45 UTC). Armbian's `cix-7.3` (edge)
  set now carries the v2 AER storm guard (4016) and NVMe warm-reboot fix (4022).
- The bench logger was reinstalled on the board from main (`sudo bench/benchlog.sh install`); the per-CPU clock
  fields are now filled in, so the 7.3.7 sensors fix (PR #130) is confirmed on hardware.
- `KERNEL_TRACK=7 scripts/setup.sh --prebuilt packages` passed on Armbian 26.04. That board already had every
  package, so a freshly flashed image is still untested (open item kept).
- The GPU `_CCA` question for Armbian's `cix-p1` kernel is unverified on hardware: the Armbian kernel installed as
  the board's fallback is the generic 6.18.45 (`current-arm64`), which has `CONFIG_DRM_PANTHOR` off, so it cannot
  show how panthor behaves with the firmware's coherent `_CCA`. Added as an open item.

## 2026-12-03: a checklist before every kernel build and boot (`preflight-boot.sh`, `preflight-build.sh`)

- Why: the Armbian `cix-p1` 6.18.66 GPU test boot this morning used a hand-made GRUB entry with the generic Armbian
  arm64 command line, without `clk_ignore_unused`. It hung at 4.6 s, in the middle of the xHCI probes, and looked like
  a PCIe bug. The same mistake cost the 2026-11-29 review of armbian/build#11597. Other avoidable failures before it:
  the wrong-track release build and the quick reboot cycles. I now run a written checklist before every build and
  every test boot, and a script enforces it.
- `scripts/preflight-boot.sh` reads `grub.cfg` and `grubenv` the way GRUB does and checks the entry that boots next
  (or `--entry`): kernel, modules and initrd for the same release, NVMe and the root filesystem driver built in or in
  the initrd, the non-Plus DTB or ACPI, the whole required command line (`clk_ignore_unused`, `efi=noruntime`,
  `console=ttyAMA2,115200`, `rootwait`, the root UUID; the `cix-p1` family's `nowatchdog
  watchdog_dev.handle_boot_enabled=0`; `rootdelay=180` for my kernels), a diff against the entry known to boot, a
  one-time first boot with the default on a kernel known to boot here, `efi=noruntime` on every entry and
  `update_nvram` off, serial capture (the operator states it) and netconsole, at least 120 s of uptime, no reboot
  cycle, no build or package install running, and `sync`. Each check prints PASS, FAIL, WARN or INFO as it runs; any
  FAIL exits 1, and `--reboot` reboots only after a pass. The report goes to `/var/log/sky1-preflight/` and a verdict
  line to the kernel log.
- `scripts/preflight-build.sh`: the track named, strict patching, the AER and NVMe fix and debug patches present on
  both tracks, the tree stamp, the required kernel config symbols (both v2026.12.02 release configs pass), `-j6` at
  most, one build at a time, disk space, the SSD temperature when building on the board; `--both-tracks` applies both
  patch series to scratch copies of kernel.org's source.
- Wired in: `03-build.sh` runs the build check before `make`; `02-fetch-patch.sh` refuses a config that lacks a
  required symbol; `install.sh arm` runs the boot check on the armed entry and disarms it on a failure (so it now needs
  `SERIAL_CAPTURE=on` or `none`); `setup.sh` suggests the checked reboot.
- Same day, from the first board runs: the real kernel banner is read from an Image (not the template that comes
  first), firmware 20261118 is recognised by its SMBIOS date, IP and MAC addresses are masked in all output, and a
  new rule for one-time test boots: the last `console=` is `ttyAMA2,115200`, with `earlycon=pl011,...` and
  `keep_bootcon`. An Armbian edge 7.3.7 test entry with `console=tty1` last had passed the checklist, then went
  silent on serial at 0.02 s ("bootconsole [pl11] disabled") and hung with no log. `install.sh arm` now writes test
  entries that way (`keep_bootcon`, the UART last); the everyday default entry is unchanged.
- The checklist and the reason for each rule: [docs/BOOT-PREFLIGHT.md](docs/BOOT-PREFLIGHT.md). Tests:
  `tests/test-preflight-boot.sh` (this morning's entry is refused, the corrected one passes, and the other mistakes)
  and `tests/test-preflight-build.sh`.
- Board runs (merged as PR #139): `preflight-boot.sh` passed on the Armbian test entries; the serial-console rule
  caught the silent-serial case; `preflight-build.sh --both-tracks` correctly fails on trees still stamped with the
  v2026.12.02 release commit (2a519d4).

## 2026-12-03: `setup.sh` recognises firmware 20261118 by its date

- On my board the SMBIOS version of firmware 20261118 reads only `v1.0_for_opi6_linux`, without the `W47M261118`
  build tag, so `setup.sh preflight` warned that the firmware was not 20261118 when it was (found by the first board
  run of the boot checklist). `firmware_state()` now also takes the BIOS release date (`/sys/class/dmi/id/bios_date`,
  else `dmidecode -s bios-release-date`): 11/18/2026 is the tested firmware, and the build tag still counts when it is
  there. The preflight line shows both the version and the date. Tests in `tests/test-setup.sh`.

## 2026-12-03: Armbian GPU coherency fix verified; Armbian edge 7.3.7 stalls at 1.44 s

- Armbian GPU coherency fix (`cix-p1` patch 4024, on my Armbian fork): verified on Armbian `cix-p1` current
  6.18.66. The firmware's coherent `_CCA` on the GPU is overridden to non-coherent, panthor binds, vkmark scores
  3687, and glmark2 `--validate` per-scene results are identical to my 7.3.7 kernel. This closes the open item
  from earlier today; next step is the Armbian PR.
- Armbian `cix-p1` edge 7.3.7 stalls at 1.44 s: the SBSA UARTs `ARMH0011:00`, `:01` and `:03` register, but
  `ARMH0011:02` (0x040d0000, the debug UART and earlycon) never does, and nothing follows. The command line already
  has `clk_ignore_unused`. Open item added.
- Correction: the earlier "PCIe failure" on an Armbian 6.18 `cix-p1` kernel was not a PCIe fault. It was the
  missing `clk_ignore_unused` on my test GRUB entry (the same cause as the #11597 lockup in STATUS); with Armbian's
  full `cix-p1` command line the kernel boots.
- Preflight scripts are in PR #139 (open). The firmware-date fix for `setup.sh` (PR #140) is merged; see the entry
  above.

## 2026-12-03: preflight checklist passes on the board; cause of the Armbian edge 7.3.7 stall

- The boot and build checklist (PR #139) is merged and ran live on the board: see the board-run line in its entry.
- The Armbian `cix-p1` edge 7.3.7 stall at 1.44 s: `ARMH0011:02` (the debug UART at 0x040d0000) probes late, most
  likely because of Armbian's 4005 ACPI pinctrl deferral. `ARMH0011:03` then registers first and takes `ttyAMA2`,
  the name the `console=` option points to, so the console lands on a UART with nothing attached and
  `pl011_console_write` spins. Fix: `cix-7.3/4026` on branch `fix/cix-edge-uart-names` of my Armbian fork; board
  test in progress.

## 2026-12-03: Armbian PRs for the edge UART stall and the GPU coherency fix

- Armbian PR 11672: `cix-7.3/4026`, the fix for the `cix-p1` edge 7.3.7 stall at 1.44 s (UART names). Board-tested:
  the edge kernel boots past the stall.
- armbian/build#11673: 4024/4025, which mark the GPU not DMA-coherent. Board-tested: the GPU checks pass on `current`
  6.18.66 and edge 7.3.7.
- STATUS upstream list updated; open items now track both PRs through review.

## 2026-12-03: boot checklist: a staged test kernel with a proven fallback; `install.sh arm` and `SERIAL_CAPTURE`

- From the board's first `install.sh arm acpi`: `install.sh stage` replaces `/boot/sky1`, so the "Sky1 (acpi)" default
  (the way back from the one-time test boot) boots the same untested kernel, and the check refused the boot. It is now
  a warning when the default's automatic fallback is in `grub.cfg` and entry 0 is a kernel seen booting here (a hang
  costs up to two resets); with no proven fallback it is still refused.
- `install.sh arm` stops before changing anything when `SERIAL_CAPTURE` is not set (sudo drops it when it is set
  before `sudo`), and passes `SERIAL_CAPTURE` and `NETCONSOLE` to the boot check explicitly. The package's
  `orangepi6-install` help and postinst hint say so.

## 2026-12-03: `orangepi6-check` names a repo-staged kernel instead of failing with "mkdir: Permission denied"

- On the board the kernel-7 package was installed while a 6.18 kernel staged from the repository sat in `/boot/sky1`.
  `orangepi6-check` took the build folder from `/boot/sky1/kernel.release` (`/usr/lib/orangepi6/6.18.66-sky1`, which
  the package does not have) and stopped with a bare "mkdir: Permission denied". It now checks that the package has
  that kernel, and otherwise says the kernel was not installed from a package, which kernel the package has, and to
  use `scripts/setup.sh check` from the checkout. Test in `tests/test-tools.sh`.

## 2026-12-03: test kernels get their own release name and boot folder (`SKY1_TEST=1`, `-sky1t`, `/boot/sky1-test`)

- From the board's first `install.sh arm acpi`: staging a test kernel replaced the release kernel in `/boot/sky1`, so
  the "Sky1 (acpi)" default, the way back from the test boot, ran the untested kernel too.
- `SKY1_TEST=1` (kernel.conf) builds a test kernel as `<KV>-sky1t` (LOCALVERSION), so its modules live in their own
  `/lib/modules/<KV>-sky1t`, and `install.sh stage` and `arm` use `/boot/sky1-test`. The release kernel in
  `/boot/sky1` stays the default and a way back that has booted here. `install.sh unstage-test` removes a test kernel
  again. A test kernel is refused by `install.sh default`, `setup.sh` (except `source` and `build`) and
  `package-release.sh`; a test tree's input stamp differs from a release tree's (release stamps are unchanged).
- Docs in docs/BOOT-PREFLIGHT.md; tests in `tests/test-test-kernel.sh` and `tests/test-preflight-boot.sh`.
- First board run: `install.sh stage` with `SKY1_TEST=1` failed "initrd lacks the boot logger". The initramfs hook only
  ran for the kernel in `/boot/sky1`, so a `-sky1t` initrd had no boot logger, its conf, busybox or the NVMe probe
  retry. The hook now takes the kernel in `/boot/sky1-test` too (tested by running the hook for both kernels).
  `setup.sh preflight` and `packages` are allowed with `SKY1_TEST=1` (they install nothing kernel-specific).

## 2026-12-03: kernel hardening options, with a benchmark to prove the cost

- Both tracks get a low-cost hardening set (listed once in `kernel.conf`, applied by `scripts/02-fetch-patch.sh`):
  `SLAB_FREELIST_HARDENED`, `SLAB_FREELIST_RANDOM`, `SHUFFLE_PAGE_ALLOCATOR` (switched on with `page_alloc.shuffle=1`,
  now on every sky1 GRUB entry), `INIT_ON_ALLOC_DEFAULT_ON`, `HARDENED_USERCOPY`, `LIST_HARDENED`, `SECURITY_YAMA`,
  and `LEGACY_TIOCSTI` off. All were off in both Sky1 configs.
- Kept as they are, and checked after `olddefconfig`: debugfs and panic-on-oops on; module signing, lockdown,
  `FORTIFY_SOURCE` and `INIT_ON_FREE_DEFAULT_ON` off. The build stops if any option ends up other than intended.
- Config check against kernel.org 7.3.7 and 6.18.66 with the Sky1 configs: on both, exactly the eight options above
  change (plus `HARDENED_USERCOPY_DEFAULT_ON`, which comes with `HARDENED_USERCOPY`). Not built or booted yet.
- `KERNEL_HARDENING=0` builds without them (benchmark baseline only); it is part of the tree's input hash.
- `bench/harden-ab.sh`: kernel build time, hackbench (3 modes), page faults, fork, loopback TCP, memory bandwidth,
  GPU and NPU, 5 runs per boot on two boots per kernel, then a comparison with spread and 95% intervals. Acceptance:
  at most 3% slower overall and no test more than 5% slower. Plan and option list: `docs/HARDENING.md`.
- New test `tests/test-hardening.sh`.
- The A/B runs the hardened kernel in the test slot (`SKY1_TEST=1`, `<KV>-sky1t` in `/boot/sky1-test`), so the
  release kernel stays the default and the way back.
- First 7.3.7 A/B (2026-12-03, 2 base and 2 hard sessions, 10 runs each): +3.46% overall; loopback TCP +7.0%,
  hackbench over sockets +4.75%, fork +3.6%, page faults +2.9%; the NPU result (+17.8%) is inside its own spread
  (base cv 14.8%). Decision of 2026-12-03: accept the set at about this cost on both tracks once the variant and
  NPU-only runs confirm it, and give a documented way back: `HARDENING=speed` in `/etc/sky1-hardening.conf` boots with
  zeroing on allocation, user-copy checks and page shuffling switched off (`install.sh`).
- Kernel 7 verdict (3 base, 3 hard and 2 `init_on_alloc=0` sessions, each in its own boot, plus NPU-only
  sessions): **accepted**. Full set +2.81% overall (about +1.9% without the noisy NPU number); loopback TCP +6.6% is
  the only test over 5%; hackbench, fork and page faults +3-4%; kernel build +0.4% (noise); GPU noise; NPU-only
  sessions show no NPU cost (-3.5%, within noise). With `init_on_alloc=0`: +1.68% overall, TCP +1.9%. Table in
  `docs/HARDENING.md`.
- 6.18.66 verdict (one base and one hard session, 5 runs each): **accepted**, +2.54% overall; loopback TCP +6.3% the
  only test over 5%; page faults +3.1%, fork +2.6%, kernel build +0.9%; no new kernel messages.
- `bench/harden-ab.sh`: one session at a time (flock), `diag-` sessions for variants, `TESTS=` for NPU-only sessions,
  a hard session refuses to start unless every option is active, and the bench loggers' lines are not counted as
  kernel messages.

## 2026-12-03: SCMI clocks kept on under ACPI without relying on the command line (7.3 `0135`, 6.18 `post/0085`)

- New patch on both tracks: `clk-scmi` marks its clocks `CLK_IGNORE_UNUSED` when the provider is an ACPI device. In
  ACPI mode about 250 firmware-owned SCMI clocks (DDR controllers and PHY, CI-700 and DSU PLLs, CPU PLLs, PCIe
  reference, UART and I2C APB) never get a Linux consumer, and `clk_disable_unused()` gating them locks the board up
  a few seconds after init. Until now only `clk_ignore_unused` on the command line prevented that, so a GRUB or
  systemd-boot entry without it hung (the 2026-11-29 #11597 test entry). The command line keeps `clk_ignore_unused`;
  clocks that drivers enable and disable behave as before.
- This is the drafted cix-6.18 `2011` / cix-7.3 `4021` fix, with `<linux/acpi.h>` included explicitly. Both series
  apply exactly (133 patches on 7.3.7, 215 on 6.18.66) and `drivers/clk/clk-scmi.o` builds without warnings at
  `W=1` on both.
- Board result (PR #138, merged): 7.3.7-sky1 and 6.18.66-sky1 both boot fully from a test entry without
  `clk_ignore_unused`, where they hung at about 4.6 s before. Normal boots, GPU, NPU and both NICs are fine on both.

## 2026-12-03: SCMI clock fix boots on both tracks; checklist PRs merged; hardening A/B started

- The SCMI clock fix (PR #138) is merged and board-tested: both kernels boot without `clk_ignore_unused` (see its
  entry above).
- Merged: PR #144 (boot checklist accepts a staged test kernel with a proven fallback) and PR #146
  (`orangepi6-check` on a repo-staged kernel); both have entries above.
- Open: PR #145 (a separate slot for test kernels), waiting for its board run.
- The kernel hardening A/B benchmark started on `feat/kernel-hardening-v2`.

## 2026-12-03: kernel 7 hardening A/B: 3.5% overall, over the 3% bar

- The hardening set on `feat/kernel-hardening-v2` was measured on the board against the release 7.3.7 kernel with
  `bench/harden-ab.sh` (on that branch). Result: 3.5% slower overall (geometric mean), over the 3% limit. TCP sockets
  over loopback were 7% slower and the NPU 18% slower (its baseline runs were noisy, so that number is soft). Most
  other tests were 0-5% slower.
- Plan (mine): record the cost, then a few more short runs to see how much of it is run-to-run variability. The
  6.18 results are still to come. Nothing is merged. STATUS has a new "Kernel hardening cost" section.

## 2026-12-03: armbian/build#11672 and #11673 approved

- igorpecovnik approved both Armbian PRs at 19:12 UTC: #11672 (the `cix-p1` edge UART name fix, 4026) and #11673
  (the GPU not DMA-coherent fix, 4024/4025). Both are labelled Ready to merge; neither is merged yet.

## 2026-12-03: `install.sh disarm` names the default it leaves

- `install.sh disarm` always printed "GRUB default is Armbian", also when the "Sky1 (acpi)" default was installed and
  is what boots next (seen on the board). It now names the real default: "Sky1 (acpi)" (with its fallback to Armbian)
  when the default entry is installed and the last default boot did not fail, Armbian (entry 0) otherwise. Test in
  `tests/test-install.sh`.

## 2026-12-03: test kernels get their own release name and boot folder (`SKY1_TEST=1`, `-sky1t`, `/boot/sky1-test`)

- From the board's first `install.sh arm acpi`: staging a test kernel replaced the release kernel in `/boot/sky1`, so
  the "Sky1 (acpi)" default, the way back from the test boot, ran the untested kernel too.
- `SKY1_TEST=1` (kernel.conf) builds a test kernel as `<KV>-sky1t` (LOCALVERSION), so its modules live in their own
  `/lib/modules/<KV>-sky1t`, and `install.sh stage` and `arm` use `/boot/sky1-test`. The release kernel in
  `/boot/sky1` stays the default and a way back that has booted here. `install.sh unstage-test` removes a test kernel
  again. A test kernel is refused by `install.sh default`, `setup.sh` (except `source` and `build`) and
  `package-release.sh`; a test tree's input stamp differs from a release tree's (release stamps are unchanged).
- Docs in docs/BOOT-PREFLIGHT.md; tests in `tests/test-test-kernel.sh` and `tests/test-preflight-boot.sh`.
- First board run: `install.sh stage` with `SKY1_TEST=1` failed "initrd lacks the boot logger". The initramfs hook only
  ran for the kernel in `/boot/sky1`, so a `-sky1t` initrd had no boot logger, its conf, busybox or the NVMe probe
  retry. The hook now takes the kernel in `/boot/sky1-test` too (tested by running the hook for both kernels).
  `setup.sh preflight` and `packages` are allowed with `SKY1_TEST=1` (they install nothing kernel-specific).
- Second board run: `setup.sh check` was refused on the test kernel ("only ever booted once"), though that one boot
  is when the check is run. `check` and `npu` are allowed with `SKY1_TEST=1` and expect the running kernel to be
  `<KV>-sky1t`; on a test kernel `check` skips the boot confirmation and the pruning of older module trees, which
  belong to the release kernel's default boot.
- Same run: after a plain `install.sh disarm`, `unstage-test` refused ("a GRUB entry still boots /boot/sky1-test")
  until `SKY1_TEST=1 install.sh disarm` ran. `unstage-test` now removes the test entry itself: the test snippet when it
  boots `/boot/sky1-test`, `next_entry` when it names the test entry, then grub.cfg regenerated and checked; an entry it
  did not make that still boots `/boot/sky1-test` stops it with nothing removed. `disarm`'s check also refuses a
  grub.cfg that still boots `/boot/sky1-test`, so it can't report success with the test entry left.

## 2026-12-04: main checked after the test-slot and hardening merges

- After #145 (test-kernel slot) and #151 (hardening) were merged with conflicts resolved by hand, main was compared
  with both branches line by line: nothing of either was lost (the `HARDENING=speed` opt-out, its tests and docs,
  and #145's latest `setup.sh` test-kernel check, `unstage-test` and `disarm` are all there). `tests/run.sh` passes.
- `install.sh arm` had its own copy of "what GRUB boots next" (from the hardening branch) beside #150's
  `default_boot_name`; it now uses `default_boot_name`, which also knows when a failed boot has left Armbian the
  default.

## 2026-12-04: SoC re-paste A/B: the factory paste cools best

- New `bench/REPASTE-AB.md`: the 2026-12-03 campaign sets (factory paste) against the same sets after re-pasting,
  same 7.3.7 kernel, cooling and 21 °C room. Re-paste 1 (Kryonaut, thin) spiked to 81 °C in 8 s and tripped the
  guard. Re-paste 2 (Kryonaut, larger blob): idle 43 vs 42 °C; reproducer mean peak 67.0 vs 60.7 °C (hottest 74 vs
  64); everything at once 76.4 vs 67.7 °C (hottest 79 vs 70). All runs passed, no throttling, same power.
- The stock cooler sits on fixed pillars with no springs, so the gap is fixed and the thick factory paste fills it
  better. An MX-7 run is planned for a three-way comparison. STATUS updated.

## 2026-12-04: install.sh stopped silently on boards without /etc/sky1-hardening.conf

- From the board: `install.sh arm acpi` exited (status 2) right after "all checks passed" and armed nothing. The
  hardening opt-out (`HARDENING=speed`, #151) read `/etc/sky1-hardening.conf` with `sed | tail`; with no file, the
  normal case, sed failed, and under install.sh's `set -euo pipefail` that ended the script with no message. It hit
  `arm` and `default` on every board without the file.
- Fix: the file is only read when it is readable; no file, an unreadable one or a directory means `on`.
- The hardening tests ran the code without errexit and pipefail, so they missed it. They now run it under the
  script's own settings, and also source the whole `install.sh` and call it as `arm` does, with no file (both
  checks fail on the old code).

## 2026-12-04: armbian/build#11672 and #11673 merged

- igorpecovnik merged both Armbian PRs at 11:11 UTC: #11673 (the GPU not DMA-coherent under ACPI, 4024/4025) and
  #11672 (the `cix-p1` edge UART names, 4026). Armbian's `cix-p1` kernels now carry both fixes. STATUS updated.

## 2026-12-04: build checklist reads free space before the build folder exists (PR #156)

- `preflight-build.sh` ran `df` on `WORK`, which a first build has not made yet, so the free-space check failed with
  an empty value. It now measures the nearest folder that exists, and says so plainly when the free space cannot be
  read. Tests in `tests/test-preflight-build.sh`; docs/BOOT-PREFLIGHT.md updated.

## 2026-12-04: hardened 6.18.66 from main boots on the board

- The hardened 6.18.66 test kernel built from main (37208dc) booted cleanly at 11:40 UTC with all 8 hardening options
  in effect, `init_on_alloc` included: NPU 567 runs/s (inside its usual 530-700), vkmark 3591, all 3 devfreq devices
  up, peak 50 C, only the usual ACPI and TPM boot messages. Recorded in docs/HARDENING.md and STATUS.
- Open items: removed two stale lines (the hardening "failed the bar" note, replaced by the accepted result, and the
  test-kernel slot PR #145, merged).

## 2026-12-04: cixtech/cix-linux-main#108: SCMI perf device dropped under ACPI on 7.4

- Reported upstream that 7.4's SCMI bus skips the `perf` device on the CIX ACPI SCMI node (no
  `#power-domain-cells`), so the NPU and GPU devfreq get no perf domain. The issue has the board-tested 7.4-rc5 fix
  inline (`0006` on `kernel/7.4-rc-explore`). STATUS upstream list updated.

## 2026-12-04: armbian/build#11681: keep the Sky1 panthor changes to Sky1

- Opened "cix-p1: edge: keep the Sky1 panthor changes to Sky1, fix the build without ACPI" (`cix-7.3` 4027-4029)
  at 12:52 UTC. Board-tested on edge 7.3.7: vkmark 3725 against 3758 before, glmark2 `--validate` per-scene results
  identical; suspend not tested. STATUS upstream list updated.

## 2026-12-04: armbian/build#11681 passes suspend/resume; `rtcwake` needs no RTC cell

- Suspend/resume on the #11681 edge 7.3.7 build (13:02-13:12 UTC): 2 of 2 deep suspends with vkmark
  running, each woken by `rtcwake`. No panthor faults or GPU resets; vkmark 3708 and 3650 across the suspends and
  3717 after; glmark2 `--validate` identical; the NIC came back at 1 Gbps, NVMe read 1.1 GB/s, and the DP output
  stayed connected.
- `rtcwake` wakes the board from deep suspend with no RTC cell fitted, so suspend tests no longer need someone at
  the board. STATUS updated (the #11681 item and the untested list).

## 2026-12-04: deep suspend reset the board on my kernels: pinctrl read outside its registers

- `rtcwake -m mem` reset the board within about 10 s on the release kernel 7.3.7 (no firmware suspend handshake on
  serial), while Armbian edge 7.3.7 suspended and resumed cleanly. A 6.18.66 test boot with `no_console_suspend`
  showed the cause: an Oops in `sky1_pinctrl_suspend()` (late suspend phase, a translation fault at
  `base + 0xffffffff`), then `panic=10` rebooted the board.
- Cause: the Sky1 pinctrl driver's context save and restore (from the Sky1 patches, both tracks) walk every pad and
  access `base + pin_regs[i]`, but probe leaves `pin_regs[i]` at -1 for every pad no pin group names, which under
  ACPI is most of them. Armbian's `cix-7.3` driver has no context save, so it never touches those pads.
- First fix (`281086f`): save and restore only the pads that have a register offset. On the board (7.3) the suspend
  side was then clean (firmware handshake, RTC wake at 30 s), but resume hung: the two PCIe controllers of the NIC
  ports never got their links back ("Link up" missing, about 1 s each), the NVMe controller's resume never started,
  and 13 s later the hard-lockup detector fired on a CPU stuck in a bus access. Armbian edge brings all three links
  up in about 0.3 s each.
- The restore was the likely culprit: the context copy keeps only the mux bits (it masks the configuration bits out),
  so the restore cleared the pull and drive-strength bits of every pad the driver had set up, and under ACPI there
  are no pinctrl states that could put them back. Fix now, both tracks (7.3 `0136`, 6.18 `post/0086`, replacing the
  first version): under ACPI no context copy at all, the firmware's pads are left as they are (Armbian's `cix-7.3`
  driver has none either); DT boots skip the pads without a register offset. Both patches apply without fuzz to the
  patched driver of each track; board test (2 deep suspends per kernel) pending.
- With `791dddd` (7.3) the suspend side stays clean, but resume still fails: the NIC controllers again come back
  without "Link up", then the NVMe controller's PHY times out enabling its APB clock over SCMI ("timed out in resp",
  "phy init failed --> -110", "failed to resume noirq: error -110"), and a CPU locks up 12.5 s later. My Sky1 PCIe
  driver, the PCIe PHY driver, the GPIO driver and the mailbox match Armbian's in every function on that path
  (except the host restore routine), so the difference is most likely the order the devices resume in. Both tracks
  now build with `PM_DEBUG`, `PM_ADVANCED_DEBUG` and `PM_SLEEP_DEBUG` (as Armbian's configs), so
  `/sys/power/pm_print_times` can log every device callback in order on my kernels as it can on Armbian's.
- The `pm_print_times` run (7.3, `482890a`) showed the same order as Armbian edge, and every PCIe controller's noirq
  resume returning 0, but still no link trained and the noirq resume of the PCI devices below never returned. The
  remaining difference on that path is PERST#: under ACPI my driver maps the PERST# GPIO and asserts it in noirq
  suspend, then deasserts it during noirq resume; that GPIO controller (cdns-gpio) restores its registers only in the
  early resume phase, after noirq, so the endpoints stayed in reset while the links were trained. The CIX vendor
  driver Armbian uses never takes that GPIO under ACPI. Fix, both tracks (7.3 `0137`, 6.18 `post/0087`): under ACPI
  PERST# is left alone across system sleep (device-tree boots unchanged), and a link still down after the host
  restore now logs "link not up after resume" instead of passing silently. Both patches apply without fuzz to the
  patched driver of each track; board test (2 deep suspends) pending. Next suspect if the links still stay down: the
  host restore routine (mine is the non-HPA Cadence one that trains the links at probe, the vendor's the HPA one).
- `a71dfca` on the board (7.3): the links still stayed down ("link not up after resume" on all three controllers,
  PHY ready each time), then the noirq resume of the root ports stalled a CPU. A normal warm reboot with it was fine.
  Comparing the drivers again: under ACPI my driver never had its clocks. It binds to a platform device named
  `sky1-pcie.N.auto`, while the Sky1 ACPI clock driver registers the controller clocks under the ACPI device name
  (`CIXH2020:02`), so the lookup by device name found nothing and axi_clk, apb_clk and refclk_b were NULL. At boot the
  firmware leaves them running; across deep suspend the AXI and APB clocks are off at resume and nothing turned them
  back on, which explains both the dead links and the stalled register read. The vendor driver looks the clocks up
  by the ACPI name. Fix, both tracks (7.3 `0138`, 6.18 `post/0088`): the same lookup (a missing clock stays NULL with
  a warning), and when a link is still down after resume the devices behind it are marked disconnected, so their
  resume fails instead of stalling the CPU. Both patches apply without fuzz to the patched driver of each track. The
  host restore routines differ only in register layout naming (the Sky1 patches moved the Cadence core to the Sky1
  offsets), so I did not port the vendor's HPA routine; board test (2 deep suspends) pending.
- `00abcce` on the board (7.3): resume works (all three links up, NVMe and NICs back, NIC up, NVMe at 1.0-1.1 GB/s,
  DP connected, vkmark ran across a suspend). But after every resume logind logged "Power key pressed short" and
  powered the board off. The only input events were on gpio-keys (the power key): released at suspend, pressed at
  resume, with no interrupt on the line. The key read as held all the time: debugfs showed the active-low power key
  line idling low. Cause: my kernels apply none of the ACPI pin group resources. The firmware hands the board's GPIO
  pads, with their mux and pull-ups, to `\_SB.PVC5`, a device with nothing but PinGroupFunction resources
  ("pinctrl_hog_s0", "pinctrl_hog_s5"; the power key pad SFI_GPIO1 is in the S5 one), so the pad never got its
  pull-up. Armbian applies these groups through CIX's ACPI pinctrl support (cix-7.3 `0048`). Fix, both tracks (7.3
  `0139`, 6.18 `post/0089`): the Sky1 pinctrl driver applies the groups of such pin-only devices at probe and at
  resume; groups taken by peripherals stay with the firmware. Both patches apply without fuzz.
  (A first guess, clearing stale GPIO interrupt status, was pushed and reverted: the line had no interrupt at all.)
- `d39c72b` on the board (7.3): the hog groups applied (14 + 17 pads), the power key line read high, logind was back
  at its defaults. But the rule also caught the sound card (`\_SB.SNDC`, 4 pads), and the first resume died with an
  SError in the HDA controller's resume (`cix_ipbloq_hda_resume` sending its init verbs). Revised, both tracks (same
  patch numbers): only the `pinctrl_hog_*` groups of pin-only devices, applied once at probe as CIX's support does
  when such a device binds (no re-apply at resume).
- `53531d1` on the board (7.3): the same HDA SError on the first resume, so the sound card group was not the cause.
  The hogs power the codec: with them the HDA controller finds its ALC269 (before: "no codecs found"), and that
  exposes a bug in the CIX HDA driver's resume: it sends the board's init verbs right after
  `pm_runtime_force_resume()`, which leaves a controller that was runtime-suspended (idle audio) suspended with its
  clocks off, so the first register access faulted. Fix, both tracks (7.3 `0140`, 6.18 `post/0090`): send them on
  resume only to a running, runtime-active controller, else from its next runtime resume. Armbian's reworked driver
  sends no init verbs on resume at all.
- `49914a8` on the board (7.3.7, 2026-12-06): **passed.** Two deep-suspend cycles, each with a clean HDA resume, no
  spurious power key, all three PCIe links up, and audio playing on the analog and HDMI/DP outputs; a warm reboot
  was fine too.
- The same build on 6.18.66 (2026-12-06): **passed.** Two suspend cycles with a clean HDA resume, no spurious power
  key, three PCIe links up, audio on both cards, and a clean warm reboot. Both tracks pass.

## 2026-12-04: armbian/build#11597 ready for review

- All 21 CodeRabbit review threads on armbian/build#11597 (the CIX 6.18 fixes for Armbian `current`) were answered
  and resolved at about 17:40 UTC. The WIP label is off, the PR shows only "Needs review", and a review request went
  to igorpecovnik. STATUS upstream list updated.

## 2026-12-06: armbian/build#11597 merged

- igorpecovnik merged armbian/build#11597 ("cix-p1: bring CIX 6.18 fixes to current, fix DP detect with no sink") on
  2026-12-05 at 18:33 UTC. Armbian's 6.18 `current` kernel for `cix-p1` now carries the CIX patches and the
  DisplayPort no-sink fix. STATUS upstream list updated; no other upstream change since the morning of 2026-12-05.

## 2026-12-06: armbian/build#11681 merged; Armbian 6.18 frozen until 7.3 is LTS

- HeyMeco merged armbian/build#11681 (Sky1 panthor changes kept to Sky1, `cix-7.3` 4027-4029) on 2026-12-04 at
  13:57 UTC. Afterwards igorpecovnik and EvilOlaf agreed to leave Armbian's 6.18 `current` kernel alone until 7.3 is
  announced as LTS, so further CIX fixes for Armbian target `cix-7.3` (edge). STATUS updated; open item removed.

## 2026-12-07: GRUB without os-prober; suspend fixes pass on 7.3.7

- A USB stick left plugged into the board made `update-grub` (through `os-prober`) add GRUB entries for the OS on it.
  They lacked the sky1 options, and the boot checklist refused the next boot. The board's GRUB now has
  `GRUB_DISABLE_OS_PROBER=true`; INSTALL's "stop GRUB writing UEFI variables" section and docs/BOOT-PREFLIGHT.md now
  recommend it.
- The deep-suspend fixes on branch `fix/pinctrl-suspend-acpi` (pinctrl, PCIe, pin hogs and the HDA resume fix
  `49914a8`) passed on 7.3.7 on 2026-12-06: two deep-suspend cycles with a clean HDA resume, no spurious power key,
  all three PCIe links up, audio on the analog and HDMI/DP outputs, and a clean warm reboot. 6.18.66 passed the
  same way the same day; details in the 2026-12-04 deep-suspend entry above.

## 2026-12-07: Armbian current hangs on resume; release 7.3.7 can panic on reboot with a USB stick

- Armbian `current` as merged in armbian/build#11597 (`6.18.66-current-cix-p1`) hangs on deep-suspend resume, also
  with the system on NVMe: the firmware resume completes, then an RCU stall on CPUs 2 and 5 and a hard hang. That
  kernel has none of my suspend fixes for PCIe clocks, pin hogs and the HDA resume. Porting them to Armbian is a
  possible follow-up.
- The release 7.3.7 kernel can panic on reboot with a USB stick plugged in: a synchronous external abort in
  `xhci_portsc_readl` during the usb-storage port reset at shutdown, then the `panic=10` reset. Recorded as an open
  bug. STATUS updated.

## 2026-12-07: release v2026.12.07 prepared (deep suspend, kernel hardening)

- Release v2026.12.07 replaces v2026.12.02 (same kernel versions, 7.3.7 and 6.18.66 LTS). It is built from main at
  `0579d9f` and carries the kernel hardening set (PRs #151, #154), the deep-suspend fixes on both tracks (PR #167:
  7.3 `0136`-`0140`, 6.18 `post/0086`-`post/0090`), the SCMI clock fix (PR #138), the test-kernel slot (PR #145) and
  the boot and build checklists (PR #139). 7.3.7: 138 patches, 6.18.66: 220. The unpublished v2026.12.04 was never
  released; it predated the suspend fixes and is replaced by this one.
- `kernel.conf` points `RELEASE_TAG_DEFAULT` at v2026.12.07 for both tracks; README, INSTALL, STATUS, docs/npu.md and
  docs/packages.md name it. README lists the open reboot panic with a USB stick as a known issue.
- Build: `VERIFIED v2026.12.07: 7 assets, tracks 7 6.18, commit 0579d9f68c62b2c587e438f1afd0cb5a8b1cb1a5, SHA256SUMS 63cf84d0c1fe6b2e36fd550aeec525a2fb34fa33cf22caf1318ece76bdb55ee5`; both tracks with all 8 hardening options. Release board test of both .debs (2026-12-07):
  `orangepi6-check` good, hardening in effect, NPU 500 runs at 868/s (7.3.7) and 703/s (6.18.66), refused outside
  `render`, `HARDENING=speed` round trip on 7.3.7, apt track switches both ways clean, 3 of 3 warm reboots on 7.3.7.
  Deep suspend 2 of 2 `rtcwake` cycles per kernel on the normal entry (PCIe links up, no SError, no power key; vkmark
  across suspend 3431 and 3465). One hard lockup on CPU 3 in cycle 2 on 7.3.7, on a debug entry with
  `ignore_loglevel` and `pm_print_times`; not seen on the normal entry. USB bus count is 14 (Type-C port0 empty), as
  on v2026.12.02.
- Found in that test, now known issues in the notes and README: every resume waits about 25 s on xHCI ready
  timeouts (both kernels); once per kernel the network dropped for about 2 minutes after the first resume and came
  back by itself; a warm reboot after a suspend and resume adds one NVMe unsafe shutdown (both kernels).

## 2026-12-07: USB reboot panic: the Sky1 USB glue gated the clocks under a live xHCI root hub

- Cause of the release 7.3.7 reboot panic with a USB stick plugged in (serial log 2026-12-07 6:28 AM): at shutdown
  the xHCI shutdown only halts the controller, so the root hub and the stick stay registered. The stick's next
  command fails, usb-storage answers with a port reset, and `xhci_hub_control()` reads PORTSC. In parallel the
  Sky1 glue shutdown (`cdnsp_sky1_shutdown`) asserts the controller resets and gates its clocks; a PORTSC read
  after that is blocked by the interconnect (the firmware logged an uncorrected USB bus error) and comes back as
  the synchronous external abort in `xhci_portsc_readl`. CIX's two shutdown fixes already in my series
  (DPTSW-24991 gadget release, DPTSW-25423 IRQ quiesce) do not cover the host side, and the CIX tree has nothing
  newer. Both tracks have the same glue code.
- Fix (7.3 `0141`, 6.18 `post/0091`): the glue shutdown now unbinds xhci-plat from the host device before the
  resets and the clock gating, so `usb_remove_hcd()` disconnects the stick and waits for usb-storage to let go
  while the clocks are still on.
- USB resume timeouts: deep-suspend resumes log `timeout waiting for xhci_ready` for the USB controllers (1 to 3
  on 2026-12-06, all 10 in a v2026.12.07 release test, about 2.5 s each). `cdnsp_controller_resume()` ran the
  power-lost check and the host restart before taking the controller out of D3. CIX fixed exactly this for the
  Orange Pi ("fix opi str usb timeout", cix-linux-main `0072`), which my series had missed. Added as 7.3 `0142`,
  6.18 `post/0092`.
- Board test of both fixes (branch at `702b1b2`, 2026-12-07): baseline on the release 7.3.7 kernel, 1 panic in 4
  reboots with a USB stick plugged in and a read loop on it (SError in the `usb_stor_port_reset` path, 9:10 AM).
  7.3.7 test kernel: 6 of 6 reboots clean with the read loop, 2 of 2 deep suspends with no `xhci_ready` timeouts
  (the release had 17 in the same test), network carrier back within 4 s, vkmark 3558 before and 3572 after.
  6.18.66 test kernel (222 patches): 5 of 5 reboots clean, 2 of 2 deep suspends with no timeouts, the stick reads at
  36 MB/s, 14 USB buses, PCIe links up, vkmark 3525 and 3504. Both fixes pass on both tracks. (The uutils `dd` with
  `iflag=direct` sometimes reports "IO error: Invalid input"; that is the userspace tool, not the kernel.)

## 2026-12-07: consistency pass after v2026.12.07 and PR #170

- Checked main after the v2026.12.07 release (PR #169) and the USB reboot-panic and xHCI resume fix (PR #170):
  README, INSTALL and STATUS name v2026.12.07 as the latest release and the `--prebuilt` default, and the USB items
  agree. Updated two stale "untested" lines: suspend/resume passed on 2026-12-06. HDMI audio stays untested
  (playback runs without errors, not yet heard on a monitor), as does a real DP monitor or dock. Tidied blank lines in the open items.

## 2026-12-07: USB shutdown fix posted upstream

- The USB reboot-panic fix (7.3 `0141`, 6.18 `post/0091`) was posted at 16:48 UTC as armbian/build#11758 and
  cixtech/cix-linux-main#109. STATUS upstream list updated.

## 2026-12-07: armbian/build#11761: deep suspend for Armbian `current`

- Posted at 17:12 UTC: the fix for the `current` (6.18) resume hang found earlier today. It brings to `cix-6.18` the
  Sky1 PCIe driver, the ACPI pinctrl with the UART name fix (4026), CIX's 0070/0072 resume fixes and 4030 (HDA
  resume). On `6.18.67-current-cix-p1`, run 1 stopped at the UART naming stall (before 4026 was added); run 2
  passed 2 of 2 deep suspends. STATUS updated; the "decide whether to port" open item becomes "follow #11761".

## 2026-12-07: NVMe unsafe shutdown on a reboot after a resume: the board resets at the watchdog handover (7.3)

- The release finding (a warm reboot after a deep-suspend resume adds 1 to the NVMe SMART Unsafe Shutdowns, both
  kernels) is not the NVMe driver. At suspend the drive is shut down properly (ASPM is off behind the Cadence root
  port, so `nvme_suspend()` takes the full-shutdown path) and resume resets the controller; a power-off after a
  resume logged "shutdown complete in 42 ms".
- The one serial capture of a reboot after a resume (7.3.7 test kernel `00abcce`, 2026-12-04) shows the board reset
  at "watc...", the start of systemd's "watchdog did not stop!" line when it hands the hardware watchdog over for the
  reboot. No `systemd-shutdown` lines, no NVMe "shutdown complete", no "reboot: Restarting system" follow. Reboots
  without a suspend first finish that line and run the kernel shutdown to the end.
- Fix (7.3 `0143`): `sbsa_gwdt` now remembers the offset (WOR) it writes, and at resume logs what
  the firmware left if it differs, disables the watchdog, writes the offset back and re-enables it only if it was
  running; `start` also restores the offset. Before, resume only re-enabled it and trusted WOR. Builds clean (clang,
  W=1) on both release source trees. The 6.18 track is frozen as of 2026-12-07, so its copy of the fix is kept
  outside the build in `patches/6.18-untested/` (compile-checked, never applied by the build). Details in docs/nvme-warm-reboot.md.
- Board test (2026-12-07): on the release 7.3.7 kernel one suspend and a reboot reproduced it (Unsafe
  Shutdowns 621 after the resume, 622 after the reboot; the serial log resets 0.1 s into the shutdown with no NVMe
  "shutdown complete"). The 7.3.7 test kernel with `0143` passed: after every resume it logged "resume: firmware left
  WCS 0x0 WOR 0x0 (Linux left 0x0, 0x12a05f200), restoring", so the firmware zeroes the offset over sleep (with WOR 0,
  the next enable fires at once). 3 of 3 suspend-and-reboot cycles plus a control reboot reached "nvme nvme0: shutdown
  complete" (52 to 79 ms) and "reboot: Restarting system"; Unsafe Shutdowns stayed at 622 throughout. systemd has no
  runtime watchdog here (RuntimeWatchdogUSec=0); it starts the watchdog only for the 10 min reboot watchdog at shutdown,
  which is why only reboots after a resume were hit.

## 2026-12-07: 6.18 track frozen at 6.18.66

- I froze the 6.18 track: no further updates, releases keep 6.18.66, and new kernel fixes go to kernel 7 only.
  Armbian is expected to drop its 6.18 kernel at the end of the year.
- New `patches/6.18-untested/` (my decision: offer untested ports): 6.18.66 ports of kernel 7 fixes made after the freeze,
  compile-checked only, not board-tested, use at your own risk. No script applies it; `tests/test-untested-patches.sh`
  checks that. First patch: the watchdog resume fix (7.3 `0143`); its README also lists the 6.18.67 stable bump as
  not carried. README and STATUS link the folder.

## 2026-12-07: network gap after the first resume: a networkd race on the carrier drop

- The release test's 2-minute network gap after the first deep-suspend resume (once per kernel) leaves no trace in
  the kernel logs: on every resume enp97s0 logs Link Down, then Link Up at 1 Gbps, with no r8169 error, TX timeout
  or PCIe fault, the same in the first and second cycles and on both kernels.
- New `tools/net-resume-watch.sh` runs N `rtcwake` cycles and logs, every second for 3 minutes after each resume,
  carrier, the networkd state, the IPv4 address and route, the gateway's ARP state, a ping to the gateway and the
  RX/TX counters, plus an ARP capture and networkd's journal.
- Board run on release 7.3.7 (2 fresh boots, 4 resumes, first resume at 22-25 s of uptime, still with the 17 xHCI
  ready timeouts): no gap; ping failed only in the first second after each resume. But on one first resume networkd
  logged the same error as the release test: it dropped the DHCP leases on the carrier drop, an RA arrived in the
  same instant, and "Failed to configure NDisc route ... Nexthop id does not exist" put the link in networkd's
  Failed state. That time the DHCPv4 lease came back 0.1 s later and the network stayed up; in the release test it
  went with the 2-minute outage. So the gap is a networkd race on the resume's carrier drop, not r8169, PCIe or the
  slow USB resume, and it is intermittent.
- The gap itself on the board (release 7.3.7, 12:35 PM, 7 minutes until a power cycle): networkd hit the same
  NDisc route failure and went to Failed, then "Trying to reconfigure". This time the old DHCPv4 client got its
  lease back 31 ms before the reconfigure ran; the reconfigure then dropped that address and restarted DHCPv4, and
  no DHCPv4 address followed (DHCPv6 came back 2 s later). With no IPv4 address the board answered no ARP for it,
  so nothing on the LAN could reach it. netconsole kept sending because netpoll uses its own fixed address. The
  receive path worked: the DHCPv4 ACK and the DHCPv6 reply both arrived after resume. In the run where the network
  stayed up, the reconfigure ran before the lease came back. So it is a race inside networkd's recovery, not r8169.
- Fix: `install.sh stage` now adds `IgnoreCarrierLoss=15s` as a drop-in to the networkd `.network` file of each
  r8169 port (`50-orangepi6-resume.conf`), so networkd keeps its configuration through the carrier drop (the link
  is back within about 12 s of resume) and the race can't happen. The kernel package's purge removes it.
  Nothing changes without systemd-networkd.
- Board check (2026-12-07, 19:29 UTC): with the drop-in, 4 of 4 resumes over 2 boots were clean.

## 2026-12-07: all three v2026.12.07 resume issues fixed on main; armbian/build#11761 approved; cix-linux-main#110

- On main for the next release: the post-resume network gap (PR #176), the NVMe unsafe shutdown on a reboot after a
  resume (PR #174) and the xHCI ready timeouts on resume, with the USB reboot-panic fix. README's known issue and
  STATUS updated; STATUS gains an item for the network gap.
- armbian/build#11761 is approved, with all 40 CodeRabbit review threads answered and resolved; the WIP label is off
  and it is labelled Ready to merge.
- cixtech/cix-linux-main#110: one issue with all 41 CodeRabbit findings on CIX-owned patches from armbian/build#11597
  and #11761, plus the 4 fixes Armbian made to CIX code.

## 2026-12-07: USB host died on one resume; re-initialise the xHCI on every system resume (7.3)

- On the watchdog test kernel (7.3.7 with `0141`/`0142`), 1 of 7 deep-suspend resumes lost the USB controller that
  carries the keyboard hub: "xHCI host not responding to stop endpoint command", "HC died", `usb_dev_resume`
  returned -22 for the hub, and the next suspend aborted after 0.4 s with -22 from `xhci_suspend()` (the dead host
  was never suspended). The board stayed up.
- Cause, as far as the log shows: since `0142` the controller leaves D3 before the power-lost check, the OTG
  registers read as kept, and `xhci_resume()` restores the saved controller state instead of re-initialising it.
  Before `0142` almost every resume took the re-init path, which never failed in my suspend tests. CIX's tree
  has nothing on this. (CIX's `0068` phy dependency check, also asked about, is already in my 7.3 glue.)
- Fix (7.3 `0144`): the Sky1 platform driver sets the host's power-lost flag on every system resume, so the xHCI is
  always re-initialised and the devices on it are reset; runtime resume is unchanged. Builds clean. The 6.18 copy is
  in `patches/6.18-untested/` (compile-checked, not applied by the build).
- Board test (2026-12-07, 20:25 UTC, 7.3.7 test kernel `b7f4539`): 11 of 11 deep suspends clean, with no "HC died", no
  -22 and no xHCI ready timeouts; the keyboard and the USB stick came back every time, the stick's md5 matching.

## 2026-12-07: STATUS for the USB resume re-init fix (PR #179)

- STATUS gains an item for 7.3 `0144` (11 of 11 deep suspends clean; 6.18 copy untested only); the open items list
  it in the next release and add the Armbian `cix-7.3` follow-up after armbian/build#11758 merges.

## 2026-12-07: Armbian HDA probe oops: my DMA-pool fix goes to Armbian

- Testing armbian/build#11758 in the Armbian build framework showed an intermittent `cix-ipbloq` HDA probe oops: the
  driver's DMA pool sat on firmware-reserved (RSVL) RAM, and KASLR could place the kernel over it. My kernels have
  fixed this since v2026.12.02 (7.3 `0107`, 6.18 `post/0060`).
- Added to armbian/build#11761 as `cix-6.18/2014` (re-tested: 7 boots, 6 reboots, 2 deep suspends clean); opened
  armbian/build#11764 for edge (`cix-7.3/4031`). The #11758 description now has the board results (edge 4 of 4
  reboots and 2 of 2 suspends, `current` 6 of 6 and 2 of 2).
- Added to cixtech/cix-linux-main#110: a `config_node` bug in CIX's pinctrl patch 00485 (not hit on the Orange Pi 6).
## 2026-12-07: kernel 7 bumped to 7.3.8

Armbian moved its `cix-p1` kernels to 7.3.8 and 6.18.67 (armbian/build#11724). I moved kernel 7 to 7.3.8; the 6.18
track stays at 6.18.66, since it is frozen (entry above).

- 7.3.8: all 142 of my patches apply exactly, with no change to any patch, including the watchdog resume fix
  `0143` and the xHCI resume re-init `0144`. The NVMe debug patches, the hardening and the USB fixes stay.
- What 7.3.8 changes in files my patches also touch, checked by hand: CPPC (`cppc_cpufreq` now writes the optional
  CPPC Enable register at CPU init, and `acpi_cppc_processor_probe()` refuses an EPP register narrower than 8 bits).
  The firmware's `_CPC` (rev 3) leaves both the Enable and the EPP registers as null registers, so the probe skips
  the EPP check and the enable call returns "not supported", which cpufreq accepts. The rest is ordinary fixes: the
  reset controller unregister race, `cpufreq_driver_target()` on an inactive policy, the SCMI mailbox setup error
  path, the sched idle-group accounting, xHCI handling of a halted endpoint on a disconnected port,
  `kernel/dma/coherent.c` locking, Realtek HDA quirks.
- Chen Yu's SIS_UTIL fix is still not in 7.3.8, so `0055` stays.
- Cloud cross-build (arm64, gcc 13, the track's config with the hardening, compile check only): the Image and the
  non-Plus DTB build, and every directory a patch touches compiles with no errors. The only warnings are the known
  ones in the CIX vendor display and VPU code; none in a file 7.3.8 changed.
- What would apply to 6.18.67 (checked, not applied): every 6.18 patch applies exactly on v6.18.67 with no change,
  222 in all: the 139 Sky1 patches, including the 7 rebased in `patches/6.18.66/` (`0007`, `0011`, `0056`, `0065`,
  `0074`, `0093`, `0118`), and all 83 `post/` patches. The same CPPC change is in 6.18.67 and is equally harmless
  here. Its tree and patched directories also cross-built cleanly. So a 6.18.67 bump would only need `KV` changed
  and the folder renamed, if the track is ever unfrozen.
- Board build and test of 7.3.8 still to come: native build on the board with `preflight-build.sh`, then a one-time
  test boot with the preflight, 2 deep suspends with `rtcwake` and warm reboots.
- Merge this only together with the release that ships 7.3.8: `setup.sh --prebuilt` looks for a tarball named after
  `KV`, and v2026.12.07 has 7.3.7. Until then INSTALL still names 7.3.7 for `--prebuilt`, and docs/packages.md the
  v2026.12.07 packages.

## 2026-12-08: release v2026.12.08 prepared (7.3.8, USB and resume fixes)

- Release v2026.12.08 replaces v2026.12.07: kernel 7 moves to 7.3.8 (the bump merges just before the build), 6.18
  stays frozen at 6.18.66. Built from main at `a13a72c` (the 7.3.8 bump merge, #182). It carries the USB reboot panic fix (7.3 `0141`, 6.18
  `post/0091`), the xHCI resume timeouts fix (7.3 `0142`, 6.18 `post/0092`), the USB host re-init on every resume
  (7.3 `0144`), the SBSA watchdog restore so a reboot after a resume shuts the NVMe down (7.3 `0143`) and the
  networkd drop-in against the post-resume network gap (`install.sh`, PR #176). 7.3.8: 142 patches, 6.18.66: 222.
- `kernel.conf` points `RELEASE_TAG_DEFAULT` at v2026.12.08 for both tracks; README, INSTALL, STATUS, docs/npu.md and
  docs/packages.md name it, and the README version lines that still said 7.3.7 now say 7.3.8. README's known issues
  mark the v2026.12.07 issues fixed and list the two resume fixes 6.18.66 lacks (frozen).
- Build: `VERIFIED v2026.12.08: 7 assets, tracks 7 6.18, commit a13a72c2dde4c4768be3d27e001613a47c501a0e, SHA256SUMS c3c1412363b8ea8b001e480a248bb22891cc006fda724b77bca8c97607001026`; 142 and 222 patches applied exactly, 8 of 8 hardening options. Release board test of both .debs (2026-12-07 evening),
  both passed: `orangepi6-check` good, hardening 8 of 8 and the `HARDENING=speed` round trip, NPU 651/s (7.3.8) and
  582/s (6.18.66), 3 warm reboots, 2 `rtcwake` deep suspends per kernel (PCIe links back, no SError, USB at once,
  carrier in about 3 s), 2 reboots with a USB stick under load, apt track switch both ways. Reboot after the resumes:
  7.3.8 logged the `sbsa_gwdt` restore and kept Unsafe Shutdowns flat at 630; 6.18.66 added 1 (631), the known
  frozen-6.18 issue.

## 2026-12-08: v2026.12.08 published; armbian/build#11764 merged

- v2026.12.08 was published at 12:01 UTC and marked latest (tag on `a13a72c`, SHA256SUMS `c3c1412…`). STATUS: the
  7.3.8 section is marked released, with a publish line, and the upstream list's date moves to 2026-12-08.
- armbian/build#11764 (the HDA DMA-pool fix for Armbian edge, `cix-7.3/4031`) was merged. Armbian edge no longer
  risks the intermittent `cix-ipbloq` HDA probe oops; `current` gets the same fix with #11761. STATUS updated.

## 2026-12-08: armbian/build#11761 and #11758 merged

- Checked in Armbian's main (`466ecc2`): igorpecovnik merged armbian/build#11761 at 06:30 UTC (deep suspend for
  `current`: the Sky1 PCIe driver, ACPI pinctrl with 4026, CIX's 0070/0072 resume fixes, the HDA resume fix and the
  HDA DMA-pool fix `cix-6.18/2014`) and armbian/build#11758 at 11:26 UTC (the USB reboot-panic fix,
  `cix-7.3/4030` and `cix-6.18/2012`). With #11597 and #11764, Armbian's `cix-p1` kernels now carry every fix of
  mine that was posted to them. The Armbian HDA probe oops item is closed. STATUS and the open items updated; next
  for Armbian: the USB resume re-init (7.3 `0144`).

## 2026-12-08: Armbian main passes deep suspend on NVMe; its watchdog misses my resume fix

- Armbian main `466ecc2`, `current` 6.18.67 (with #11597, #11761 and #11758), system on NVMe, 12:15 and 12:18 UTC:
  2 of 2 deep suspends passed (PCIe, USB and the network back), and a warm reboot under USB load was clean. The
  2026-12-07 resume hang of the #11597 kernel is closed.
- The warm reboot after a resume was reset by `sbsa_gwdt` before the NVMe shutdown (Unsafe Shutdowns 631 to 632):
  Armbian lacks my watchdog resume fix (7.3 `0143`). An Armbian PR is being prepared; added to the open items.

## 2026-12-08: Armbian PRs for the watchdog and USB resume fixes

- Armbian PR 11775 (14:31 UTC): the SBSA watchdog resume restore (7.3 `0143`) as `cix-6.18/2015` and
  `cix-7.3/4033`. Board-tested on `current` and edge: a warm reboot after a resume keeps Unsafe Shutdowns flat.
- armbian/build#11776: the USB resume re-init (7.3 `0144`) for edge as `cix-7.3/4032`. Board-tested: 0 "HC died" in
  7 resumes. STATUS and the open items updated.

## 2026-12-08: cixtech/cix-linux-main#111: fold the Armbian-merged fixes into CIX's tree

- Opened at 14:37 UTC: asks CIX's maintainer to take 5 fixes that Armbian has merged into the next CIX refresh: the
  HDA DMA pool, GPU coherency, the AER storm guard (#103), the NVMe shutdown (#106) and the USB reboot panic (#109).
  STATUS upstream list updated.

## 2026-12-08: watchdog resume fix cut down for mainline Linux (board test passed)

- I am sending the `sbsa_gwdt` resume fix to mainline Linux (linux-watchdog list). The mainline form is smaller than
  `0143`: at resume it only writes WOR again from the current timeout before the watchdog can be enabled. It drops the
  saved offset, the extra check in start and the log line. Firmware 20261118 leaves both WCS and WOR at 0 after
  deep suspend, so the watchdog is disabled at resume and these do the same on this board.
- Checked first: no fix for the same problem on lore. A September 2026 patch that stopped the watchdog around the
  whole suspend transition (a different problem) was rejected and withdrawn.
- The patch is based on mainline 7.4-rc6, checkpatch-clean and builds with `W=1` on arm64 with clang and gcc.
- Branch `test/sbsa-gwdt-mainline-resume` swaps 7.3 `0143` for the mainline form, so the board can test the exact code
  before it is sent.
- Board test PASSED (7.3.8 test kernel, 10:04-10:32 AM local time): three cycles of two `rtcwake` deep suspends and a warm
  reboot, plus a control reboot. Every reboot completed its shutdown ("nvme0: shutdown complete in 41-52 ms",
  "Restarting system"); Unsafe Shutdowns stayed at 632; no WARN or Oops. The mainline form can replace `0143`.
- Left alone on purpose: `patches/6.18-untested/` keeps the larger form (6.18 is frozen, and that form is what
  armbian/build#11775 board-tested on 6.18.67), and the 7.4-rc branch keeps `0144` until its next rebase on main.


## 2026-12-08: `sbsa_gwdt` resume fix sent to mainline Linux

- I sent the watchdog resume fix (the mainline form of 7.3 `0143`: write WOR again at resume) at 17:59 UTC
  to Wim Van Sebroeck and Guenter Roeck, with linux-watchdog and stable on Cc:
  https://lore.kernel.org/r/20261208-sbsa-wor2-v1-1-d286d54fadd6@gmail.com. STATUS upstream list updated.

## 2026-12-08: SCMI sensors series sent to mainline Linux

- I sent the SCMI sensors series (2 patches and a cover letter, `Fixes: 72804d1631b3`, Cc stable) at
  20:23 UTC: https://lore.kernel.org/r/20261208-scmi-cfg-v1-0-05705bc92b5b@gmail.com. It is the upstream form of
  my 7.3 `0047` (the Sky1 firmware rejects the sensor-config call, and the driver then drops every sensor and its
  thermal zone). STATUS upstream list updated.
- The 7.4-rc6 refresh (`0f26776`, with the mainline form of the watchdog fix) passed its board test; recorded on
  branch `kernel/7.4-rc-explore`.

## 2026-12-08: watchdog fix and SCMI sensors series applied; SIS_UTIL fix in tip

- Guenter Roeck applied the `sbsa_gwdt` WOR-on-resume patch (21:31 UTC) and both patches of the SCMI sensors series
  (1/2 `firmware: arm_scmi` at 21:34, 2/2 hwmon at 21:35 UTC, per patchwork). He dropped 1/2 the next day (below).
- Chen Yu's "sched/fair: Expand SIS_UTIL scan depth for small LLC system" (the fix for my 2026-11-24 regression
  report, with my Reported-by and Tested-by) is in tip `sched/urgent` as `c8d7d8951baa` since 2026-12-07;
  not yet in Linus's tree. 7.3 `0055` is the same patch.
- STATUS and the open items updated.

## 2026-12-09: SoC re-paste 3 (Arctic MX-7) completes the three-way comparison

- Re-paste 3 on 2026-12-08, Arctic MX-7 applied as a large centre blob plus a ring around the edge, release 7.3.7,
  same cooling: all 32 runs passed, no throttling. Set A mean peak 61.0 °C (hottest 64) against the factory paste's
  60.7 (64) and Kryonaut's 67.0 (74); Set B 69.5 °C (71) against 67.7 (70) and 76.4 (79); NVMe hottest 67 °C
  against 66 and 67.
- The cooler sits on fixed pillars, so full coverage and a thick layer matter more than the paste type; none beat
  the factory paste. bench/REPASTE-AB.md, README's re-paste tip and STATUS updated; open item closed.

## 2026-12-09: HDMI audio heard on the monitor; USB shutdown panic also hits poweroff

- Release 7.3.7, 11:56 UTC: both channels play on ALSA `hw:1,3` ("HDMI/DP 4"), which drives the connected output
  (DRM connector DP-5); `hw:1,0` is silent with nothing on its port. The monitor drops about the first second of each
  new stream while it switches audio mode, which is normal for HDMI. HDMI audio moves from untested to tested in
  README (new row), STATUS and the open items. (The MX-7 re-paste result is recorded in the 2026-12-09 entry above.)
- README's known issue for the USB shutdown panic now covers poweroff too: on 2026-12-08 (23:18 UTC) the serial log
  showed a poweroff on the v2026.12.07 7.3.7 kernel with a busy USB stick panic in `xhci_portsc_readl` and reset the
  board instead of powering off. Fixed in v2026.12.08 (7.3 `0141`, 6.18 `post/0091`).

## 2026-12-09: SCMI sensors patch 1/2 dropped from hwmon; v2 sent to the SCMI tree

- Guenter Roeck dropped patch 1/2 (`firmware: arm_scmi`) at 14:58 UTC: it belongs in the SCMI firmware tree. I sent
  v2 of 1/2 at 13:50 UTC (https://lore.kernel.org/r/20261209-scmi-cfg-v2-v2-1-f753098854c3@gmail.com);
  it has Cristian Marussi's Reviewed-by and waits for Sudeep Holla. 2/2 (hwmon), applied 2026-12-08 and reviewed
  by Cristian Marussi on 2026-12-09, stays queued in hwmon but has no effect until 1/2 lands.
- Before sending, v2 of 1/2 passed a board test of the exact code (branch `test/scmi-sensors-v2`, 7.3.8 test
  kernel with 7.3 `0047` swapped for v2 1/2 plus 2/2, 7:31 AM local time): "Sensor Version 1.0", no "Error enabling
  sensor", all 20 scmi inputs and 13 thermal zones kept, readings the same as the release kernel, no WARN or Oops.
  v1 had been prepared the same way on branch `test/scmi-sensors-mainline` (2026-12-08). Both test branches are
  deleted; the patches are on lore.
- STATUS and the open item updated. The watchdog fix (applied by Guenter Roeck) and the scheduler fix (tip
  `sched/urgent`) are unchanged.

## 2026-12-09: board on v2026.12.08 through the package path

- 15:07-15:29 UTC: the board was upgraded to release v2026.12.08 (7.3.8-sky1) through the normal package path, then
  passed 4 `rtcwake` deep suspends and 4 warm reboots. NVMe Unsafe Shutdowns stayed flat at 633, with no xHCI ready
  timeouts, no "HC died" and no WARN or Oops. The board now runs v2026.12.08. STATUS updated.

## 2026-12-09: boot preflight no longer forgets kernels when the journal search is empty

- `scripts/preflight-boot.sh` refused release 7.3.8 as "not seen booting" although its own record
  (`booted-kernels`) listed it. The kernel-list builder ends with a journal search for "Linux version", which exits 1
  once the runtime journal no longer holds that line. Under `set -o pipefail` that failed the whole list, so the
  record and the running kernel were ignored too. Now each source may come up empty without failing the list, and
  `is_known` reads the list before matching (so `grep -q` stopping early can't fail it either).
- `tests/test-preflight-boot.sh`: 3 new cases with a stub `journalctl` that finds nothing (the old script fails 2 of
  them). All tests pass. `scripts/03-build.sh` does not have the board-side "built" line bug (a stale linux-7.3.7
  directory): it builds and checks `$WORK/linux-$KV` against the expected kernel.release.
## 2026-12-09: log review of 7.3.8; PHY uninitialised return and chatty drivers

- Went through the v2026.12.08 board logs (boot, 4 suspends, 3 warm reboots) line by line. Firmware-side only, no
  kernel work: the `I2C0.UXC0`-`UXC3` AE_NOT_FOUND errors (the DSDT points the USB-DP graph at Type-C controllers it
  never defines), `_PSL` failures on 8 thermal zones (passive trip points with no passive device list) and the
  missing TPM2 table. Expected: the "S" taint (A520 and A720 report different SpecSEI fields; upstream keeps the
  taint on purpose), the SCMI fast-channel -95 notes, "watchdog did not stop" at shutdown.
- 7.3 `0147`: `pcie_phy_common_init()` had no register sequence for the second PCIe PHY when the firmware sets its
  x2 port to one lane (3 lanes over 3 ports). It logged "Invalid Phy Config" on every boot and then tested `ret`,
  which was never set on that path (clang: `-Wsometimes-uninitialized`). My config zeroes the stack, so `ret` read as 0 and
  the NIC links worked by luck; without `INIT_STACK_ALL_ZERO` the PHY power-on could fail and take both NIC ports
  down. Now it keeps the firmware's PHY setup and says so. No PHY register is written.
- 7.3 `0148`: the DSP remoteproc, CIX mailbox, rpmsg polling, NPU cluster set-up and Sky1 USB glue logged at info
  level on every runtime PM step, kick, channel start or NPU job, and the release command line sends info to the
  115200-baud serial console. In the 2026-12-07 suspend test this console flush held a kworker for 21 s (an RCU
  stall). They are debug level now; the mailbox no longer prints a raw kernel address (`%px`).
- Both compile clean with clang W=1 on the v2026.12.08 7.3.8 source (the pre-existing `xhci` set-but-unused warning
  in `cdnsp-sky1.c` stays). **Passed on the board (2026-12-09, 12:32 PM, one-shot test boot):** only the new PHY info
  line, no "Invalid Phy Config"; 0 chatty-driver lines at idle, after an NPU job (20 runs) and after 2 deep suspends;
  NIC up, 6 PCIe links, 2 of 2 suspends, a clean warm reboot, NVMe Unsafe Shutdowns flat at 633.
## 2026-12-09: 30-suspend soak on 7.3.8; RTC update interrupt aborted 1 suspend

- Soak on release v2026.12.08 (7.3.8), normal entry: 30 `rtcwake` deep suspends. After every resume all 12 CPUs'
  arch timer counts kept growing, and the log had no lockup, RCU stall, "HC died", xHCI timeout, WARN or Oops.
  NVMe Unsafe Shutdowns stayed flat. The CPU3 hang after a resume seen once on 7.3.7 (2026-12-07, debug entry) did
  not come back. The six `PCB_*` SCMI sensors read 0 while the other 14 read real values (firmware side).
- One of the 30 suspends aborted with EBUSY: "rtc-rx8900: detected rtc wakeup event, block system suspend". The
  RX8900 driver turns on the chip's 1 Hz update interrupt together with the alarm, and its suspend marked the device
  suspended before turning that interrupt off, so a tick in those few ms counted as a wake event. 7.3 `0149`
  turns the update interrupt off and flushes the work before arming the wake-up. clang W=1 clean on the 7.3.8
  source. **Passed on the board (2026-12-09, 1:08-3:55 PM):** a test kernel with `0147`-`0149` ran 90 of 90 `rtcwake`
  deep suspends with no abort (suspend_stats fail 0, no "block system suspend"; the release had 1 in 30), every wake
  from the RTC, no stuck CPU, no lockup, Oops or WARN, NVMe Unsafe Shutdowns flat at 633.

## 2026-12-09: STATUS for the fixes after v2026.12.08; PHY fix posted upstream

- STATUS has a new section for what is on main since v2026.12.08: 7.3 `0147` (PCIe PHY unset return), `0148`
  (quieter CIX drivers), `0149` (rx8900 suspend abort, 90 of 90 suspends clean) and the boot preflight fix (PR 197).
- The PHY fix was posted as cixtech/cix-linux-main#112 and armbian/build#11791. The RX8900 upstream PRs are still to
  come. Open items updated.

## 2026-12-09: 6.18 ports of the PCIe PHY and RX8900 suspend fixes (untested)

- 6.18.66 has both bugs: the same `pcie_phy_common_init()` else branch with an unset `ret`, and the same
  `rx8900_suspend()` order. Ports of 7.3 `0147` and `0149` added to `patches/6.18-untested/` (6.18 is frozen; no
  script applies them). Both apply exactly on the v2026.12.08 6.18.66 source and compile clean with clang W=1. Not
  board-tested. README table updated.

## 2026-12-09: RX8900 fix and firmware ACPI report posted upstream

- The RX8900 suspend-abort fix (7.3 `0149`) was posted as cixtech/cix-linux-main#114 and armbian/build#11793.
- The firmware ACPI report (dangling `UXC0`-`UXC3` references, `_PSV` without `_PSL`, no TPM2 table, zero `PCB_*`
  sensors, the PCIe lane-split value, the `_CPC` null registers) was posted as cixtech/bios#10.
- armbian/build#11791 (PCIe PHY fix) was approved by igorpecovnik and labelled ready to merge.
- STATUS: armbian/build#11775 and #11776 marked merged (2026-12-08 15:50 and 15:49 UTC). Open items updated.

## 2026-12-09: guard against pull request text that closes other issues or pull requests

Merging this repository's PR 202 closed an approved Armbian pull request (PR 11791, reopened at once): its body put
the word "fix" right before that pull request's reference, which GitHub reads as a closing keyword, across
repositories and under the merger's name. A written rule against the wording was not enough, so it is now refused
mechanically ([docs/PR-TEXT-GUARD.md](docs/PR-TEXT-GUARD.md)):

- `scripts/check-closing-keywords.sh`: finds close/fix/resolve (any form, any case, optional colon) before a hash
  reference, owner/repo reference, GH- reference or issue/pull URL, also across line breaks and through markdown.
  Checks files, stdin, a commit message (`--commit-msg`) or a local range (`--range`).
- `.githooks/commit-msg`: the same check at `git commit` (`git config core.hooksPath .githooks`).
- `scripts/gh-pr.sh`: the only way to create, edit or merge a pull request. Checks the title, body and every commit
  first and calls nothing on GitHub after a hit; re-checks the live pull request afterwards; before a merge also
  refuses when GitHub lists issues the merge would close, and refuses `--admin`, `--fill`, `--web`, `--editor` and
  `--template`. Works with `--repo` for other repositories.
- `.github/workflows/pr-text-guard.yml`: check `closing-keywords` on every open, title/body edit and push. Made
  required (with no bypass, admins included) by the ruleset in `.github/rulesets/main-closing-keywords.json`, one
  `gh api` command in the doc.
- `tests/test-closing-keywords.sh`: 54 checks, including the exact PR 202 wording, the hook in a real `git commit`,
  and the wrapper never reaching `gh pr create/edit/merge` after a refusal (stub `gh`).

## 2026-12-09: install docs walked through again as a new owner (v2026.12.08)

I read README, INSTALL and the `setup.sh --prebuilt` path again as someone with a new board, against release
v2026.12.08. The release's asset names and its `SHA256SUMS` (`c3c1412...`) match what `setup.sh` downloads and what
the docs name. The script changes from the 2026-12-02 walkthrough (`--prebuilt` needs only github.com, about 3 GB
and no build tools; the Mali firmware package is named; the firmware date is checked) are all in. Doc changes:

- INSTALL step 3: Armbian's UEFI arm64 page now lists 26.11.3 and also offers ISO, cloud and Debian images, and
  Armbian has an Orange Pi 6 board page with images of its own. The guide now says which file to take (Ubuntu 26.04
  "Resolute" Minimal (CLI), standard `.img.xz`) and that it is tested on the generic UEFI image only.
- INSTALL: the "stop GRUB writing UEFI variables" step says that the boot checklist `setup.sh` offers before the
  reboot refuses until it is done; step 5 explains that checked reboot line (`SERIAL_CAPTURE=none NETCONSOLE=none`
  without a serial adapter or log host).
- README quick start and INSTALL step 4: `sudo apt-get update` before installing git, so a fresh image with empty
  package lists does not fail on the first command.
- INSTALL: the 6.18.66 option says the track is frozen and lacks two resume fixes; the full-load item no longer
  calls a swap back to 20261019 "still to do".
- README known issues: the kernel 7 item adds the 10 h rerun (20 of 20 builds) and the 11.7 h crash hunt on 7.3.7,
  and no longer sends readers to the frozen 6.18.66 as "the most proven kernel".
- Link anchor `#firmware-20261118-2026-11-2829` in `bench/CRASH-ANALYSIS.md` was misspelled in README and three bench
  files (link fix only).
- `setup.sh --prebuilt` installs no compiler, so on an image without gcc its `packages` step printed
  "gcc: command not found" next to an `ok` line. It now says "system gcc: not installed; only a source build needs
  it" (`tests/run.sh` passes).

## 2026-12-10: Armbian PHY and RX8900 PRs board-tested; 7.4-rc6 refresh passed

- Armbian edge build with PR 11793 (RX8900 suspend abort, 7.3 `0149` as Armbian `cix-7.3`): **PASS** at 01:49 UTC,
  30 of 30 `rtcwake` deep suspends, 0 aborts, NVMe Unsafe Shutdowns flat at 633.
- Armbian edge build with PR 11791 (PCIe PHY unset return, 7.3 `0147`): **PASS** at 02:07 UTC, no
  "Invalid Phy Config" line, all 6 PCIe links up, 2 of 2 deep suspends.
- Branch `kernel/7.4-rc-explore` refreshed to `32f4a35` (7.4-rc6 with 7.3 `0147`-`0149` carried as `0148`-`0150`):
  all 144 patches apply exactly; board test **PASS** at 02:42 UTC, 2 of 2 deep suspends, Unsafe Shutdowns flat.
  One difference: NPU `mobilenet_v2` takes 1.70 ms per inference on 7.4-rc6 against 1.33 ms on 7.3.8 (about 28%
  slower); not yet looked into.
- STATUS upstream items updated with the two Armbian board results.
- Two older HISTORY lines (2026-12-03 and 2026-12-08) put an Armbian reference right after a heading ending in
  "fix"/"fixes", which `scripts/check-closing-keywords.sh` refuses; they now say "Armbian PR 11672" and "Armbian PR 11775".

## 2026-12-10: kernel 7 can be built and released on a mainline X.Y tag

- Preparing the move of the kernel 7 track from 7.3.y to 7.4 on the day 7.4 is tagged (expected around
  2026-12-20), not only from 7.4.1. kernel.org publishes a mainline release as `linux-7.4.tar.xz`, signed by Linus
  Torvalds, which unpacks to `linux-7.4/`, while the kernel calls itself 7.4.0. Stable releases (7.3.8, 6.18.66,
  7.4.1, ...) are `linux-X.Y.Z.tar.xz`, signed by Greg Kroah-Hartman.
- `kernel.conf` now derives from `KV` the tarball's name (`KSRC`) and the one key its signature must be from
  (`KSRC_KEY`): for `KV=X.Y.0` it is `linux-X.Y` and Linus Torvalds' key (`KERNEL_MAINLINE_SIGNING_KEY`, pinned by
  fingerprint), otherwise `linux-$KV` and `KERNEL_SIGNING_KEY` as before. `02-fetch-patch.sh`,
  `package-release.sh` and `preflight-build.sh` fetch, check and unpack that tarball; the new
  `guard_unpack_kernel` (`scripts/lib-guard.sh`) renames `linux-X.Y/` to `linux-X.Y.0/`, so the tree, the release
  assets and the packages are named 7.4.0-sky1.
- The boot preflight's keep check and two tests named `patches/7.3`; they now read `LOCAL_PATCHES` from
  `kernel.conf`. Moving track 7 to 7.4 is then `KV=7.4.0` and `LOCAL_PATCHES=patches/7.4` in `kernel.conf` plus the
  new patch folder. The keep check also guards Chen Yu's SIS_UTIL fix (`0055`) on track 7 until a stable kernel
  that contains it is out and the track is built on it.
- Tests: the release test now also packages a stub kernel 7 on 7.4.0 end to end (and fails without this change);
  the source pin test checks the tarball name and key for stable and mainline versions. Pointing track 7 at the
  7.4-rc6 series as `patches/7.4` with `KV=7.4.1` also passed the whole suite.
- No change to what is built or released today: 7.3.8 and 6.18.66 are stable releases, so their tarball, key and
  tree names are exactly as before; release v2026.12.08 unchanged.
- All 144 patches of the 7.4-rc6 series apply exactly to mainline as of 2026-12-09 (`07aa4b02`, after rc6).

## 2026-12-10: scheduler RFC tested; 7.4 release plan; return-claim wording

- Usama Arif's LKML RFC "sched/fair: Use the idle hint to bypass SIS_UTIL on !SMT asym systems" tested on the board:
  7.3.8 against 7.3.8 plus the RFC, ABA order, 2026-12-10 03:07 to 10:47 UTC. Build Set A 20 of 20 per kernel,
  -0.2% (noise); full-load Set B 12 of 12, -0.2% (edge of noise); llama-bench within ±1%; no WARNING, Oops or
  lockup on the RFC kernel. Neutral on this system, as expected for a small asymmetric one. Tested-by sent to LKML.
  New [bench/SCHED-IDLE-HINT-RFC.md](bench/SCHED-IDLE-HINT-RFC.md); STATUS upstream list updated.
- Release plan: release track 7 moves to the mainline `v7.4` release, not 7.4.1; the release path supports it since
  PR 208 (entry above).
- `0055` (Chen Yu's SIS_UTIL fix) stays until a stable kernel that contains it is out and track 7 is built on it.
  STATUS and the open item say so.
- I am not pursuing a return claim for the board. `bench/RMA-EVIDENCE.md` now says so at the top and stays as a
  summary of the fault on firmware 20261019; `bench/CRASH-ANALYSIS.md` no longer calls it a return-claim summary.

## 2026-12-10: Armbian PCIe PHY PR merged; 200-suspend soak; display-after-resume bug

- Armbian PR 11791 (the PCIe PHY unset return, 7.3 `0147`) was merged by igorpecovnik at 18:26 UTC.
  cixtech/cix-linux-main#112 is still open.
- Suspend soak on release 7.3.8 (v2026.12.08), 11:42 to 17:54 UTC: 200 of 200 `rtcwake` deep suspends clean (two runs
  of 33 and 167 cycles), NVMe Unsafe Shutdowns flat at 633.
- New bug: after a deep suspend HDMI loses hot-plug detect at the first resume, so the monitor stays dark. Reproduced
  on 7.3.8; fix candidate 7.3 `0154` (pinctrl hog and PS185 pad restore at resume) is under board test. STATUS,
  README known issues and the open items updated.

## 2026-12-10: HDMI after a deep suspend fixed (7.3 `0150`-`0154`)

- Cause (board captures 2026-12-10): the HDMI output is DP04 behind a PS185 DP-to-HDMI bridge. Deep suspend loses
  the SoC's pad setup. The firmware sets the bridge's pad (I2S2_TWS as GPIO074 with pull-up, ACPI group
  `pinctrl_dp_to_hdmi_ps185`) at boot, but my pinctrl driver has no ACPI pin groups and never sets it again (CIX's
  driver re-applies it at every resume). So from the first resume the pad sat at its reset function (0x5c instead of
  0xc4), the bridge never raised hot-plug detect, and the monitor stayed dark. The 14 ACPI hog pads that `0139`
  applies at probe were reset the same way.
- Three display-stack bugs kept it dark even when HPD was back: the resume modeset ran before the monitor answered
  and the skipped stream was never retried; the discard path in linlon-dp never resumed the console's DRM client, so
  every later hot-plug event was only queued; and a monitor change during sleep left a stale "connected".
- Fixes: 7.3 `0150` (retry a skipped enable once the sink answers: link-status BAD plus a hotplug event), `0151`
  (unset return in the DP PHY training helper, clang warning), `0152` (resume the DRM clients on the discard path),
  `0153` (check HPD once, 1 s after resume), `0154` (pinctrl-sky1: apply the bridge's ACPI group with the hogs and
  write every applied pad back in resume_early; `pinctrl_sky1.acpi_restore=0` turns that off, also at run time).
  clang W=1 clean, checkpatch clean.
- **Passed on the board (2026-12-10, 18:35-18:49 UTC), by HPD and stream readings:** test kernel 7.3.8 + `0150`-`0154`. With the restore off,
  HPD was lost after the first resume (as on the release). With it on, 8 of 8 resumes: HPD 1 at +1 s, link
  trained and stream on by +3 s, "restored 15 of 15 ACPI pads", pinconf-pins the same as at boot, no WARN or Oops.
  The first enable still lands before the monitor answers on about half the resumes; `0150` retrains about 0.4 s
  later. Once, a second full modeset followed 10 s after a resume (cause not found; HPD and the stream stayed up in the readings). The picture was confirmed by
  eye at 19:46 UTC (entry below).
- 6.18 ports of all five in `patches/6.18-untested/` (they apply exactly on 6.18.66 and compile clean; 6.18 is frozen).

## 2026-12-10: docs for the display-after-resume fix

- STATUS: the display-after-resume item is fixed on main (PR 212), board-passed by HPD and stream readings over 8 of 8
  resumes; upstream waits for an Armbian edge board test of `cix-7.3` 4036-4039. README keeps the known issue until a
  release carries the fix and says it is fixed on main.
- The PR 212 entry above now gives its test time in UTC, and says the picture is not yet confirmed by eye.

## 2026-12-10: display after resume confirmed by eye

- At 19:46 UTC the monitor showed the board's text console after the resumes on the 7.3.8 + `0150`-`0154` test
  kernel, which confirms the HPD and stream readings. STATUS and the PR 212 entry say so; the open item no longer
  has a "confirm by eye" step.

## 2026-12-10: Armbian edge port of the display-after-resume fix board-tested

- Armbian edge build with `cix-7.3` 4036-4039 (the Armbian form of 7.3 `0150`-`0153`): **PASS** at 20:09 UTC, judged
  from the board's readings, not by eye. Without the patches, one suspend lost the picture; with them, the picture
  was back about 1 s after waking on 5 of 5 resumes, with no errors. The Armbian and CIX posts are next. STATUS and
  the open item updated.

## 2026-12-10: display-after-resume fix posted upstream

- Posted about 20:27 UTC as cixtech/cix-linux-main PR 115 (4042-4045) and armbian/build PR 11810 (4036-4039), both
  open. `0154` stays mine only (CIX's ACPI pinctrl already re-applies the bridge's pad). STATUS (post-release item and
  upstream list) and the open item updated.

## 2026-12-10: tests no longer fail at random ("| grep -q" under pipefail)

- `tests/run.sh` failed now and then and passed on a re-run. Reproduced under CPU load: `test-install` failed 2 of 8
  runs, each time on a different source check such as `sed -n '/^f() {/,/^}/p' install.sh | grep -q need_board`.
  Cause: under `pipefail`, `grep -q` exits at its first match, and if the producer is still writing it dies of
  SIGPIPE (status 141), so the whole pipeline counts as failed although the text matched. How often it hits depends
  on scheduling.
- Fix: every such pipe now reads `| grep >/dev/null PATTERN`, which reads all its input (15 lines in 4 test files).
  `tests/run.sh` refuses a test file that pipes into `grep -q` again.
- The same pattern was in 21 lines of scripts that run with `pipefail`: `scripts/install.sh` (16, its self-checks
  after writing the GRUB entries and the boot log area, which `die` on a miss), `scripts/nic-power.sh` (2),
  `scripts/preflight-boot.sh` (2) and `tools/netconsole-selftest.sh` (1). Same change there; behaviour is otherwise
  unchanged.
- Checked under load (6 CPU burners on 4 CPUs): `test-install` 30 of 30, every other suite 6 of 6, then a plain
  `tests/run.sh` pass.

## 2026-12-10: netconsole selftest knows a built-in netconsole

- On release 7.3.8 netconsole is built in, so `tools/netconsole-selftest.sh` proved nothing there: `modprobe` did
  nothing, `lsmod` could not see it, and its "network logging started" check matched the line from boot. Found on the
  board while testing PR 217.
- Built in (`/sys/module/netconsole` present, not in `/proc/modules`): it no longer loads anything. It lists the
  enabled targets (configfs, or `netconsole=` on the command line), refuses when none sends to the conf's
  `REMOTE_IP`, then sends the tag only and says that only the tag on the log host proves the path.
- As a module (Armbian's kernel): unchanged, except that "started" must now be a new line from this load (a count
  before and after), so an older line in the buffer no longer passes.
- New `tests/test-netconsole-selftest.sh` (17 checks): both cases, a disabled target, a target to another host, a
  command-line target, an already loaded module and a load that does not start.

## 2026-12-11: release v2026.12.11 (HDMI after a deep suspend, PHY and RTC fixes, 7.3.8)

- Release v2026.12.11 from main `8a7f5ce`: kernel 7 on 7.3.8 with 150 patches (v2026.12.08 had 142): `0147` (PCIe PHY
  unset return), `0148` (quieter CIX drivers), `0149` (RX8900 suspend abort), `0150`-`0154` (HDMI after a deep
  suspend), and `0143` in its mainline form (PR 189). 6.18 stays frozen at 6.18.66 (222 patches, unchanged); its
  package is rebuilt only for the new tag and the script changes since v2026.12.08.
- Scripts in the packages since v2026.12.08: `install.sh` self-checks no longer fail at random under `pipefail`
  (PR 217); netconsole selftest knows a built-in netconsole (PR 218); kernel 7 can build on a mainline X.Y tag (PR
  207/208, no change for 7.3.8).
- Build: `VERIFIED v2026.12.11: 7 assets, tracks 7 6.18, commit 8a7f5ce2bdc2a1fd1b790e5cb6f0880608eaebdc, SHA256SUMS 37b659a5e80273ba7ade25a9c902c56ed40bdc8455d9c66e31481ae13a220090`.
- Release board test of the 7.3.8 package (2026-12-10, 23:09-23:35 UTC): first boot through the normal default entry
  ("Sky1 (acpi)", Armbian as the fallback), not a one-shot entry, after the boot checklist passed. `orangepi6-check`
  all good, hardening 8 of 8 and the `HARDENING=speed` switch and back, NPU 608 runs/s (500 runs, `render` member),
  no "Invalid Phy Config", 6 PCIe links, 14 USB root hubs, no info lines from the quieted CIX drivers, netconsole
  selftest tag on the log host. 10 of 10 `rtcwake` deep suspends clean (counted in that boot's journal; the saved
  dmesg had wrapped past the first), each with "restored 15 of 15 ACPI pads" and the HDMI hot-plug and stream
  registers as at boot (judged by the registers, not by eye). No suspend aborts or xHCI ready timeouts. 3 warm reboots (one right
  after the resumes, two with a USB stick being read) clean; NVMe Unsafe Shutdowns flat at 634 (judged by that count).
- 6.18.66 is carried, not board-tested for this release: the same kernel as v2026.12.08, rebuilt for the tag. Its
  package got a first boot, 2 deep suspends and 2 warm reboots before the test was stopped on purpose; as known, the
  reboot after a resume added 1 unsafe shutdown (633 to 634) and HDMI hot-plug detect read 0 after each resume.
- Published 2026-12-11 00:23 UTC; `scripts/verify-release.sh --download v2026.12.11` VERIFIED. `kernel.conf` makes it the
  `--prebuilt` default for both tracks; README, INSTALL, STATUS, docs/packages.md and docs/npu.md updated.

## 2026-12-11: six fixes from a log and clang review of v2026.12.11 (7.3 `0155`-`0160`)

- Read the logs of the v2026.12.11 release test and built the CIX driver folders of the 7.3.8 release source with
  clang (`LLVM=1 W=1`) and the release `.config`. My kernel sets `CONFIG_INIT_STACK_ALL_ZERO`, which hides unset
  values at run time, so the build warnings found three of these.
- `0155`: `pci-sky1` printed the kernel addresses of its mapped registers with `%px` at info level (9 lines a boot,
  readable by any user while `dmesg_restrict` is 0). They are now debug lines that print the resource, not the
  address.
- `0156`: every resume logged 3 "spurious AER irq (aer_nf)" warnings (release 7.3.8, v2026.12.11). The IRQ core replays
  the edge latched while device interrupts were off, and the AER status is clear by then. The first such interrupt
  per line within 1 s of resume is now a debug line; a later one still warns.
- `0157`: the linlon-dp plane check called `drm_dbg_atomic(kcrtc->base.dev, ...)` before `kcrtc` was set, when a
  DRM master put a plane on a disabled CRTC. With `CONFIG_DRM_USE_DYNAMIC_DEBUG` off the argument is evaluated, so
  this is a NULL pointer oops. It came with the Sky1-Linux forward port (my `0012`); CIX's own driver uses
  `DRM_DEBUG_ATOMIC` and is not affected. Not on 6.18 (that series uses the CIX form).
- `0158`: `pci-sky1` used unset values on three error paths: the bridge init return when the firmware gives no
  bus range, the PHY status read for an unknown register, and the debugfs link speed name.
- `0159`: the CIX ASoC card left the MCLK divider unset for a sample rate it has no setting for; it now refuses that
  rate.
- `0160`: one of 10 suspends in the board test of `0155`-`0159` was cut short by "rtc-rx8900 ... detected rtc wakeup
  event", the case `0149` was meant to stop. Most likely (from the code; the log can't show it), the RTC core's
  alarm work called the driver's set_alarm during suspend, and that turned the 1 Hz update interrupt back on after
  `0149` had turned it off. `0149` alone had passed 90 of 90, so it is rare. The driver now keeps it off from
  suspend to resume, clears a latched update flag, and waits for its interrupt and work to finish before the wake-up
  is armed.
- 6.18 ports of `0155`, `0156`, `0158`, `0159` and `0160` are in `patches/6.18-untested/` (compile-checked only; the
  `0160` port applies after the `0149` port there).
- Board test of `0155`-`0159` (2026-12-11, 12:16-12:34 UTC, test kernel on 7.3.8): no `vaddr` lines, no spurious AER
  lines, HDMI back after 9 of 9 completed suspends, NVMe Unsafe Shutdowns flat at 634, USB, Ethernet, PCIe, GPU and
  NPU as before; 1 of 10 suspends cut short by the RTC (this led to `0160`).
- Board soak of `0155`-`0160` (2026-12-11, 13:40-17:18 UTC, main `295b36e` plus `0155`-`0160` on 7.3.8): **200 of
  200** `rtcwake` deep suspends (`suspend_stats`: 200 successes, 0 failures), no "detected rtc wakeup event", no
  spurious AER lines, HDMI good at all 20 checks, NVMe Unsafe Shutdowns flat at 634, and an RTC alarm set after the
  soak fired on time.
- Seen in the soak, not explained yet: the rx8900 interrupt ran at about 2 per second while an alarm was pending,
  and 3 of about 35 journaled resumes logged a DP link-status "clock_recovery_ok[NO]" line (HDMI came back each time).
- Not changed: the GPU devfreq warning "Couldn't update frequency transition information" once a boot. Under SCMI
  performance control the GPU clock reads 900 MHz, which is not one of its OPPs (72 to 1000 MHz).

## 2026-12-11: Armbian display PR approved; 7.4-rc6 port passed with the display fixes

- armbian/build PR 11810 (the display-after-resume fix, `cix-7.3` 4036-4039) was approved by EvilOlaf.
  cixtech/cix-linux-main PR 115 is still open.
- Branch `kernel/7.4-rc-explore`: `1ad3e6b` (7.4-rc6 with 7.3 `0150`-`0154` carried as `0151`-`0155`) passed its
  board test, 3 of 3 `rtcwake` deep suspends with HDMI back after each. The branch is now at `27cbb06`, which also
  carries 7.3 `0160` as rc6 `0156`.

## 2026-12-11: RX8900 follow-up and linlon-dp check posted upstream

- 7.3 `0160` (RX8900: keep the update interrupt off for the whole suspend) added to cixtech/cix-linux-main PR 114 as
  `patches-7.3/4046`. The Armbian copy for PR 11793 waits for its edge board test.
- 7.3 `0157` (linlon-dp plane check NULL pointer) posted as Sky1-Linux/linux-sky1 PR 51 (`patches-next` 0047).
- Branch `kernel/7.4-rc-explore` is at `ea2d916` (one docs commit after `27cbb06`).
- STATUS (post-release item and upstream list) and the open items updated.

## 2026-12-11: four small fixes from a review of the other CIX drivers (7.3 `0171`-`0174`)

From a clang `LLVM=1 W=1` build and a read of the CIX drivers my earlier sweeps did not cover:

- `0171`: the USB3 PHY probe tested the apb clock twice instead of the ref clock, so a failed ref clock lookup
  went on to `phy_init()` with an error pointer.
- `0172`: the PDC interrupt controller's probe called `__init` code (a late probe or a sysfs rebind jumps into
  freed memory); bind attributes are now suppressed, and the ioremap check and error path are corrected.
- `0173`: operator precedence in the Sky1 watchdog restart (`!wcs_val & ENABLE`); no CIXH1005 on this board, latent.
- `0174`: every Type-C role change looked the four USB controller clocks up again with `devm_clk_get()` and never
  released them.
- 6.18 ports in `patches/6.18-untested/` (compile-checked only).
- Checks: clang W=1 on 7.3.8 and 6.18.66, no new warnings. Board test 2026-12-11: I booted a 7.3.8 test kernel
  carrying these four on my Orange Pi 6; 10 of 10 `rtcwake` deep suspends, USB and HDMI the same as at boot after
  each, and the board went back to the release kernel.

## 2026-12-11: GPU frequency reporting and a DP teardown race (7.3 `0161`, `0162`)

- Three leads left over from the v2026.12.11 review, worked from the code and the saved logs while the board ran a
  soak, then board-tested.
- `0161`: under SCMI perf (the GPU's DVFS on Sky1) panthor reported the core clock rate as the GPU frequency: 900
  MHz at all times, not one of the six OPPs (72-1000 MHz). After each devfreq monitor resume this logged
  "Couldn't update frequency transition information" (once a boot on 7.3.x) and lost the time in state; the
  `simple_ondemand` governor scaled from 900 MHz instead of the OPP in use, so it went to 1000 MHz at 40-45% busy;
  `cur_freq` and the fdinfo `drm-curfreq` (gpu_top) showed 900 MHz. It now reports the OPP last set, and a skipped
  set reports the OPP still in use. Platforms without SCMI perf are unchanged.
- `0162`: "clock_recovery_ok[NO], chanel_eq_ok[NO]" in 3 of the 35 deep suspends the 0160 soak log covers (and at
  one reboot) comes from the suspend side, not the resume: the HPD IRQ work checked (and retrained) the DP link
  between stream off and core off, after the bridge saw the video stop. The check is now skipped while no stream
  is on; the next enable trains the link anyway. HDMI came back after every resume before and after.
- RX8900 interrupt at about 2 a second while an alarm is pending (0160 soak): no patch. The CIX driver turns the 1
  Hz update interrupt on with every armed alarm, because the chip's alarm only has minute resolution, and the RTC
  core then re-arms the alarm on each tick. The second interrupt each second is most likely the level-low line
  still asserted when the work re-enables the IRQ, so the work finds nothing to do. It costs a few I2C transfers a
  second while awake with an alarm pending, and `0149`/`0160` keep it off during a suspend.
- 6.18.66 ports in `patches/6.18-untested/` (compile-checked only): the governor part of `0161` (6.18 has no
  `get_cur_freq()`, so no warning there) and `0162` unchanged.
- Checks: both patches apply on the v2026.12.11 7.3.8 source and build with clang `LLVM=1 W=1` and the release
  `.config` with no new warning; same for the 6.18.66 ports.
- Board test 2026-12-11: I booted a 7.3.8 test kernel with both on my Orange Pi 6. The GPU clock now reads 72 MHz
  idle and 1000 MHz under load (release: 900 MHz at all times); glmark2 4312 against 4333 on release. 20 of 20
  `rtcwake` deep suspends worked, 2 of them with the GPU busy, and the DP link error did not appear once. The
  board went back to the release kernel.
- Armbian: the `0160` follow-up (`cix-7.3/4040`) passed an Armbian edge build on my board (150 of 150 `rtcwake`
  deep suspends, no aborts) and is posted as armbian/build PR 11824, to merge after PR 11793.

## 2026-12-11: SECURITY.md and a coordinated disclosure notice

- I reported security problems in CIX vendor kernel code this repo carries privately to CIX, and CVE IDs have
  been requested; the fixes stay out of this repo until the window ends (mid-January 2027) or CIX ships its own.
  The new `SECURITY.md` says so, without details, and says how to report a security problem privately; README
  links it.

## 2026-12-12: README says how this project is built

- New README section "How this project is built", right after the introduction: I build this project with heavy use
  of an AI assistant, I direct and verify the work on my own board, and every commit is mine to answer for.

## 2026-12-12: README build section made exact

- "How this project is built" now says every kernel 7 patch is tested on my board and the 6.18 ports are marked
  untested (they are compile-checked only), instead of "every patch is tested".

## 2026-12-12: a tally of my fixes sent upstream

- [docs/UPSTREAM-CONTRIBUTIONS.md](docs/UPSTREAM-CONTRIBUTIONS.md) lists every fix I wrote that went to Armbian, CIX,
  mainline Linux and Sky1-Linux, with a link and a status for each: 13 Armbian PRs merged (28 of my patch files ship
  in `armbian/build`), 3 Armbian PRs open, 8 CIX PRs and 3 issues open, 2 patches applied in mainline, 4 Sky1-Linux
  PRs open. It also lists my repo patches that are not sent upstream (yet).

## 2026-12-12: no end date in the disclosure notice

- `SECURITY.md` no longer gives an end date: the fixes stay private until CIX ships its own or the coordinated
  disclosure window ends. The open item says the same.

## 2026-12-12: Armbian RX8900 PR approved

- armbian/build PR 11793 (the RX8900 suspend-abort patch, 7.3 `0149`) was approved by iav and igorpecovnik and is
  ready to merge. Its follow-up (7.3 `0160`) is armbian/build PR 11824, to merge after it. STATUS updated.

## 2026-12-11: RX8900: clear only the update flag at suspend (7.3 `0175`)

- Review of the Armbian copy of `0160` (PR 11824, by CodeRabbit): when the suspend drops a latched update flag, it
  read the flag register and wrote it back without UF. The flags are cleared by writing 0 and kept by writing 1, so
  an alarm flag set in the few microseconds between the read and the write was cleared too, and that alarm lost.
  `0175` writes 1 to every bit but UF. The same change goes into the `4046` (CIX PR 114) and `4040` (Armbian PR
  11824) files.
- Also checked: an alarm that fired before the suspend started is handled as a normal alarm and the suspend goes on
  (with no wake-up timer, since the alarm time has passed). That is how the driver behaved before `0149` and `0160`
  too; `0160` only makes sure such an alarm is delivered before the device is marked suspended. No change.
- 6.18 port in `patches/6.18-untested/` (after the `0160` port). Checks: clang `LLVM=1 W=1` on 7.3.8 and 6.18.66, no
  warnings.
- Board test 2026-12-11: I built release 7.3.8 with `0175` added and ran it on my Orange Pi 6: 100 of 100
  `rtcwake` deep suspends, none aborted; an RTC alarm fired on time before and after; HDMI connected at all 10
  checks, no kernel warnings, NVMe unsafe-shutdown count unchanged. The board went back to the release kernel.

## 2026-12-12: patch headers: authorship, sign-offs, diff headers and file modes

Header and mode changes only: the code of every changed patch is the same, byte for byte.

- 7.3 `0044`-`0054` were exported with `From: orangepi6 kernel-7 port`, no address and no `Signed-off-by`, which
  `git am` refuses. They are my own fixes from the first kernel 7 boots (see 2026-11-19 and 2026-11-21; `0048`
  restores the effect of a Sky1 LTS patch with my own code, and its message says so), so they now carry my name,
  address and sign-off, and the subsystem prefixes are back in the subjects (`PCI: sky1:` instead of `PCI sky1`).
- My sign-off added where it was missing: 7.3 `0056`, `0058`, `0135`; 6.18 `post/0001`-`0004`, `post/0012`,
  `post/0085`. CIX's RX8900 driver (7.3 `0059`, 6.18 `post/0014`) keeps Jianfeng Liu as its author and gets my
  sign-off as the one who refreshed it, as the other CIX patches here already have. The Sky1-Linux exports (7.3
  `0001`-`0043`, the refreshed 6.18 patches) are left as they are.
- The plain diffs got `diff --git` headers: 7.3 `0058`, `0103`, `0104`; 6.18 `post/0001`, `0002`, `0056`, `0057`.
- The NPU driver (7.3 `0016`) and the RX8900 driver (7.3 `0059`, 6.18 `post/0014`) created their sources as
  executable (100755). They are 100644 now, and so is the mode in every later patch on those files (7.3 `0036`,
  `0043`, `0046`, `0056`, `0094`, `0123`, `0134`, `0148`, `0149`, `0160`; 6.18 `post/0047`, `post/0075` and the two
  RX8900 ports in `patches/6.18-untested/`): `git apply` keeps a file's mode but warns when a patch's `index` line
  names another one. On 6.18 the NPU driver comes from the Sky1 series as 100755, so `post/0012` and
  `post/0084` keep that; the 7.3 VPU, r8125 and display sources from the Sky1 export (`0012`, `0013`, `0015`) are
  also still 100755.
- Stale references in patch messages: 7.3 `0104` and 6.18 `post/0057` named "6.18.64 post/0055", and 7.3 `0092`
  "6.18.64 post/0045" (now "6.18"); "folded into 0052" in 7.3 `0087` and 6.18 `post/0041` means CIX's 0052 (here 7.3
  `0083`, 6.18 `post/0038`); "folded into 0025" in 7.3 `0062` means CIX's 0025 (here `0063`).
- 7.3 has no `0145` or `0146`: no patch on main has had those numbers since the v2026.12.08 release (`0147`, PR 198,
  came right after `0144`), so nothing is missing there.
- `patches/6.18-untested/README.md`: apply the ports in table order, since a shell glob puts the `0160` port before the
  `0149` port it needs; and 7.3 `0148` (log levels only) and `0157` (a bug the 6.18 series doesn't have) are not
  ported, on purpose.
- Checked without a kernel tree: every hunk is unchanged; old and new forms of each changed patch apply to the same
  result on a preimage made from its own context lines; and the whole 7.3 series, and 6.18 `post/` plus the two
  RX8900 ports, applied in order to the files they create, give the same contents, with 100644 now for the NPU and
  RX8900 sources and no mode warnings from `git apply`.
- Every patch file goes into the build guard's inputs hash, so a tree made before this change is reported as made
  from other inputs: `setup.sh` remakes the source and rebuilds it (the kernel is the same). Released assets are not
  affected.

## 2026-12-12: build scripts check more of what they were told

From a read-only review of the repo (2026-12-11).

- `02-fetch-patch.sh`: a `linux-sky1` clone made for an earlier `SKY1_COMMIT` was never fetched, so a bump of
  `SKY1_COMMIT` failed with "reference is not a tree". It now fetches when the commit is missing (and once more by
  the commit itself), and stops with a clear message if the remote does not have it either.
- `package-release.sh`: the shipped source was compared with the built tree in three files, though the comment
  said every patched C file. It now compares every file the patch series touches (taken from the patch files of the
  track: `diff --git` lines, and `---`/`+++` lines of the plain diffs), plus the DTS, its Makefile and `.config`.
- `lib-patch.sh` (6.18 track): a refreshed patch in `patches/6.18.66/` whose name no longer matches an upstream
  patch was skipped without a word, so the build went on without it. The build now stops before any patch is
  applied and names the file; the count of refreshed patches used is checked too. All seven match at the pinned
  `SKY1_COMMIT` today.
- `lib-guard.sh`: `NIC_DRIVER` is part of the tree's input hash (only when it is not the default r8169, so existing
  stamps stay valid), so an r8125 tree is never taken for an r8169 one; `stamp_set` writes beside the stamp, not in
  `/tmp` (the stamp came out 0600 and moved across filesystems).
- `setup.sh` preflight checks free space in `$WORK`, where the kernel is built or unpacked, not in `$HOME`.
- `package-deb.sh`: the template fill quotes both sides of the replacement (an `&` in a value turned into the
  matched text under bash 5.2's `patsub_replacement`; no value has one today), and `from-release` takes
  `RELEASE_URL` like `setup.sh --prebuilt`.
- `02-fetch-patch.sh` and `lib-patch.sh` are kernel inputs (`guard_input_files`), so a tree made before this commit
  is made again by `setup.sh source` (and a release build needs a fresh source and build anyway).
- Tests: `test-source-pin.sh` (an old clone is fetched; a refreshed patch without an upstream name stops the
  build), `test-release.sh` (a changed patched file in the built tree stops `package-release.sh`; `fill` with `&`;
  `RELEASE_URL`), `test-stamp.sh` (`NIC_DRIVER`, stamp mode), `test-setup.sh` (free space in `$WORK`).
- Docs: docs/nic-r8125-vs-r8169.md (keep `NIC_DRIVER=r8125` set for the build), docs/packages.md (`RELEASE_URL`).
- Checks: `tests/run.sh` and shellcheck pass. The release path itself runs at the next release build on my board.

## 2026-12-12: CI checks the package scripts, the board tools and the workflows

From a read-only review of the repo (2026-12-11).

- shellcheck in CI now covers the kernel package's `preinst`, `postinst`, `prerm` and `postrm` and the NPU package's
  `postinst` (dpkg runs them as root), and `tools/net-resume-watch.sh` and `tools/netconsole-selftest.sh`. The two
  warnings that came up (`IFACE= LOG=` style empty assignments in `net-resume-watch.sh`) are fixed.
- A new CI job runs actionlint (release v1.7.7, built from source with Go) on the workflows; both pass today.
- `tests/test-install.sh`: a newer shellcheck (0.11) reads the bash builtin `set` called just before the test
  defines its GRUB stand-in `set()` as a call to a function defined later (SC2218); a comment marks it as meant.
- New `tests/test-npu.sh`: `npu-umd.sh` pins libaipudrv to a full commit and checks it, `package-deb.sh` takes that
  commit for the package's copyright file, and the NPU package's postinst only prints hints and changes no group.
- Checks: `tests/run.sh`, the CI shellcheck lines and actionlint pass here (shellcheck 0.11.0).

## 2026-12-12: install commands in the docs run as written

- `install.sh` needs `WORK` for `stage`, `verify`, `arm` and `default`, and `sudo` drops variables set before it,
  so the variables now go after `sudo` in every command that lacked them: `arm` in README, INSTALL,
  docs/BOOT-PREFLIGHT.md and docs/KERNEL-7.md (with `SERIAL_CAPTURE=on`, which `arm` needs, and the track named),
  `default` in README, INSTALL and docs/HARDENING.md, and `stage` in INSTALL. `undefault` and `bootlog` got their
  `sudo`.
- The clone in the README quick start and INSTALL goes to `~/orangepi6`, which the step after the reboot changes to.
- README gave 15 minutes of hands-on time, INSTALL half an hour: README now says half an hour for the firmware and
  Armbian, then a few minutes for the setup script, as INSTALL does.

## 2026-12-12: STATUS and HISTORY in the first person

- STATUS and HISTORY named me in the third person in places (decisions, patches sent upstream, tests that wait
  for me at the board). They now say "my decision", "I sent" and "until I'm at the board", as the rest of the docs
  do. Names in upstream patches and other people's names are unchanged.
- A city named next to a few times (STATUS, HISTORY, docs/nvme-warm-reboot.md) is gone: UTC times stay as they were,
  and the two morning times say "local time".

## 2026-12-12: stale pages brought up to 7.3.8

- docs/KERNEL-7.md: titled 7.3.8, with a current status line (7.3.8 since v2026.12.08, latest release v2026.12.11,
  6.18 frozen at 6.18.66) and the settings table at 6.18.66 / 7.3.8 and v2026.12.11; the 7.3.5 notes are marked as
  history.
- CONTRIBUTING.md: both kernel tracks are on `main` (it still named 6.18 on `main` and an experimental kernel 7
  branch). docs/nic-r8125-vs-r8169.md: kernel 7 uses `r8169` too. docs/kernel7-cpu-scheduling.md: Chen Yu's fix is
  in tip `sched/urgent` as `c8d7d8951baa`, and the track is on `main`.
- STATUS: `0161`/`0162` checked off (merged in PR 225, board-tested 2026-12-11), `0171`-`0174` added (PR 224), the
  display-after-resume fix marked released, the upstream section dated 2026-12-11, the 6.18.64 heading no longer
  names a deleted branch, and a Security line that points to SECURITY.md.
- README: the `patches/7.3/` row says which patches are mine, which is Chen Yu's and which are CIX's; the Security
  section says CVE IDs have been requested, as SECURITY.md does.
- Open items: the dropped firmware A-B-A item is gone, the two cixtech/bios#10 items are one, and the hardening item
  keeps only what is still open.

## 2026-12-12: 0175 file mode

- 7.3 `0175` said the RX8900 source is 100755; since the patch header clean-up every patch on that file says
  100644, so `git apply` gave a mode warning. Only the `index` line changes.

## 2026-12-12: 7.3 `0172` read freed memory on its new error path

- The repo review found that `0172` (merged on main, not in any release) freed `cd` and then returned
  `PTR_ERR(cd->pdc_base)` when the PDC register mapping fails. It now takes the error code before the free.
  Only that error path changes; the 6.18 port in `patches/6.18-untested/` gets the same change.
- The 7.4-rc6 copy of `0172` (not yet on `kernel/7.4-rc-explore`) gets the same change before it lands.
- Checks: both files apply to the hunks' own context with `git apply --check`.
- Board test 2026-12-11: I built release 7.3.8 with the corrected `0172` and ran it on my Orange Pi 6: no section
  mismatch in the build, no PDC errors at boot, no `bind`/`unbind` files for the driver, 10 of 10 `rtcwake` deep
  suspends with no kernel warnings, and the board went back to the release kernel. The changed line runs only when
  the register mapping fails, which it does not on this board, so that path is checked by reading the code.

## 2026-12-12: install: the kernel and initrd are staged together

From a read-only review of the repo (2026-12-11).

- `install.sh stage` built the initrd after it had already renamed the new kernel, DTB and `.config` into
  `/boot/sky1`: a failed `mkinitramfs` (or a failed boot-logger or NIC step before it) left the new kernel with the
  old initrd under the live "Sky1 (acpi)" default. Now everything the initrd needs is set up first, the initrd is
  built as `initrd.img.new`, and the kernel, initrd, DTB, `.config` and `kernel.release` are written and flushed as
  `.new` files and renamed into place one right after the other. Any failure before the renames leaves the old set
  whole; a power cut inside the renames is the only window left.
- Kernel package upgrades: dpkg replaced the modules (and dropped the old release's tree when the release changed)
  before the new postinst staged the new kernel, so a postinst that failed left the default booting the old kernel
  without modules, and that boot was still confirmed. The prerm now makes Armbian the default for the upgrade (the
  upgrade stops if it cannot) and leaves a note in `/var/lib/sky1`; the new postinst makes the new kernel the default
  again once it is staged, also with `SKY1_MAKE_DEFAULT=no` when the replaced kernel was the default, and an aborted
  upgrade gives the default back to the old kernel. It takes effect from the upgrade after the first package with it
  (dpkg runs the old version's prerm).
- `install.sh` checked neither the track nor the tree: sudo drops `KERNEL_TRACK`, so `install.sh stage` took the
  track remembered in `$WORK`, against `kernel.conf`. `stage` now needs the track named (as `setup.sh` passes it),
  and `stage`, `verify`, `arm` and `default` only take a tree stamped for that track (`guard_check_tree ... install`,
  as `setup.sh stage` already did). `arm`, `default` and `verify` still accept the remembered track: they only compare
  `/boot/sky1` with the tree and change no kernel, so a wrong track fails their checks.
- Smaller `install.sh` fixes: a bad `HARDENING` stopped only the `$(...)` that built the command line, so the GRUB
  entry could be written without it (arm and default caught it earlier; now the snippet writers stop too, and the
  comment says what really happens); a dead `earlycon` branch for dt entries removed; `verify`'s temporary folders
  (the unpacked initrd) are removed on every failure; a failed re-run of `default` no longer deletes the working
  `44_sky1_default` snippet (the next `update-grub` would have dropped the Sky1 default); `prune` keeps a module tree
  that a kernel package owns and says so.
- Tests: `tests/test-install.sh` covers the boot set (a set with the initrd missing changes nothing), the stage
  order, the track and tree checks, the snippet writers with a bad `HARDENING`, the snippet kept on a failed
  `default`, `prune` with a package-owned tree, and the prerm/postinst upgrade, abort and remove paths on stubs (new
  test hooks `ORANGEPI6_SHARE`, `ORANGEPI6_BOOT`, `ORANGEPI6_GRUBD`, `ORANGEPI6_STATE`, `ORANGEPI6_LIB`).
- Docs: INSTALL.md (the boot set, the track after sudo), docs/packages.md (upgrades), `install.sh`'s usage lines.
- `default` now also clears the test entry's `sky1_picked`/`sky1_stage` markers (it prints them first): they
  describe the test boot that led to it, and `install.sh bootlog` kept showing "Sky1 test (acpi)" after every later
  default boot.
- Checks: `tests/run.sh` and shellcheck pass.
- Board test 2026-12-11: on my Orange Pi 6, a `stage` with the new `install.sh` replaced the boot set in one step (no
  `.new` files left), `stage` without a named track was refused, an armed one-shot boot of the staged kernel came up,
  `default` made it the default again, and the release kernel came back byte for byte the same. The test suites
  passed on the board, apart from two `test-setup.sh` free-space checks that fail only because the board's `/tmp` is
  an 8 GB tmpfs. Not tried on the board: the upgrade from one kernel package to the next (covered by the stub tests).
  The marker clearing in `default` came after this run.

## 2026-12-12: STATUS brought up to the merges since v2026.12.11

- STATUS "Fixes after v2026.12.11" now also lists the `0172` correction (PR 242), the `install.sh` staging change
  (PR 243) and the repo review fixes (PRs 235-240), and spans 2026-12-11 to 2026-12-12.
- The `0172` entry names its 7.4-rc6 copy only as that, so it isn't taken for a 7.3 patch number.

## 2026-12-12: 0048 credits the idea it came from

- 7.3 `0048` (skip repeated CPPC requests) is my own code, but the idea is Entrpi's Sky1 6.18 patch "cpufreq: cppc:
  Skip redundant frequency updates". I compared the two: `0048` also checks min and max perf and clears the stored
  level after a failed write, and copies no line. Its message now names Entrpi. The kernel code is unchanged.

## 2026-12-12: docs credit Entrpi for 0048 too

- docs/UPSTREAM-CONTRIBUTIONS.md and docs/KERNEL-7.md now say that 7.3 `0048` (CPPC request skipping) is based on
  Entrpi's Sky1 patch "cpufreq: cppc: Skip redundant frequency updates", as its commit message does since PR 245.

## 2026-12-12: five CIX driver fixes posted upstream

- Posted 13:22 UTC as cixtech/cix-linux-main PR 118 (`patches-7.3/4047`-`4051`) and armbian/build PR 11830
  (`cix-7.3/4041`-`4045`). Each carries 7.3 `0162` (no DP link check with no stream on), `0171` (USB3 PHY reference
  clock check), `0172` (PDC probe, the corrected form from PR 242), `0174` (Type-C role change clock lookups) and
  `0159` (unsupported audio sample rate). `0173` (watchdog restart) is not sent: it belongs with Sky1-Linux.
- Branch `kernel/7.4-rc-explore` refreshed to `c63f20a` (162 patches).
- docs/UPSTREAM-CONTRIBUTIONS.md updated: both PRs listed, the drafted items removed, the counts and the "not sent"
  table brought up to date.

## 2026-12-12: teardown and resume fixes in the CIX drivers (7.3 `0176`-`0180`)

Left over from the 2026-12-11 review of the other CIX drivers; each one checked again on the 7.3.8 release source with
`0155`-`0175` on top:

- `0176` (cdnsp-plat, USB controller CIXH2031): under ACPI the controller now waits (`-EPROBE_DEFER`) for its
  CIXH2030 wrapper and for its USB3 PHY provider to be bound. Before, it copied platform data the wrapper had not
  written yet and silently ran without the USB3 PHY. My board's DSDT links each controller to its wrapper and the
  wrapper waits for the PHY, so this is latent here. A failed USB3 lookup also undoes the USB2 `phy_init()` now.
- `0177` (DSP remoteproc): `remove()` disabled runtime PM before `rproc_del()`, so with the DSP running its runtime
  suspend never ran. The mailbox channels stayed bound to a client that `rproc_free()` then freed, and the clocks
  stayed on. Runtime PM is now disabled after `rproc_del()`. The DSP is off unless started by hand.
- `0178` (HDA): after a probe that fails once `azx_init_chip()` has run, runtime suspend gated the clocks with the
  chip still started, and unbind or `rmmod` then stopped it with its clocks gated. Runtime suspend now also stops
  the chip when `chip_init` is set.
- `0179` (PWM, CIXH2011): resume now programs the cached state of a requested PWM back. Nothing restored the
  registers, and the PWM core skips a request equal to its cached state. sysfs and consumers that switch the PWM off
  for suspend were not affected; on my board the only consumer is the firmware's pwm-backlight node, which does,
  so this is latent here. The block does lose its registers: on release 7.3.8 with the PWM off, TCTL read 0x3
  before a deep suspend and 0x0 after it.
- `0180` (linlon-dp display controller): under ACPI the pipeline pixel clock came from `devm_clk_get()` and was
  also put by hand in `linlondp_pipeline_destroy()`, so any teardown of the display controller put it twice and
  oopsed in `__clk_put()`. My board hit it on 2026-12-12 when a test step unbound the firmware's backlight device,
  which took the eDP panel, a DP component and then the display controller down through device links. The ACPI
  clock now comes from `clk_get()`, as the DT one does from `of_clk_get_by_name()`.
- Checks: each patch applies exactly; clang `LLVM=1 W=1` on the five objects, no new warnings.
- Board test 2026-12-12: I built release 7.3.8 with `0176`-`0180` added and ran it on my Orange Pi 6. All 10 USB
  controllers bound with nothing deferred and the same 15 USB devices as on release; the backlight PWM came back
  on (TCTL 0x24003) after a deep suspend; HDA playback worked before and after the suspends; 10 of 10 `rtcwake`
  deep suspends with USB, network and HDMI as at boot; no warning or oops; then the board went back to the release
  kernel. Not exercised on the board: `0176`'s defer path (needs firmware without the device link), `0177` (no
  DSP firmware installed), `0178`'s failed-probe path, `0179`'s own path (no consumer here holds the PWM on across
  suspend) and the `0180` teardown on the fixed kernel.
- docs/UPSTREAM-CONTRIBUTIONS.md: `0176`-`0180` added to "not sent" and the count of my 7.3 patches brought to 95.

## 2026-12-12: stage builds the initrd with the boot logger again

- Found on the board: on main, `install.sh stage` stopped with "initrd lacks the boot logger" when it staged a kernel
  whose release differs from the one in `/boot/sky1` (or `/boot/sky1-test`). The release-tag `install.sh` staged the
  same kernel fine.
- Cause: since PR 243, stage writes `kernel.release` with the rest of the boot set, after `mkinitramfs`. The
  initramfs hook (`initramfs/hook-sky1-bootlog`) adds the boot logger, its config, its busybox and the NVMe probe retry
  only for the kernel that `kernel.release` names, so at build time it still saw the old release and added nothing.
  The check in `verify` caught it, but only after the new set had been renamed into place.
- Fix: stage writes `kernel.release.new` before it builds the initrd (it is still renamed with the rest of the set,
  and dropped on a failure), and the hook also accepts the release in `kernel.release.new`. Armbian's own initrd
  builds still get nothing from it.
- Not a docs gap: stage installs the logger, its config and the hook itself; an existing user needs no extra step.
- Tests: `tests/test-bootlog.sh` runs the hook (a copy with a stand-in `copy_exec`) for the release kernel, a foreign
  kernel, a kernel being staged and a test kernel being staged (the old hook fails two of the four);
  `tests/test-install.sh` checks that stage writes `kernel.release.new` before `mkinitramfs`.

## 2026-12-12: stage checks the new initrd before it replaces the old one

- Follow-up to the entry above: the refused stage on the board left `/boot/sky1` as it was, but only because the
  check in `verify` died; it ran on `initrd.img` after the new set had been renamed into place, so a bad initrd could
  still have reached the default entry.
- `install.sh`: the initrd checks from `verify` (modules for the kernel, the boot logger, its config and busybox, the
  NVMe probe retry, the init-top/init-bottom wiring, the logger's self-test) are now one function, `check_initrd`.
  stage runs it on `initrd.img.new` after `mkinitramfs` and before `boot_set_commit`; a failed check drops the new set
  and leaves the old kernel and initrd in place. `verify` still runs it on the installed initrd, so a stage now
  checks the initrd twice (one more unpack, a few seconds).
- Tests: `tests/test-install.sh` checks that stage runs the check before the commit and drops the set on a failure,
  that `verify` still checks the installed initrd, and that `check_initrd` refuses an empty initrd and one without
  the boot logger.

## 2026-12-12: hardware watchdog reset tested

- On release 7.3.8 at 20:00 UTC: with the SBSA watchdog's 10 s timeout, I stopped feeding it and the board reset by
  itself in about 9 s, then was back on 7.3.8 31 s later. NVMe Unsafe Shutdowns went up by 1, as expected for a
  reset, with 0 media errors.
- After the reboot the watchdog's boot status has no reset-cause flag (`WDIOF_CARDRESET` is 0), so Linux cannot tell
  that the last reset came from the watchdog.
- USB-C data is not tested and is no longer on the to-do list (I have no USB-C storage device); it is removed from
  the open items. README "What works" and STATUS updated.

## 2026-12-12: more fixes posted to Sky1-Linux, CIX and Armbian

- Posted about 20:46 UTC:
  - Sky1-Linux/linux-sky1 PR 52 (`0161`, GPU devfreq reports the OPP in use), PR 53 (`0162`, no DP link check with no
    stream on), PR 54 (`0155`, no kernel addresses in the `pci-sky1` log), PR 55 (`0158`, no unset values on
    `pci-sky1` error paths) and PR 56 (`0173`, watchdog restart enable-bit test); PR 47 updated to v3 with `0156` (no
    spurious AER warnings at resume). PRs 52-56 use Sky1 LTS patch files 0155-0159.
  - cixtech/cix-linux-main PR 119: `0158` as 4052.
  - armbian/build PR 11836 (`0158` as edge 4046) and PR 11837 (the RX8900 suspend fix on `cix-6.18` current, as
    2016 and 2017).
- docs/UPSTREAM-CONTRIBUTIONS.md: the new PRs listed, the counts updated, and `0155`, `0156`, `0158`, `0161` and
  `0173` taken off the "not sent" list (now "not sent upstream", since some went only to Sky1-Linux). STATUS and the
  open items updated.

## 2026-12-12: RX8900 review follow-up pushed upstream

- 7.3 `0175` (the suspend clears only the RTC update flag) was pushed to cixtech/cix-linux-main PR 114 (head
  `537b6b82`) and armbian/build PR 11824 (head `23e7b622`). docs/UPSTREAM-CONTRIBUTIONS.md lists it on both rows and
  drops its "also in flight" line; STATUS and the open items updated.

## 2026-12-12: three Armbian PRs merged

- igorpecovnik merged armbian/build PR 11830 at 20:48 UTC (the five small CIX driver fixes, `cix-7.3` 4041-4045 =
  7.3 `0162`, `0171`, `0172`, `0174`, `0159`), PR 11810 at 20:51 UTC (display after resume, 4036-4039) and PR 11793
  at 21:03 UTC (RX8900 suspend abort, 4035).
- docs/UPSTREAM-CONTRIBUTIONS.md: the three moved to "Merged" (16 PRs, 38 patch files: 27 edge, 11 current); 3
  Armbian PRs left in review. STATUS and the open items updated; the CIX copies (PR 114, PR 115, PR 118) are still
  open.

## 2026-12-12: RX8900 suspend with the wake alarm already due (7.3 `0181`)

- From CodeRabbit's review of armbian/build PR 11837: the RTC core expires an alarm with seconds only on the 1 Hz
  update tick after it is due, and the suspend turns that interrupt off and clears a latched update flag. An alarm
  that came due just before the suspend could lose its tick; the suspend then saw the time past the alarm, armed no
  wake-up, and the board slept through the wake time.
- 7.3 `0181`: after the interrupt thread, the work and the RTC core's irqwork are flushed, the suspend checks whether
  the alarm timer is still pending and already due. If it is, it hands the alarm to the RTC core and fails the
  suspend with -EBUSY. A failed turn-off of the update interrupt now fails the suspend too, instead of being dropped.
  6.18 port in `patches/6.18-untested/` (apply after the `0175` port).
- Board test 2026-12-12 on my Orange Pi 6 with 7.3.8: a 30 s `rtcwake` soak passed 15 of 15 (slept and woke on the
  alarm, no errors). In 8 timing tests with the alarm about to come due, the existing wake check fired first every
  time, so the new due-alarm branch was not reached. The error return is checked by review and a W=1 build only.
- The same change is prepared for armbian/build PR 11824 (`cix-7.3/4047`), PR 11837 (`cix-6.18/2018`) and
  cixtech/cix-linux-main PR 114 (`patches-7.3/4053`); not pushed yet.

## 2026-12-13: contributions page brought up to date

- docs/UPSTREAM-CONTRIBUTIONS.md: 7.3 `0181` (RX8900 suspend with the wake alarm already due) added to "not sent
  upstream" (its copies for CIX PR 114 and Armbian PR 11824 and PR 11837 are prepared but not pushed); the count of
  my 7.3 patches brought to 96 and of 6.18-untested ports to 22; the Armbian "in review" headline gives its patch
  files again (4: `cix-7.3` 4040 and 4046, `cix-6.18` 2016 and 2017).

## 2026-12-13: RX8900 due-alarm fix pushed upstream

- 7.3 `0181` pushed about 01:34 UTC to armbian/build PR 11824 (`cix-7.3/4047`), armbian/build PR 11837
  (`cix-6.18/2018`) and cixtech/cix-linux-main PR 114 (`patches-7.3/4053`), with a reply on each.
- docs/UPSTREAM-CONTRIBUTIONS.md: `0181` moved from "not sent upstream" to those three rows; Armbian in review now
  6 patch files (3 edge, 3 current), CIX 20 patch files. STATUS gets a `0181` line; open items updated.

## 2026-12-13: last three Armbian PRs merged

- About 12:00 UTC, armbian/build merged PR 11824 (RX8900 on 7.3: `0160`, `0175`, `0181` as `cix-7.3` 4040 and 4047),
  PR 11837 (the RX8900 fixes on 6.18 current, `cix-6.18` 2016-2018) and PR 11836 (`0158`, `pci-sky1` error paths, edge
  4046). No Armbian PR of mine is open now.
- docs/UPSTREAM-CONTRIBUTIONS.md: the three moved to "Merged" (19 PRs, 44 patch files: 30 edge, 14 current), "in
  review" now none. STATUS and the open items updated; the CIX copies (PR 114, PR 119) are still open.

## 2026-12-13: test result checks that cannot miss a report (`scripts/kcheck.py`)

- Two board results were wrong because of the check, not the kernel: a KASAN report was only in the serial capture
  (the kernel log had wrapped, and KASAN without multi-shot prints one report a boot), and about a hundred `Bad page
  state` reports were not counted because the check looked only for KASAN and Oops. A firmware file from an earlier
  run also stayed installed unnoticed.
- New `scripts/kcheck.py` (docs/TEST-RESULT-CHECK.md): per-boot preconditions (`boot-check`: serial console, console
  log level 5 or more so warnings reach serial, 16 MB log buffer, `kasan_multi_shot`, `panic_on_warn` policy, no
  report or taint yet, detectors armed), a per-boot self-test (synthetic line per report category, real `lkdtm`
  WARNING and KASAN reports when available), case markers in the kernel log, a board-side check from `/dev/kmsg`
  with sequence-number wrap detection plus taint and warn/oops/hung-task counters, the dirty-boot rule, identity per
  case (build ID, module srcversions, firmware and module tree stamps, hashed firmware files) with a refusal on any
  drift, and `scan`, the final per-case verdict from the serial capture.
- `tests/test-kcheck.sh`: 48 checks on a stand-in system, including the two misses above.

## 2026-12-14: CIX replies on the fold-in request and the NVMe hand-off

- On cixtech/cix-linux-main issue 111, Jianfeng Liu (amazingfate) said he plans to merge the GPU
  DMA-coherency fix and the USB reboot-panic fix. He asked for retests of the HDA DMA pool and AER storm items on
  CIX's open firmware. I can't run other firmware (the board's SPI flash is soldered), so I declined and replied at
  about 10:35 UTC, offering to help fix these in the official firmware instead (for example, reporting the HDA RSVL ranges as
  reserved in the UEFI memory map), and a kernel patch that uses RSVL only when the firmware really reserves it.
  Separately, at 10:23 UTC, shvetsnikita (a community user, not CIX) commented in support of kernel-side workarounds
  for the vendor firmware.
- cixtech/cix-linux-main PR 106 (the NVMe hand-off): Jianfeng Liu commented at 08:55 UTC that it will not merge as it
  is and CIX wants a more generic approach. My reply (about 10:35 UTC) mainly proposes keeping the firmware's live
  NVMe link in the kernel; a fix on the firmware side is the second option.
- docs/UPSTREAM-CONTRIBUTIONS.md and STATUS updated; open items note both.

## 2026-12-14: CIX reply times and the PR 106 reply corrected

- The entry above had the CIX comment times and my PR 106 reply wrong: CIX's comment on PR 106 was at 08:55 UTC, and
  10:35 UTC is when I replied; the 10:23 UTC comment on issue 111 was shvetsnikita's (a community user), now noted. My PR 106 reply mainly proposes keeping the
  firmware's live link in the kernel, with a firmware-side fix as the second option. Entry, STATUS and
  docs/UPSTREAM-CONTRIBUTIONS.md corrected.

## 2026-12-14: device-tree boot tried, follow-up on issue 111

- Device-tree boot of release 7.3.8 with the standard (non-Plus) DTB and `acpi=off`: login and NVMe worked, but the
  wired link never came up and the onboard HDA controller (analog ALC269VC codec) found no codecs ("reserved memory
  beyond DMA range"). The DT route is not usable
  yet; README and STATUS say so.
- About 12:14 UTC I posted a follow-up on cixtech/cix-linux-main issue 111 with that result. It notes that the MS-R1
  firmware source has the same RSVL HDA range and also does not reserve it in the UEFI memory map.
- docs/UPSTREAM-CONTRIBUTIONS.md and the open items updated.

## 2026-12-14: Cadence GPIO lock state and display lock order under lockdep (7.3 `0182`, `0184`)

- 7.3 `0182`: backport of mainline commit `e78236a3cada` ("gpio: cadence: Restore irqsave locking for the generic
  chip lock", in 7.4-rc, marked for stable). 7.3.8 takes the GPIO chip lock without disabling interrupts in
  `cdns_gpio_request()` and `cdns_gpio_free()`, while the heartbeat LED sets its GPIO from a timer with the same
  lock taken irqsave. With `CONFIG_PROVE_LOCKING`, lockdep reports an inconsistent lock state at boot and turns
  itself off for the rest of the boot. The original author and commit are kept; only the context differs (the Sky1
  GPIO patch `0018`). Drop it once track 7 is based on a 7.3.y release that has the fix.
- 7.3 `0184`: `linlondp_kms_commit_tail()` runs the commit as a dma-fence signalling section, and the CRTC enable
  inside it runtime-resumes the DPU, which under ACPI takes the power resource mutex; that mutex already depends on
  memory reclaim, which may wait for fences. Lockdep reported the cycle at the first modeset, when fbcon takes the
  console over, and turned itself off. The commit tail now takes a runtime PM reference on the DPU of each CRTC it
  turns on before the signalling section and drops it after; the enable path's own reference then only counts. The
  first enable after the firmware's display may reset the display IP, which must come before the resume, so that
  take-over moved to a helper the commit tail calls first (the enable path still calls it; it does nothing once
  done).
- Checks: both apply exactly on the 7.3.8 series; clang 18 W=1 arm64 with UBSAN_BOUNDS and PROVE_LOCKING gave no new
  warnings on 7.3.8 and 6.18.66. Board test 2026-12-14, built and run on my board with PROVE_LOCKING: without
  `0182`, lockdep reports the inconsistent lock state at 11.4 s (the heartbeat LED's `gpio_mmio_set_set()` against
  `cdns_gpio_request()` from `gpio_led_probe()`); with it, 3 of 3 boots had no report. `0184` (with the NPU and codec modules left out of that boot): lockdep still on (`debug_locks` 1) after
  120 s and after a 30 s `rtcwake` deep suspend, no lockdep, UBSAN or WARNING lines, and fbcon on the display at the
  first modeset.
- 6.18 ports of both in `patches/6.18-untested/` (the `0184` port uses 6.18's `struct drm_atomic_state`;
  compile-checked only).

## 2026-12-14: contributions page after the lockdep fixes

- docs/UPSTREAM-CONTRIBUTIONS.md: 7.3 `0184` (display lock order) added to "not sent upstream"; my 7.3 patch count
  brought to 97 and the 6.18-untested ports to 24. `0182` is a backport of a mainline fix by Hiroki Nakajima, so it
  is not counted as mine.

## 2026-12-15: RX8900 update interrupt only in the alarm minute (7.3 `0186`)

- The RX8900 alarm registers hold minute, hour and day, so the chip's alarm fires when the alarm minute starts,
  and the RTC core expires the timer only once it reads a time at or after the alarm second. CIX's driver turns the
  1 Hz update interrupt on with every alarm so the core looks each second, and leaves it on for the whole wait. The
  2026-12-11 bug hunt measured about 2 RTC interrupts a second while an alarm was pending; each tick also ends in
  the core writing the same alarm back over I2C.
- 7.3 `0186`: the update interrupt is turned on only once the alarm minute has started (2 s margin). Before that,
  the alarm interrupt alone wakes the core at the start of the minute, the core sets the same alarm again, and the
  driver turns the ticks on for the seconds left. An alarm on a whole minute needs no ticks. If the time can't be
  read, the ticks stay on as before. Users of the update timer (`RTC_UIE_ON`) and the suspend path (`0149`, `0160`,
  `0181`) are unchanged.
- Checks: applies exactly on the 7.3.8 series (after `0181`); clang W=1 arm64 with no warnings for
  `rtc-rx8900.o`; checkpatch clean. Board test 2026-12-15, built and run on my board (7.3.8 + `0186` on main
  `d16e2ab`): with a wake alarm 330 s ahead the RTC took 10 interrupts (about 660 before) and the alarm fired on
  time; a whole-minute alarm fired 0 s late after 2 interrupts; the `hwclock` update tick still works; 40 of 40
  `rtcwake` deep suspends slept and woke on the alarm with no failures or resume errors.
- 6.18 port in `patches/6.18-untested/` (compile-checked only).

## 2026-12-15: SCMI hwmon fix queued for 7.3-stable

- About 13:31 UTC, the hwmon half of my SCMI sensors fix ("hwmon: (scmi) Keep sensors the platform cannot
  configure", patch 2/2) was added to the 7.3-stable queue (`queue-7.3`). Once a 7.3.y release carries it, the
  matching hwmon part of 7.3 `0047` can be dropped at the next kernel bump. The firmware half (1/2 v2) still waits
  for Sudeep Holla. docs/UPSTREAM-CONTRIBUTIONS.md, STATUS and the open items updated.

## 2026-12-15: upstream ledger and drop check

- New docs/UPSTREAM-LEDGER.md: every kernel patch I carry (7.3, the 7.4-rc7 counterparts, the 6.18 build and the
  6.18-untested ports) with its origin (mine, Sky1-Linux, CIX, mainline), where I sent it, its upstream state and
  the condition for dropping it, plus a watch list of the fixes on their way upstream and the Armbian and CIX copies
  to retire when they land.
- New scripts/upstream-check.py (test: tests/test-upstream-check.sh): applies a track's patches in build order to a
  clean checkout of a new kernel tag and marks each one APPLIES, UPSTREAM (reverse-applies), UPSTREAM? (the added
  code is already there with other comments or context), PARTIAL or CONFLICT; `--queue` flags subjects found in the
  stable queue or on lore. It proposes drops; each drop still needs a board pass. Its help text names no patch folder, so the
  untested-patches check (no script names the 6.18 port folder) still passes.
- First runs: v7.3.9, all 171 7.3 patches still apply, none upstream. v6.18.68, all 222 patches of the 6.18 build
  and the 24 untested ports still apply, none upstream. v7.4-rc7: finds the drops the rc7 move made by hand
  (`0143`, `0055`, `0182`'s context in `0018`), the `btrtl.c` hunk of `0018`, and `0130`'s ELD parse already in
  7.4.
- Stable queue on 2026-12-15: Chen Yu's SIS_UTIL fix (7.3 `0055`) is in `queue-7.3` (AUTOSEL), so `0055` goes at
  the first 7.3.y that has it (expected 7.3.10) after a board pass; the hwmon SCMI fix (2/2) is also queued for 7.3.
  Not queued: SCMI 1/2, `sbsa_gwdt`, `gpio-cadence` irqsave. Nothing new in `queue-6.18` for my patches.

## 2026-12-15: 0186 in the ledger and the contributions page

- docs/UPSTREAM-LEDGER.md: 7.3 `0186` (RX8900 update interrupt only in the alarm minute, 7.4-rc7 `0176`) now has
  its row, since it is on main (PR 268). docs/UPSTREAM-CONTRIBUTIONS.md: `0186` added to "not sent upstream"; my
  7.3 patch count brought to 98 and the 6.18-untested ports to 25.

## 2026-12-15: 0186 sent to CIX

- 7.3 `0186` (RX8900 update interrupt only in the alarm minute) was added to cixtech/cix-linux-main PR 114 as
  `patches-7.3/4059` on 2026-12-15, with a comment and the PR description updated; the Armbian copy is drafted, not
  posted. docs/UPSTREAM-LEDGER.md and docs/UPSTREAM-CONTRIBUTIONS.md now list it as sent (CIX 21 patch files) and
  no longer under "not sent upstream".

## 2026-12-23: upstream check, 6.18 mode with a relative Sky1 path

- The 6.18.71 run of `scripts/upstream-check.py` reported 180 `CONFLICT` rows and an `UPSTREAM` for 6.18
  `post/0073`, although all 282 patches apply exactly. Cause: `--sky1` was given as a relative path, and the patches
  are applied from inside a temporary worktree, where that path finds nothing. `git apply` could not open any Sky1
  patch, so each one was reported as a `CONFLICT` and every later patch ran on a tree without the Sky1 series.
  `post/0073`, which puts back a Sky1 `arch/arm64/Kconfig` hunk, then reverse-applied on the bare tree and looked
  like an upstream drop. The v6.18.68 run, with an absolute path, was right.
- Fix: every patch path is made absolute before the run (the Sky1 directory too), a patch file that cannot be read
  stops the run, and "after-skip" now also marks a patch that touches a file an earlier skipped patch changed (not
  only created), unless that patch was found upstream, so a later fix to a skipped hunk is not shown as a plain drop.
- Tests: `tests/test-upstream-check.sh` covers a relative `--sky1` in 6.18 mode, a fix to a skipped patch and an
  unreadable patch file; the old script fails all three. The 6.18.71 check needs a re-run with the fixed script
  before anything relies on it.

## 2026-12-23: kernel 7 stays on 7.3 (long-term) and moves to 7.3.11

kernel.org lists 7.3 as a long-term kernel until October 2028, and Armbian's edge kernel for this board is 7.3. So
kernel 7 releases stay on 7.3, next to 6.18, and every fix is proven on both. 7.4 is only an early warning: one boot
and one suspend soak per new mainline kernel, with no release and no 7.4 patches on main. This replaces the plan of
2026-12-10 to move track 7 to 7.4.

Linux 7.3.11 came out on 2026-12-23. Track 7 moves to it from 7.3.8 (7.3.9 and 7.3.10 were never released here).

- Dropped, upstream since 7.3.10: `0143` (`sbsa_gwdt` WOR on resume, my mainline fix), `0055` (Chen Yu's SIS_UTIL
  fix; the code is the same, only a comment differs) and `0182` (`gpio-cadence` irqsave, mainline `e78236a3cada`). I
  checked all three against 7.3.11. The untested 6.18 ports of `0143` and `0182` stay in `patches/6.18-untested/`,
  since 6.18.66 has neither.
- Refreshed, same change: `0018` (the `btrtl.c` error-code fix the Sky1 patch carried is upstream, so that hunk is
  gone) and `0047` (my hwmon patch 2/2 is upstream and keeps a sensor on -EOPNOTSUPP; the firmware side, 1/2, still
  waits for Sudeep Holla, so `0047` keeps the sensor on any error as before).
- Added: `0193`-`0200`, eight fixes from clang `W=1`, smatch and the clang static analyzer, in the CIX/Sky1 display,
  USB, PHY, PCIe, audio and mailbox drivers.
- Added: 16 fixes numbered from `0201` to `0217`, from reading the code no earlier review had covered:
  - `0201`-`0204` pci-sky1: a mutex left locked when the x2/x1 power enable times out; the local interrupt and PME work
    stopped before remove gates the clocks; devices marked disconnected on every failed resume; debugfs files removed
    when the probe fails early.
  - `0205`-`0207` and `0209` display: the MST lock released on two early returns; -EDEADLK passed on from the pre-blank
    snapshot; the dp data forgotten after a failed bind or an unbind; the SST stream source picked at mode set.
  - `0210` ACPI reset lookups with no consumer are skipped. `0211` cppc: the repeated-request skip of `0122` is reset
    at suspend. `0212` panthor: the Sky1 forced suspend runs in the normal sleep phase (about 310 ms less suspend time
    with the GPU busy, measured on 7.3.10).
  - `0213` arm-dma350, `0214` sky1-gpt timer and `0215` cix-mailbox: error paths and bounds. `0216` rts5453: no USB-C
    role change reaches the USB controller during a system sleep. `0217` cdns3: no role starts when the controller
    reset failed.
- In all, 193 patches. Each applies to 7.3.11 with `git apply`, in order, no fuzz. The release set gets its own full
  board run before it is published; the runs below are earlier ones, on development builds.
- Board run on 7.3.10 (2026-12-21): 20 of 20 deep suspends, the CPU back at full speed after 3 of 3 resumes, no new
  errors.
- 7.3.11 changes three files my patches also touch, none in the same lines: `i2c-cadence` (the slave-mode FIFO clear
  keeps the other control bits), the reset core (an optional reset with a missing GPIO now returns NULL) and Realtek
  HDA quirks for HP laptops. It also reworks the wake-interrupt lookup for ACPI GPIOs, which this board uses.
- The preflight keep-list no longer requires the SIS_UTIL patch on track 7; its test checks a kernel 7 diagnostic
  patch instead. Sample versions in the tests are 7.3.11.
- Cloud cross-build of a development build (2026-12-23, compile check only, clang 18, the v2026.12.11 release config
  through `olddefconfig`): the Image, all 1562 modules and the non-Plus DTB build with no errors. The compiler warnings are only in the CIX display, video
  and Sky1 PCIe debugfs code, and none is in a file 7.3.11 changed. `CONFIG_EXTRA_FIRMWARE` was emptied for this build
  only, since the two firmware files it names exist only on the board.
- Board regression run on 7.3.11 (2026-12-23), passed: all patches apply exactly and the build has the same
  415 warnings as 7.3.10, with no new lines; the boot's error and warning lines are the same as the 7.3.10 run of
  this set; 20 of 20 timed deep suspends; the CPU back at 2.6 GHz within 1 s after 3 of 3 resumes; the ACPI GPIO
  wake interrupts present and no reset lookup failures; no I2C or nvmem errors and `hwclock` works; NVMe at 16 GT/s
  x4 and the NIC at 1000 Mb/s; 14 USB roots; HDMI up and audio playback on both cards; NPU 500 runs, mean 1.23 ms;
  13 thermal zones and 37 hwmon inputs (as on 7.3.8); GPU devfreq 72 MHz idle and 1000 MHz under load, glmark2 1712,
  vkmark 2724; `0212`: 3 suspends with glmark2 running (the process stayed up through each one) and the panthor
  suspend took 2 us instead of about 310 ms; both warm reboots clean. The GPU devfreq, glmark2 and sensor readings
  were taken again the same day after a mistake in my test script, not the kernel.
- Merge this only when a release with 7.3.11 is published: `setup.sh --prebuilt` looks for a file named after `KV`,
  and v2026.12.11 has 7.3.8.
## 2026-12-23: kernel 6.18 moves to 6.18.71 with 59 ports of kernel 7 fixes

The 6.18 track is no longer frozen: kernel 7 stays the main track, and its fixes are ported to 6.18 and tested on my
board on top of the stack that already passed (in batches first, now one fix at a time). Tests run on the current 6.18
stable release, so the track moves from 6.18.66 to **6.18.71** (`KV=6.18.71`, `patches/6.18.66/` renamed to
`patches/6.18.71/`).

- 221 of the 222 Sky1 patches apply exactly. Sky1 `0058` (Cadence GPIO edge IRQs, PM wake, ACPI) is refreshed in
  `patches/6.18.71/`: the stable release has mainline `e78236a3cada` (the GPIO irqsave locking fix), so one context
  line of `cdns_gpio_irq_set_type()` now reads `gpio_generic_lock_irqsave`. Nothing else in the patch changes.
- Sky1 `0088` (Bluetooth btrtl NULL pointer on USB) is in the stable release. The new `patches/6.18.71/upstream.txt`
  lists it; `apply_sky1_patches` skips a listed patch only after checking that it reverses cleanly at its place in
  the series, and stops otherwise (tests in tests/test-source-pin.sh). The build guards hash the file with the patches.
- Two ports in `patches/6.18-untested/` are dropped because the stable release has the fix: the SBSA watchdog resume
  fix (mainline form of 7.3 `0143`) and the Cadence GPIO irqsave fix (7.3 `0182`).
- Added 59 ports, numbered from `post/0093` to `0153`, of kernel 7 fixes whose kernel 7 version had passed on my board first. They
  cover the Sky1 PCIe controller and PHYs, the CIX display and DP drivers, panthor, USB (cdns3/cdnsp, rts5453), the
  RX8900 RTC, audio (HDA, I2S, DSP), the NPU, mailbox, DMA, timer, cpufreq, PWM, watchdog and the ACPI resource lookup.
  `0125` and `0146` are the 6.18 forms of 7.3 `0203` and `0195`, written for a tree without the not-yet-tested
  PCIe link keep and its USB PHY probe-reset switch; `0153` is that switch (default unchanged, a test aid).
- Board tests, all on my board, in this order, on development builds (the release set gets its own full board run
  before it is published):
  - 6.18.70 with `post/0093`-`0120`: passed, 50 deep suspends with no failure; the lock-checking boot's only report
    was the NPU sysfs one that `0121` fixes.
  - `post/0121`-`0151` on top: passed, devices the same, 20 deep suspends clean.
  - `0152` (HDA DMA pool) alone on top: passed; the pool comes from CMA on my firmware, 10 deep suspends, warm reboot.
  - `0153` alone on top: passed; the USB tree is the same with the switch on and off, 10 deep suspends with it off.
  - The move to 6.18.71 alone: passed, all patches exact, 20 deep suspends with no problem and no oops, display,
    network and all 5 sound cards as before, and a USB-C stick plugged in and pulled out while asleep (`0138`).
- Checked in the cloud: clang W=1 of every Sky1/CIX folder the patches touch, no new warnings; tests/run.sh passes.
- `setup.sh --prebuilt` for 6.18 downloads a kernel named after `KV` from the release, so this change merges together
  with the first release that carries a 6.18.71 kernel.

## 2026-12-23: Andrea Righi's asym idle selection patch tested on the board (2026-12-20)

- Andrea Righi's LKML patch "sched/fair: Ignore marginal capacity gaps in asym idle selection" treats CPUs within
  the `capacity_greater()` margin as equal when picking an idle CPU. This board has five capacity levels (1024, 984,
  905, 866, 279), and the two 984 cores sit within that margin of the two 1024 ones.
- Backported to 7.3.8: two hunks needed a hand fix, since 7.3 has no `select_smt_priority` label yet; the change is
  the same. A/B/A on an idle board with schedutil, release, patched, release:
  - Four stress-ng CPU workers at 85% load (5 ms slices), on the four big cores: about 2,660 and 2,700 migrations
    per 50 s on the release kernel, about 88 with the patch (3 rounds each). Without it the tasks move between the
    1024 and 984 cores on almost every wakeup.
  - hackbench (pipe, process and thread, `-g 8` and `-g 16`, 10 rounds each): within noise.
  - cyclictest beside the same load, one run each: worst case about 10 ms on both release runs, 431 us patched (an
    indication only).
  - Nothing new in dmesg.
- Not carried in my kernels; a Tested-by reply is drafted. STATUS updated.

## 2026-12-23: upstream ledger after Linux 7.3.10 and 7.3.11

- `scripts/upstream-check.py --track 7` on Linux 7.3.10 (2026-12-20, gregkh tag `ea5adf2e9`): `0143` (`sbsa_gwdt` WOR
  on resume) `UPSTREAM`, `0055` (Chen Yu's SIS_UTIL fix) and `0182` (Cadence GPIO irqsave) `UPSTREAM?`. The move to
  7.3.11 drops all three and refreshes `0047` on top of the hwmon 2/2 (the firmware 1/2 still waits for Sudeep
  Holla). The eleven patches that run listed as not applying needed no port: in the 7.3.11 set every patch applies in
  order, and only `0018` and `0047` changed.
- The 7.3.10 NVMe host memory buffer change for suspend does not run on this board's deep suspend, so nothing is
  needed for it.
- Armbian rebased `cix-7.3` `0017` and `4033` for 7.3.10 (armbian/build `18e71fb`, 2026-12-19); `4033` keeps its own
  resume code on top of the upstream WOR restore. With `0055` dropped, Armbian `4017` and CIX PR 105 can retire the
  old stop-gap.
- docs/UPSTREAM-LEDGER.md: watch list, retire list and the `0047`, `0055`, `0143`, `0182` rows updated.

## 2026-12-24: NPU unbind and bind crash, power-domain fix (7.4, 7.3.11, 6.18.71)

- On the 7.4 check kernel, unbinding and binding the NPU driver again oopsed on the second bind (2026-12-22), in
  `software_node_get_reference_args` from `sky1_npu_probe`. Cause: the CIX power-domain patch (7.3 `0071`, 6.18
  `post/0024`) sets the virtual device's fwnode after `device_register()` in `genpd_dev_pm_attach_by_id()`. At
  unregister the driver core then drops a reference to the NPU's software node that was never taken, so the second
  unbind frees the node. 7.3.11 and 6.18.71 handle these references the same way as 7.4, so all three should be
  affected.
- Fix: a follow-up to that CIX patch in `drivers/pmdomain/core.c`, the same diff for 7.4, 7.3.11 and 6.18.71. With
  it I can test the NPU devfreq fix again, which had been held back by the crash.
- Board, 7.4 check kernel (2026-12-23 to 24):
  - Without the fix: the oops on the first rebind, as expected.
  - With the fix built in: 5 of 5 unbind and bind cycles clean, `/dev/aipu` back each time, NPU benchmark 1.62 ms
    mean.
  - Plus the NPU devfreq fix (module swap): another 5 of 5 cycles clean, no "duplicate OPPs" message, 1.17 ms mean.
- Board, 7.3.11 (2026-12-24): the power-domain fix alone still crashed on the first rebind, this time in the NPU
  driver: it also needs the NPU driver's fix for state left behind at unbind. With both, 5 of 5 cycles clean, and the
  regression run on the same boot matched the release run (26 of 26 deep suspends). Adding the NPU devfreq fix gave
  5 more clean cycles with no "duplicate OPPs" message.
- Board, 6.18.71 (2026-12-24): the power-domain fix built in, with the NPU module that carries the fix for driver
  state left behind at unbind: 5 of 5 unbind and bind cycles with no oops, `/dev/aipu` and the NPU's software node
  back each time. The standard 6.18.71 check on the same boot passed: 20 of 20 deep suspends, no new errors. The
  NPU devfreq fix on top passed too.
- So on 7.3.11 and 6.18.71 the unbind and bind fix is three patches, tested one at a time in this order: the
  power-domain fix, the NPU unbind state fix, the NPU devfreq fix. They are files for now, not on main yet.

## 2026-12-24: RX8900 alarm follow-up and USB-C plug direction under ACPI, board runs

- RX8900 alarm follow-up (on top of `0186`; 7.3, 6.18 and the Armbian `edge` and `current` copies). Armbian's
  review bot found two real gaps in the Armbian copy of `0186` (armbian/build PR 12063): the RTC core gives up on an
  alarm when its time read fails and does not retry, and the alarm could already be due by the time it is written.
  The follow-up turns the update interrupt on when the alarm flag is seen, so a failed read is retried a second
  later, and reads the time again after the alarm write to catch an alarm that became due during it.
  - Board, on my 7.3.11 and 6.18.71 kernels and on Armbian `edge` and `current` (2026-12-24): alarms on time,
    recovery after injected failed time reads, 3 of 3 late alarm writes caught, 20 of 20 deep suspends on each.
    Without the follow-up, 7.3.11 lost the alarm in the failed-read test.
- USB-C plug direction under ACPI: with the plug reversed, a USB 3 stick in the USB-C port ran at 480 Mb/s instead of
  5 Gb/s (seen once, on 6.18.71). The `cix-usbdp` PHY looks up the register block for the plug direction bit through
  the device tree only, so under ACPI the bit is never written. The fix follows the same reference through ACPI
  (`cix,usbphy_syscon`), the same diff on 7.3.11 and 6.18.71.
  - Board, 2026-12-24: the checks that need no hands passed on both kernels (the PHY finds the register block at
    boot, 20 of 20 deep suspends each). Not proven yet: 5 Gb/s with a reversed plug needs a real plug-in by hand.
- Neither change is on main yet; these are files waiting for their pull requests.
- 2026-12-24: the RX8900 follow-up is on armbian/build PR 12063 (`edge` 4055, `current` 2020, next to `0186`'s 4053
  and 2019), with the PR description updated and a reply to the review posted. The PR is still open.
  docs/UPSTREAM-CONTRIBUTIONS.md and docs/UPSTREAM-LEDGER.md now list it.

## 2026-12-25: 7.3.11 single-fix runs and full regression run; NPU and codec on the GPU's clock domain

- Single-fix runs on 7.3.11 (2026-12-25), each fix on its own test kernel on top of the set that had already passed:
  all passed. They cover the 7.4 review fixes carried to 7.3 (NPU, DSP remoteproc, ACPI reset lookup, thermal, audio,
  pinctrl and PHY), the NPU sysfs lockdep fix and the two other pending kernel 7 fixes. The USB-C plug direction fix
  was in the base for the later ones.
- Full regression run on a development build of 7.3.11 with all my fixes so far, 21:02 UTC: 20 of 20 timed deep
  suspends with no problems, no oopses, and the RX8900 and NPU checks passed. The release set gets its own full board
  run.
- Not covered yet: deep suspend with the GPU busy. The test's GPU load (glmark2) ended before the first suspend, in
  this run and in every run since the start of the single-fix series, so those suspends ran with the GPU idle. A
  corrected test is planned.
- USB-C plug direction fix on 7.3.11, by hand: a USB 3 stick plugged in reversed now links at 5 Gb/s, with the data
  read back matching. Four reversed runs wrote at about 65 MB/s, and three direct reads gave 155 MB/s; one run the
  normal way round wrote at 99 MB/s. Whether the direction changes the speed is still open.
- NPU and codec on the GPU's clock domain (found 2026-12-25, 15:04 UTC on 7.3.11): under ACPI the kernel drops the
  domain number from the firmware's power-domain reference, so the NPU (SCMI performance domain 8) and the video
  codec (domain 9) are attached to domain 0, the GPU's (`gpu_core_0`): all three list the GPU's speeds, 72 to
  1000 MHz. A speed request for the NPU would move the GPU's clock. CIX describes the same symptoms in
  cixtech/cix-linux-main issue 67. The fix keeps the domain number (7.3 and 6.18, the same change); compiled only,
  not yet run on the board.
- The fixes are in the next entry. The clock domain one had its own board run on 7.3.11 the same day: the GPU, the NPU
  and the codec are each on their own domain; the NPU lists 400 to 1200 MHz and the codec 150 to 1200 MHz. Setting the
  NPU speed works (`mobilenet_v2` 2.30 ms at 400 MHz, 1.48 ms at 1200 MHz), and at the default the benchmark is no slower
  than before. 10 of 10 deep suspends, no oops or warning. vkmark 3581 with the fix and 3576 without it, same day.

## 2026-12-26: kernel 7 gets 27 more fixes (220 patches)

The fixes from the entries above move from files into `patches/7.3/`: 193 patches become 220. Each fix passed its own run
on 7.3.11 first (`0222` and `0239` as a pair).

- `0185` NPU: the driver's run-time sysfs attributes get a lockdep key, so a lock-checking kernel keeps lockdep on.
- `0190` HDA: the audio DMA pool uses the range the firmware reserves when it really is reserved, and CMA otherwise
  (as on my firmware).
- `0219` the DP clock given back when the host init fails; `0220` the USB-DP PHY init fails when the PHY does not power
  on; `0221` panthor leaves its SCMI performance domain when it unbinds.
- From my review of the CIX drivers:
  - NPU: `0222` no driver state left behind after a failed probe or an unbind; `0223` the probe fails cleanly when the
    cores are missing; `0224` the dma-buf map callback passes on the real error code; `0236` the interrupt goes before
    the workqueue; `0238` a suspend waits up to 2 s for running jobs.
  - DSP remoteproc: `0225` and `0226`, probe and resume error paths. My board has no DSP firmware, so a
    running DSP is not covered.
  - ACPI resource lookup `0227`, CPU power model `0228`, HDA `0229`, I2S `0230`, audio clocks `0231`, audio resets
    `0232`, pinctrl `0233`, USB PHYs `0234` and `0235`: error paths, reference counts, and no unbind where a driver
    cannot support it.
- `0239` and `0240`: the NPU unbind and bind fixes (2026-12-24 entry), which also need `0222`.
- `0241` USB-C: the plug direction bit is set under ACPI, so a USB 3 stick runs at 5 Gb/s with the plug reversed too.
- `0242` RX8900: the alarm survives a failed or late time read (2026-12-24 entry).
- `0244`: the NPU and the video codec are on their own clock domains (2026-12-25 entry).
- `0245` USB PHYs: a module parameter, `probe_reset`, for PCIe link tests. The default keeps today's behaviour. It has
  the highest number because it changes the same lines as `0195`, so it has to apply after it.
- Every patch applies to 7.3.11 with `git apply`, in order, no fuzz.
- Full board run of exactly this set, 2026-12-27: passed. All 220 patches applied exactly, and the source is the same
  as the one checked in the cloud. 20 of 20 timed deep suspends, 3 of 3 with the GPU busy and 3 of 3 with the CPU on
  the performance governor, no problem and no oops. 5 of 5 RX8900 alarms on time, and the clock domains are right
  before and after the suspends. glmark2 1698 (1711 in the earlier full run), vkmark 3580 (3576), the NPU benchmark no
  slower.
- The check script's total says 3 problems, which is a fault in the script: its old GPU-busy part adds one each time
  glmark2 isn't running, and there glmark2 never started. Those three suspends were clean, and I don't count them as
  GPU-busy; the 3 above come from the newer test, which checks that glmark2 draws before and after each suspend.
- The USB-C stick was offline in these runs, so they don't cover USB-C data. The single runs of the plug direction fix
  do.
- Overnight soak of exactly this set, 2026-12-27: passed. 120 of 120 deep suspends with no problem and no oops. The
  kernel log is complete (27,333 records, no gaps). Full GPU, NPU and CPU load before and after, 66 C at most.
- Merge this only when a release built from it is published (see the 2026-12-23 entry on 7.3.11).

## 2026-12-26: kernel 6.18 gets six more ports (286 patches)

Six kernel 7 fixes from the entry above, whose 6.18 ports passed on my board on 6.18.71, move into
`patches/6.18.71/post/`. Each is the same change as its kernel 7 version. 280 patches become 286.

- `post/0154` (7.3 `0222`), `post/0171` (`0239`) and `post/0172` (`0240`): the NPU can be unbound and bound again.
- `post/0173` (`0241`): the USB-C plug direction bit is set under ACPI, 5 Gb/s with the plug reversed.
- `post/0174` (`0242`): the RX8900 alarm survives a failed or late time read.
- `post/0175` (`0244`): the NPU and the video codec are on their own clock domains.
- Single runs on 6.18.71 (2026-12-24 and 25): `0171` built in with `0154` as a module, 20 deep suspends and 5 unbind
  and bind cycles; `0172` on top, 5 more cycles; `0173`, 20 deep suspends and a reversed stick at 5 Gb/s with the data
  read back matching; `0174`, 20 deep suspends, recovery after injected failed time reads and 3 of 3 late alarm writes
  caught; `0175`, each device on its own domain before and after 10 of 10 deep suspends, no oops and no SCMI or OPP
  lines, vkmark 3599 (3575 without the fix), the NPU benchmark no slower than without it, and setting the NPU speed
  works: 2.48 ms at 400 MHz, 1.75 ms at 1200 MHz.
- Full board run of exactly this set, 2026-12-26: passed. All 286 patches applied exactly. 20 of 20 timed deep
  suspends and 3 of 3 with the GPU busy, no problem and no oops. 300 of 300 frames decoded in hardware, 5 of 5 RX8900
  alarms on time, and the clock domains are right before and after the suspends. vkmark 3508 (3575 in the earlier
  run), the NPU benchmark no slower.
- The USB-C stick was offline in these runs, so they don't cover USB-C data. The single runs of the plug direction fix
  do.
- Overnight soak of exactly this set, 2026-12-27: passed. 120 of 120 deep suspends with no problem and no oops. The
  kernel log is complete (45,050 records, no gaps). Full GPU, NPU and CPU load before and after, 67 C at most.
- The numbers in `post/` are not consecutive. A missing number is not on main.

## 2026-12-26: upstream ledger brought up to the 7.3.11 and 6.18.71 sets

- docs/UPSTREAM-LEDGER.md: rows for the new kernel 7 patches (`0185`, `0190` and those from `0193` on), each with its
  6.18 counterpart. The 6.18 column now points at `patches/6.18.71/post/` for every port that moved there from
  `patches/6.18-untested/`, including `post/0154` and `0171`-`0175`; ports that exist only as files are marked "port
  not on main yet".
- The `patches/6.18.66/` paths are now `patches/6.18.71/`, with `0058` and `0074`/`0118` in the list of refreshed Sky1
  patches, and `0088` (btrtl) marked as skipped because 6.18.71 has it.
- The 6.18 forms of `0143` and `0182` are marked dropped (6.18.71 has both mainline fixes); the watch and retire lists
  say the same for Armbian `2015`.
- No new check run: the rows follow the patch files.

## 2026-12-26: Armbian PR 12063 merged

- armbian/build PR 12063 (the RX8900 update interrupt only in the alarm minute, 7.3 `0186`, and its review follow-up,
  `0242`: `cix-7.3` 4053 and 4055, `cix-6.18` 2019 and 2020) was approved and merged by igorpecovnik on 2026-12-24 at
  21:04 UTC. docs/UPSTREAM-CONTRIBUTIONS.md now counts 20 Armbian PRs merged and 48 patch files (32 edge, 16
  current), with none open; docs/UPSTREAM-LEDGER.md and STATUS updated.

## 2026-12-28: release v2026.12.28 (7.3.11 and 6.18.71)

- Both tracks built on my board from one commit, `5065625`: `7.3.11-sky1` (220 patches) and `6.18.71-sky1`
  (286 patches). `VERIFIED v2026.12.28: 7 assets, tracks 7 6.18, commit 506562549eca9998d20f99cf8a97b0eeaf26e789, SHA256SUMS 90dbfef3bb26da9b9f86b182c7e4577372fdb0a08a09e8b0badb0a2bc9bea8a4`
- Full board runs and overnight soaks of both patch sets before the release: see the two entries of 2026-12-26.
- Release board test of the .debs: Both passed on 2026-12-27. 7.3.11: 20 of 20 timed deep suspends and 3 of 3 with the
  GPU busy, no oops and no warning. 3 of 3 warm reboots, and the NVMe drive's unsafe shutdown count did not change.
  NPU: MobileNetV2, 500 runs, 1.52 ms on average. A USB-C stick, plug the normal way round: 5 Gb/s, data check passed.
  The wired network runs at 1 Gb/s and comes back after a suspend. 6.18.71: 20 of 20 timed deep suspends and 3 of 3
  with the GPU busy, no oops and no warning. 3 of 3 warm reboots, and the unsafe shutdown count did not change. NPU:
  MobileNetV2, 500 runs, 1.54 ms on average. The same USB-C stick: 5 Gb/s, data check passed. On both kernels the
  wired port's transmit error counter goes up at each suspend.
- Published 2026-12-27 3:21 PM Ottawa time, before this change was merged, because `setup.sh --prebuilt` downloads a kernel named after
  `KV`. `kernel.conf` now names this release on both tracks, and v2026.12.11 is superseded.
- README, INSTALL and the docs pages now say 7.3.11 and 6.18.71, and no longer call 6.18 frozen.

## 2026-12-27: README build examples name the current release

- The release build and package examples in README.md ("Building for distribution") now use the tag v2026.12.28
  instead of v2026.12.11.

## 2026-12-27: reset wait passed on the board (both kernels); 6.18 DRM card order after warm reboots

- The reset-wait fix (both Sky1 reset drivers in my kernels now wait briefly after asserting or releasing a reset;
  7.3 `0246`, 6.18 `post/0176`) passed on four test kernels: 7.3.11 and 6.18.71, each as a debug build (with
  `CONFIG_DEBUG_ATOMIC_SLEEP`) and as a normal build. Both patches are on main with this change, for the next release:
  kernel 7 goes from 220 to 221 patches and 6.18 from 286 to 287. v2026.12.28 does not have them.
- Why: until now both drivers changed the reset and returned at once. The mainline and CIX reset drivers wait at
  least 50 us after each change, and now mine do too. I found the difference by comparing the drivers. I know of no
  failure caused by it, so this is a precaution, not a repair of something seen.
- The 6.18.71 normal run was first judged FAIL by the test script ("warm reboots with the same devices 0 of 5") and
  then rejudged PASS by hand. The only difference was the DRM card numbering: on the first boot the two display
  controllers registered before the GPU, and on all 5 warm reboots the GPU registered first and took `card0`.
  Ignoring card numbers, the device lists match exactly (0 differences in 274 lines). I read it as a probe-order race
  between the two drivers, not a lost device. 7.3.11 kept the same order on all 5 reboots.
- Known difference from now on: on 6.18 the DRM card numbers can change between boots. Compare device lists without
  the card numbers, and refer to the GPU and the display controllers by their driver, not by `cardN`.

## 2026-12-28: Armbian PR 12131 merged; PR 12065 still open

- armbian/build PR 12131 merged at 04:43 UTC: Armbian's current 6.18 kernel now has CIX's fix that keeps the NPU and
  the video codec off the GPU's clock domain under ACPI (`cix-6.18/2021`, CIX's patch, which edge already carried),
  board-tested on my Orange Pi 6 before I sent it. docs/UPSTREAM-CONTRIBUTIONS.md: 21 Armbian PRs merged, 2 vendor
  fixes brought over; the patch file count is unchanged. The ledger row for 7.3 `0244` (my own form of the fix)
  lists it.
- armbian/build PR 12065 (not mine: Armbian's current kernel for this board moves to 7.3) is still open; it keeps my
  `cix-7.3` patches.

## 2026-12-28: pin settings, my pin driver kept (no port of CIX's ACPI pin code)

I compared my pin driver with CIX's full ACPI pin code (cix-linux-main `99c1300`, 7.3 `0048`, 6.18 `00485`, which
Armbian edge also runs) against the board's own firmware tables, and read the pin registers on the board. Decision:
keep my driver, port nothing, change nothing. This replaces the open item to port CIX's code.

- The firmware tables give 66 pins to devices that are active on this board. My driver sets 32 of them (the 31 general
  board pins, including the power key, and the HDMI bridge pin). CIX's code would also set the other 34.
- Board reading, 2026-12-28, all pin registers on my 7.3.11 kernel before and after one deep suspend: 29 of those 34
  pins already hold the firmware's values, and no pin changed across the suspend.
- The five that differ:
  - One Wi-Fi slot power pin: the firmware asks for a stronger output and a cleaner input. The pin only holds a power
    switch on, and its function and pull-up are already right, so I expect neither to matter (not tested).
  - Four USB over-current pins: on my kernel they are routed inside the chip to the USB controllers; the firmware
    tables, and so CIX's code, make them plain inputs, which no USB driver reads. Following the tables would switch
    off a warning path that should work now. Proven: the register values, which controller each pin belongs to, that
    nothing in my patches sets them, and that the USB driver never reads the plain input. Not proven: whether the boot
    firmware or the chip's default selects the USB function, that the board wires these lines to its USB power
    switches, and that a real over-current would be logged (none in the saved logs; I will not cause one on purpose).
- Suspend: deep suspend resets the main pin controller. My driver writes its 15 pins there back at resume, and the
  other 20 come back with the firmware's values. CIX's code restores only pins whose own driver asks for it: on
  Armbian edge (pin dumps from 2026-12-10), 14 board pins had lost their settings after the first suspend and were
  still wrong after the fifth. The 14 pins on the second controller keep their settings through suspend.
- The sound pins did not cause the HDA crash at resume: the crash came back with the sound card group left out, and
  7.3 `0140` fixed the real cause (the sound driver talking to a controller whose clocks were off).
- Limits: the new reading is from 7.3.11 only. The pin code is the same in 6.18, so I expect the same values there,
  but I have not read them. The firmware also names pin groups for the five PCIe controllers and five sound links
  without defining them, so neither driver can apply those.

## 2026-12-28: transmit errors after a suspend come from netconsole on my test boots

The release board test of 2026-12-27 (entry above) said the wired port's transmit error counter goes up at each suspend
on both kernels. That is true of my test boots but not of an everyday boot. No patch is needed.

- Cause: at resume the kernel sends its held-back console messages right after the devices are back, but the link
  needs another 2 to 4 s. Netconsole does not wait for the link, and the network chip counts each packet sent with no
  link as one transmit error. Normal traffic waits for the link and is not affected.
- It only adds up when every kernel message goes to the consoles. The board's console level is 4 (errors and worse);
  my one-time test boot entry adds `ignore_loglevel`, which sends about 200 lines per suspend. The everyday entry does
  not. Both suspend runs of 2026-12-27 were on the test entry.
- Board, 2026-12-28 (rise in the counter):
  - Awake, link down, 50 log lines with netconsole on: +50 on 7.3.11, +51 on 6.18.71; 0 with netconsole off.
  - 7.3.11, everyday entry, netconsole on: 0 in each of 4 deep suspends. With only `ignore_loglevel` changed: off 0,
    on +197, on +199, off 0.
  - 6.18.71, test entry, netconsole on: +76, +182, +187, +182 over 4 deep suspends; 0 in 3 with netconsole off.
- Not measured: 6.18.71 on the everyday entry, and why some suspends count fewer errors than lines (lines sent once
  the link is up would not count, which may be the reason).
- The lines sent before the link is back don't reach the log host; they are still in `dmesg`, the journal and on
  serial. STATUS.md now says this.

## 2026-12-28: USB-C plug direction reported to Sky1-Linux; release notes corrected

- Sky1-Linux/linux-sky1 issue 58, with the patch: under ACPI the USB-C PHY never writes the plug direction bit, so a
  USB 3 stick plugged in reversed runs at 480 Mb/s (my 7.3 `0241`, 6.18 `post/0173`). docs/UPSTREAM-CONTRIBUTIONS.md
  now lists it, with Sky1-Linux PR 57 (the clock domain fix, 7.3 `0244`, posted 2026-12-26), and the ledger row for
  `0241` points to it.
- The v2026.12.28 release notes now carry the corrected transmit error sentence (the netconsole entry above).

## 2026-12-31: false reserved-memory warning on device-tree boots gone (both kernels); keeping the firmware's NVMe link parked

- 7.3 `0247` and 6.18 `post/0177`: on a device-tree boot the kernel said "reserved memory is beyond device's set DMA
  address range" for the sound (HDA) controller, although it reaches that memory without trouble. The kernel compared
  the CPU's address of the memory, not the address the controller is given. The patch compares the right one. It
  changes only when the warning is printed, not how the memory is used.
- Board, 2026-12-31, one device-tree boot each, standard (non-Plus) DTB: 7.3.11 passed, the warning is gone. 6.18.71
  passed at about 14:12 UTC: no such warning, no oops and no other warnings. It is the first device-tree boot of 6.18
  that I have on record. "Before" is the 7.3.8 boot of 2026-12-14, which printed the warning.
- Not shown by these boots: that the warning still appears for memory that really is out of reach. That rests on
  reading the code. ACPI boots, the normal way this board runs, never use this code.
- Both patches are on main with this change, for the next release: kernel 7 goes from 221 to 222 patches and 6.18 from
  287 to 288. v2026.12.28 does not have them.
- Still open: in device-tree mode the HDA controller finds no codecs. The memory warning was not the cause.
- Correction to the entry of 2026-12-14: the wired link did come up on that boot (1 Gb/s after about 25 s, in the
  serial log). Under a device tree each PCIe host bridge gets its own domain, so the ports are named `enP1p97s0` and
  `enP2p49s0` instead of `enp97s0` and `enp49s0`, and the board was not at its usual address. README and STATUS now
  say so.
- Possible small cleanup, no fix started: on 7.3.11 in device-tree mode, `sky1_wdt_probe` (the Sky1 watchdog driver)
  sets off a workqueue warning. From the code: 7.3 warns about a workqueue created with neither `WQ_PERCPU` nor
  `WQ_UNBOUND`, as this driver's is; 6.18.71 has no such check, which fits its clean boot.
- Keeping the PCIe link that the firmware trained for the NVMe drive (the generic form I proposed on cixtech/cix-linux-main
  PR 106) is parked on both kernels; that patch was never on main. Board, 2026-12-30, release 7.3.11, with the USB PHY
  drivers told to leave the resets alone (7.3 `0245`): the link was up at the start, but dropped at 9.5 s, about 30 ms
  after the last USB PHY probe, and was down when the PCIe driver started. An earlier 6.18.70 boot (2026-12-22)
  dropped it at the same point. So something other than those resets takes the link down; I am not looking for the
  cause. The NVMe hand-off in the releases stays as it is, and the drive's unsafe shutdown count did not change.
- The generic HDA pool fix (7.3 `0190`, 6.18 `post/0152`: use the firmware's memory range only when the firmware really
  reserved it) was offered to CIX on 2026-12-31 on
  [issue 81](https://github.com/cixtech/cix-linux-main/issues/81#issuecomment-8255726135). It has not been sent as a PR.
- docs/UPSTREAM-LEDGER.md, docs/UPSTREAM-CONTRIBUTIONS.md, docs/KERNEL-7.md, STATUS.md and README.md updated.

## Open items

- Test result checks: first board run of `kcheck.py boot-check`/`selftest` (with `CONFIG_LKDTM=m` on the debug
  kernel), then every board result goes through `kcheck.py scan`.
- Coordinated disclosure (SECURITY.md): reported to CIX and CVE IDs requested (2026-12-11); publish the fixes when
  CIX ships its fixes or the coordinated disclosure window ends, then replace the notice with the advisory.
- 6.18: bring the ports marked "port not on main yet" in docs/UPSTREAM-LEDGER.md to main.
- 6.18: port each new kernel 7 fix that would apply to 6.18 into `patches/6.18-untested/` (compile-check it first,
  list it in that folder's README), and move it to `patches/6.18.71/post/` after its own board test on 6.18.
- PCIe PHY fix (7.3 `0147`): follow cixtech/cix-linux-main#112 (the Armbian PR 11791 is merged).
- Display after resume (7.3 `0150`-`0154`, board-tested 2026-12-10, picture confirmed by eye): follow cixtech/cix-linux-main PR 115 (armbian/build PR 11810 merged 2026-12-12; they carry `0150`-`0153`;
  CIX's and Armbian's ACPI pinctrl already re-applies the bridge's pad, so `0154` is mine only); drop `0154` once CIX's full ACPI pinctrl
  support is ported.
- RX8900 suspend-abort fix (7.3 `0149`, completed by `0160`): follow cixtech/cix-linux-main PR 114 (armbian/build
  PR 11793 merged 2026-12-12; `0160` added to PR 114 as `patches-7.3/4046`, with `0175` and `0181`). In Armbian,
  `0160`, `0175` and `0181` merged 2026-12-13 (PR 11824 on edge, PR 11837 on current), and `0186` with its follow-up
  `0242` on 2026-12-24 (PR 12063, both kernels). `0186` is in PR 114 as 4059.
- linlon-dp plane check (7.3 `0157`): follow Sky1-Linux/linux-sky1 PR 51.
- CIX driver review fixes (7.3 `0159`, `0162`, `0171`, `0172`, `0174`): follow cixtech/cix-linux-main PR 118
  (armbian/build PR 11830 merged 2026-12-12).
- Posted 2026-12-12: follow Sky1-Linux/linux-sky1 PR 47 (v3, `0156`) and PRs 52-56 (`0161`, `0162`, `0155`, `0158`,
  `0173`) and cixtech/cix-linux-main PR 119 (`0158`; the Armbian copy, PR 11836, merged 2026-12-13).
- Firmware ACPI report, including the TPM (an MSFT0101 device but no TPM2 table): follow cixtech/bios#10.
- USB-C plug direction under ACPI (2026-12-24 entry): 5 Gb/s with a reversed plug passed on 7.3.11 (2026-12-25) and on
  6.18.71 the same day, and the fix is in both kernels (7.3 `0241`, 6.18 `post/0173`). Still to do: whether the direction changes
  the write speed (about 65 MB/s reversed, 99 MB/s the normal way in one run).
- Deep suspend with the GPU busy (2026-12-25 entry): part of the full board run of both release sets.
- NPU unbind and bind crash (2026-12-24 entry): the fixes passed on the 7.4 check kernel and, with the NPU unbind
  state fix, on 7.3.11 and 6.18.71. They are in kernel 7 as `0222`, `0239` and `0240` and in 6.18 as
  `post/0154`, `0171` and `0172`.
- 7.4 check: NPU `mobilenet_v2` was slower on 7.4-rc6 (1.70 ms) than on 7.3.8 (1.33 ms). Compare the final 7.4 with
  7.3.11 at the next 7.4 check boot. It blocks nothing, since kernel 7 releases stay on 7.3 (2026-12-23).
- USB: follow the shutdown fix at cixtech/cix-linux-main#109 (the Armbian PR #11758 is merged).
- 7.3 `0139` (6.18 `post/0089`): its comment still hints that the sound pin group caused the HDA crash at resume; it
  did not (2026-12-28 entry). Correct the comment the next time the patch is touched.
- Generic HDA pool fix (7.3 `0190`): offered on cixtech/cix-linux-main issue 81 (2026-12-31); send it as a PR if CIX wants
  it.
- Device-tree boot: the HDA controller finds no codecs (2026-12-31 entry).
- 7.3 `0247` / 6.18 `post/0177` (false reserved-memory warning): not sent to mainline yet.
- Possible small cleanup: give the `sky1_wdt` workqueue an explicit `WQ_PERCPU` or `WQ_UNBOUND` flag, which would stop the
  warning on 7.3 device-tree boots (2026-12-31 entry).
- Pin settings: repeat the reading of all pin registers if a new firmware changes its pin tables (2026-12-28 entry).
- Install path: run `KERNEL_TRACK=7 scripts/setup.sh --prebuilt packages` on a freshly flashed Armbian image (the
  2026-12-03 run passed on a board that already had every package).
- UEFI variables: measure whether the firmware itself writes variables every boot (docs/UEFI-NVRAM.md).
- Signed release checksums: a later objective.
- Display: the board's USB-C DisplayPort output is untested (the test monitor's USB-C port is power-only).
- Quiet no-sink DP errors (7.3 `0105`, 6.18 `post/0058`): passed on the board (cases A and B on both kernels, D on 6.18.66);
  case C needs a real DP monitor.
- Review fixes from armbian/build #11597 (PR #78, both tracks): boot test (RTC time, `/proc/cpuinfo` model name,
  HDMI) on the next board build.
- NPU: check classification against ImageNet ground truth; more hub models.
- Kernel 7: the cause of the one 49 s build failure (not seen again in 20 builds); drop the debug
  patches `0050`/`0051`.
- Corruption crashes under full-chip load (`bench/CRASH-ANALYSIS.md`): appear fixed by firmware 20261118 (28 of 28
  uncapped runs on both kernels); on 20261019: not the external supply (A-B-A test); it
  comes from the cpu10-11 pair above 2.4 GHz (workaround: cap that pair at 2.4 GHz); a confidence run with the cap on
  the 6.18 track had 1 tool crash in 20 (2026-11-28), so 2.4 GHz is not fully clean; follow up with CIX on cixtech/bios#7, and decide whether to ship the cap as a boot setting. The
  earlier silent hangs under build load (2026-11-21, put down to NVMe heat) may be the same fault.
- Chen Yu's SIS_UTIL fix is in 7.3.10, so 7.3 `0055` is dropped with the 7.3.11 bump (2026-12-23); switch Armbian `cix-7.3` and cixtech/cix-linux-main#105 from the 4017 stop-gap to it.
- Firmware ignores "Restore AC Power Loss = Power On" (2026-11-28): reported as cixtech/bios#9; test longer cuts and
  cuts from the off state.
- NVMe: the link-trace and link-poll diagnostics (7.3 `0100`/`0101`, 6.18 `post/0053`/`0054`) stay until the
  fixes are fully in mainline Linux (decision 2026-12-02); then drop them or switch to the upstream form. The hang itself is
  fixed by PR #71, released in v2026.12.01.
- Review fixes of 2026-12-02 (7.3 `0108`-`0134`, 6.18 `post/0061`-`0084`) and the HDA pool fix (7.3 `0107`, 6.18
  `post/0060`): passed the board test for v2026.12.02; suspend/resume passed on 2026-12-06; HDMI audio heard on the
  monitor on 2026-12-09; still untested: DP cold plug and unplug with a real monitor and a dock (hands-on).
- NVMe upstream: follow cixtech/cix-linux-main#106 (CIX wants a more generic approach, 2026-12-14; my kernel-side attempt
  to keep the firmware's link is parked, 2026-12-31 entry), armbian/build#11628
  and Sky1-Linux/linux-sky1#49.
- Probe-thread error fix: follow cixtech/cix-linux-main#107 and Sky1-Linux/linux-sky1#50.
- CIX review findings: follow cixtech/cix-linux-main#110.
- Mainline: SCMI sensors series: v2 of 1/2 waits for Sudeep Holla (SCMI firmware tree), 2/2 is in
  7.3.10, and 7.3 `0047` is refreshed on top of it; drop `0047` once 1/2 is in a 7.3.y release too.
- Mainline: the `sbsa_gwdt` WOR-on-resume patch is in 7.3.10; 7.3 `0143` is dropped with the 7.3.11 bump
  (2026-12-23).
- CIX refresh: follow cixtech/cix-linux-main issue 111 (5 Armbian-merged fixes; GPU coherency and USB reboot panic planned
  for merge, HDA pool and AER asked for open-firmware retests).
- Upstream ledger: run scripts/upstream-check.py at each 7.3.y, 6.18.y and mainline release, with the stable
  queue's series files as `--queue`, and update docs/UPSTREAM-LEDGER.md. Candidate to drop now after one bench run:
  7.3 `0054` (no effect since `0055`).
- Kernel 7.4 and later: early warning only, on the exploratory branch, never released (decision 2026-12-23: kernel 7
  releases stay on long-term 7.3). For each new mainline kernel: check that the set applies and compiles, then one boot
  and one suspend soak. Look at this again if Armbian moves this board's edge kernel past 7.3.
- Kernel hardening (docs/HARDENING.md, released in v2026.12.07): `HARDENING=speed` itself (all three switches off)
  is not measured.
