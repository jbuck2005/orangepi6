# Status

## Security
- See [SECURITY.md](SECURITY.md).

## Release v2026.12.28: Linux 7.3.11 and 6.18.71
- [x] Kernel 7 on long-term 7.3.11, 220 patches (HISTORY 2026-12-23 and 2026-12-26). Board run of the full set:
      passed 2026-12-27, 20 of 20 deep suspends and 3 of 3 with the GPU busy. Overnight soak: 120 of 120 deep
      suspends.
- [x] Kernel 6.18 on 6.18.71, 286 patches, with the kernel 7 fixes that passed on 6.18. Board run of the full
      set: passed 2026-12-26, 20 of 20 deep suspends and 3 of 3 with the GPU busy. Overnight soak: 120 of 120 deep
      suspends.
- [x] Released in v2026.12.28, published 2026-12-27 3:21 PM Ottawa time, tag on `5065625`, `VERIFIED v2026.12.28: 7 assets, tracks 7 6.18, commit 506562549eca9998d20f99cf8a97b0eeaf26e789, SHA256SUMS 90dbfef3bb26da9b9f86b182c7e4577372fdb0a08a09e8b0badb0a2bc9bea8a4`.
      Release board test: Both passed on 2026-12-27. 7.3.11: 20 of 20 timed deep suspends and 3 of 3 with the GPU
      busy, no oops and no warning. 3 of 3 warm reboots, and the NVMe drive's unsafe shutdown count did not change.
      NPU: MobileNetV2, 500 runs, 1.52 ms on average. A USB-C stick, plug the normal way round: 5 Gb/s, data check
      passed. The wired network runs at 1 Gb/s and comes back after a suspend. 6.18.71: 20 of 20 timed deep suspends
      and 3 of 3 with the GPU busy, no oops and no warning. 3 of 3 warm reboots, and the unsafe shutdown count did not
      change. NPU: MobileNetV2, 500 runs, 1.54 ms on average. The same USB-C stick: 5 Gb/s, data check passed. In my
      test runs, which send every kernel message over the network (netconsole), the wired port's transmit error
      counter went up at each suspend on both kernels: those messages are sent before the link is back. Normal traffic
      is not affected. On a normal boot of 7.3.11 the counter stayed at 0 (2026-12-28, HISTORY.md).

## Fixes after v2026.12.28 (on main, for the next release)
- [x] 7.3 `0246` and 6.18 `post/0176`: both Sky1 reset drivers wait at least 50 us after a reset is asserted or
      released, as mainline and CIX do. A precaution: I know of no failure caused by the missing wait. Passed on my board
      2026-12-27 on 7.3.11 and 6.18.71, each as a debug build and a normal build (HISTORY 2026-12-27). With it
      kernel 7 had 221 patches and 6.18 had 287. Not yet in a release.
- [x] 7.3 `0247` and 6.18 `post/0177`: the kernel no longer warns about the sound controller's reserved memory on a
      device-tree boot. The memory was in reach all along; the check compared the wrong address. Passed on my board
      2026-12-31, one device-tree boot each on 7.3.11 and 6.18.71 (HISTORY 2026-12-31). ACPI boots, the normal way
      this board runs, never use this code. Kernel 7 now has 222 patches and 6.18 has 288. Not yet in a release.

## Kernel 6.18 track: frozen 2026-12-07, updated again since 2026-12-23
- [x] 2026-12-23: 6.18 follows its stable releases again, and kernel 7 fixes are ported and board-tested one at a time.
      The two decisions below are history.
- [x] My decision: no more updates to the 6.18 track. Releases keep 6.18.66 as it is; new kernel fixes go to
      kernel 7 only. Armbian is expected to drop 6.18 at year end.
- [x] Fixes that would apply to 6.18 but are not carried: [patches/6.18-untested/](patches/6.18-untested/), with
      6.18 ports that are compile-checked only, not board-tested, and never applied by any script (my decision,
      2026-12-07). First: the watchdog resume fix (7.3 `0143`); the 6.18.67 stable bump is listed there too.

## Phase 1: GPU (working, 2026-11-18)
- [x] Diagnosis: the generic Armbian 6.18 kernel has no panthor driver, boots ACPI, and leaves the GPU unbound with no `/dev/dri`.
- [x] Kernel 6.18.14 + Sky1-Linux patches apply cleanly. The build toolchain runs without root.
- [x] Non-Plus DTS written and checked against the board's ACPI PCIe description.
- [x] Build finished
- [x] Test boot (ACPI mode, `install.sh arm acpi`): panthor probes, `/dev/dri/renderD128` exists, NVMe and NICs come up
- [x] Results (`scripts/gpu-test.sh`): Vulkan via panvk (Mesa 26.0.8, Ubuntu) on Mali-G720 MC10; GLES 3.1 via Panfrost;
      `glmark2-es2-drm --off-screen` 1591; `vkmark --winsys headless` 3460 (llvmpipe on Armbian: 741)
- [ ] Device-tree boot (`arm dt`): not needed for the GPU after all, since the Sky1 patches power the GPU in ACPI mode.
      Tried 2026-12-14 on release 7.3.8 with the standard (non-Plus) DTB and `acpi=off`: login and NVMe worked. The
      wired link did come up at 1 Gb/s, but under other interface names (`enP1p97s0` instead of `enp97s0`), so I first
      took it for down. The onboard HDA controller (analog ALC269VC codec) finds no codecs: still open. The "reserved
      memory is beyond device's set DMA address range" message was a false warning and not the cause; it is gone with
      7.3 `0247` / 6.18 `post/0177` (2026-12-31). Not usable yet.
- [x] sky1 is the default boot (`install.sh default`), with automatic fallback to Armbian

## Kernel 6.18.64 LTS (on main since PR #1)
- [x] The Sky1-Linux 6.18.14 patches rebased onto 6.18.64 with a 3-way merge. 134 of 139 apply unchanged; 5 are
      refreshed in `patches/6.18.66/` (conflicts in alc269 audio, macb ACPI ID includes and arm_scmi ACPI resolved by
      hand; 0011 irqchip/iommu and 0118 smmu-v3 merged without conflicts). Patching is strict: no fuzz.
- [x] 6.18.64 has the stable backport of the new syscore API (`register_syscore`, callbacks take `void *data`).
      `patches/6.18.66/post/0001` converts the Sky1 PDC irqchip and PCIe drivers, as the Sky1 6.19 track does.
- [x] Cross-compile check for arm64 (compile only; the board build is native)
- [x] Board test (native build, gcc 15.2): 6.18.64-sky1 boots in ACPI mode; panthor, panvk and Panfrost OK
      (`setup.sh check`); NVMe, all 3 PCIe links (SMMU bypass STEs, no AER/SMMU faults) and both RTL8125 NICs up.
      Benchmarks match 6.18.14: vkpeak FP32 1205 GFLOPS, vkmark 3544.
- [x] netconsole warned once at boot ("exceeded budget in poll"): the r8125 "other" MSI-X vector reported work at
      netpoll's budget of 0. Fixed in `patches/6.18.66/post/0002`.
- [x] Two silent resets under -j6 build load on 6.18.64 before the fixes. A later boot showed the cause: a sky1-pcie.2
      (NVMe) AER interrupt storm with nothing in the AER registers, right after "waiting PHY is ready! retries = 1",
      the same as the first kernel-7 boot. From kernel-7: `post/0003` returns IRQ_NONE for such interrupts, disables
      the line after 64 in a row and rate-limits AER logging; `post/0004` clears local errors latched during PHY
      bring-up (masked from the local IRQ, so nothing else cleared them).
- [x] With the fixes (323a39d): 1 h load tests (kernel build at -j6, then `stress-ng --vm 6 --cpu 6`) at 6000 and
      6400 MT/s, 0 resets, 0 ECC errors, no AER storm, peak 70 °C. RAM speed was not the cause.
- [x] A reset 2 min after a build left every `.ko` zero-length (ext4 delayed allocation, caught by `install.sh
      verify`). Build and stage now `sync`.

### What it took (all checked by `install.sh verify`)
- The initramfs must be built with a clean environment. The toolchain's `LD_LIBRARY_PATH` made
  `copy_exec` pack libcrypto under the build tree, so modprobe/udevd failed and init exited.
- The initramfs `dd` is klibc's: no `conv=fsync`, and `seek=` reads through the disk (minutes for an area near
  the end of a 1 TB drive). The boot logger uses its own busybox `dd`, which seeks, and flushes explicitly.
- The boot logger writes to the raw disk, so it must never write to a place that is no longer its log file. The
  area's first 4 KiB block is a header with a random id; the initrd's conf carries that id and the disk's stable
  id (WWID or card id from sysfs, not the kernel name `nvme0n1`). At boot the logger finds the disk by that id
  and reads the header back before every write; if the id is not there (file moved or deleted, another disk,
  filesystem copied) it writes nothing and says so once in the kernel log. `stage` keeps an existing area where
  it is, and zeroes the header before it ever removes the file (`scripts/bootlog-area.sh` explains the order).
  Run `install.sh stage` again after resizing or moving the root filesystem.
- The NICs (RTL8125B, rev 05) now use mainline r8169, which reads the real MACs. With an r8125 build
  (`NIC_DRIVER=r8125`), that driver can't read them in ACPI mode, so `stage` pins them with `.link` files
  (match `Driver=r8125` + PCI path).

### Debugging aids
- Debug UART: the 2x2 `DEBUG` header next to the left RJ45 (UART2, 3.3 V, 115200 8N1).
  Firmware, GRUB and kernel all log there. The firmware has no SPCR table, so test boots use
  `earlycon=pl011,mmio32,0x040d0000` (`SERIAL=1 install.sh arm ...`).
- The GRUB test entry saves `sky1_picked`/`sky1_stage` to grubenv. `install.sh bootlog` prints them
  with the raw-disk boot log.
- FIXED 2026-11-21 (r8169 default): firmware PCIe link training for the NICs failed after every warm reboot
  from a sky1 kernel with r8125, and then there was no network at all, even on Armbian. Cause: state r8125 sets in
  the chip at probe (it also fails with the NICs never opened); not PERST#, the shutdown hooks, ASPM, the NIC config
  space, EPHY or the PCIe controller. With r8169: 5 of 5 reboots trained. Earlier notes: Serial log (40 firmware boots, 2026-11-17..19): 5 failures, every one right
  after a sky1 session, both ports `Ltssm State:40C80` = Polling.Compliance (receiver detected, NIC silent).
  Empty ports read 40080 = Detect.Quiet. A 30 s power-off fixes it. The NIC rails are switched by GPIO038/039
  (S5 GPIO0 lines 27/28, schematic p19-20; firmware drives them as outputs, high). Switching them from
  Armbian through /dev/mem froze the board twice, so `scripts/nic-power.sh` is experimental and gated.
  Supported workaround: a local smart plug driven by `tools/plug-watch.ps1` from the serial log (tested: one
  cycle through Home Assistant, 2026-11-19). It does not restart the board on its own: after a
  power cut the board stays off even with an RTC battery and "Restore AC Power Loss = Power On" (2026-11-28,
  `bench/RTC-AND-POWER-LOSS.md`, [cixtech/bios#9](https://github.com/cixtech/bios/issues/9)), so the power button is needed. The NIC issue itself is fixed by `r8169`.

## Kernel 7.3.5 (`KERNEL_TRACK=7`, merged 2026-11-22, the default since v2026.11.24)
- [x] Sky1-Linux `patches-next` (made for v7.0-rc1) forward-ported to kernel.org 7.3.5: 26 patches picked cleanly,
      17 conflicts resolved by hand (Panthor hand-ported), `0044` for 7.x API changes. Details in `docs/KERNEL-7.md`.
- [x] Native build on the board; boots in ACPI mode; `setup.sh check` passes; GPU benchmarks at parity with 6.18.
- [x] PCIe AER interrupt storm on 7.x: `0045` guard, `0049` local-error clearing, `0052` re-arm, and `0053`, which acks
      the LTSSM-transition indication that held the line asserted (the root cause). Quiet on every boot since; not
      yet seen on a boot that would have stormed.
- [x] 1 h load test at 6000 MT/s passed; warm reboot test passed.
- [x] CPU scheduling gap (12-20% slower, threads on the little cores) found and fixed: `0055` (wakeup scan cut short by
      SIS_UTIL; since 2026-11-30 `0055` is Chen Yu's upstream fix in place of my stop-gap). As booted now equals pinned and is within about 2% of 6.18.64. See `docs/kernel7-cpu-scheduling.md`.
- [x] Mainline `r8169` for the NICs (same as 6.18 on `main`); real MACs on the first 7.3.5 boot with it.
- [x] Released as v2026.11.22 (pre-release).
- [x] `0053` confirmed on a boot where the storm would have happened (the bit was latched, cleared, no storm).
- [x] Proving run on the release build (with `0056`): 10/10 warm reboots, 3/3 cold boots, 8 h of full builds and
      `stress-ng --verify` (16/16 stress rounds, 15/16 builds; one 49 s build failure, cause unknown, log lost).
- [x] Released as **v2026.11.24** and made the default; 6.18.64 LTS stays available with `KERNEL_TRACK=6.18`.
- [x] A 10 h run with per-cycle logs (2026-11-24): 20/20 builds, 19/19 stress rounds, no errors; the 49 s build
      failure did not recur.
- [x] USB host on 7.x (`0061`; 0 USB buses on every 7.3.5 boot before it) and CIX's USB, watchdog and SCMI fixes
      (`0062`-`0069`), then the rest of CIX's fixes (`0070`-`0090`). Released in v2026.11.29.
- [x] CIX display drivers (`DRM_CIX`) ported to the 7.3 DRM APIs (`0091`), CIX's 26Q2 display update (`0092`)
      and the no-sink DP fix (`0093`), 2026-11-29: HDMI tested with a monitor on 7.3.5. On `main`.
- [ ] Drop the debug patches `0050`, `0051` only once the reboot and AER fixes are fully in mainline Linux (decision
      2026-12-02); until then they stay in the series.

## Kernel 7.3.7 / 6.18.66, HDA fix and review fixes (2026-12-02, released in v2026.12.02)

- [x] Kernel bump to 7.3.7 and 6.18.66, with the fixed-regulator ACPI fix (7.3 `0106`, 6.18 `post/0059`) and the
      quiet no-sink DisplayPort fix (7.3 `0105`, 6.18 `post/0058`): passed the full board tests on both kernels. The
      DP fix passes the power-only-cable and empty-port cases on both kernels and the re-plug case on 6.18.66: one
      "HPD high but no sink on AUX" line and no error flood.
- [x] HDA boot panic, about 1 boot in 9 on 6.18.66 (a latent bug in every earlier kernel: the firmware's HDA
      "reserved" DMA region at 0xd0700000 is ordinary RAM, and the kernel image sometimes lands on it). The pool now
      comes from CMA (7.3 `0107`, 6.18 `post/0060`): at 0xfe900000 on 7.3.7 and 0xfeb00000 on 6.18.66 on the board.
- [x] Patch and script review (2 high, about 20 medium, about 30 low findings), fixed: both patch sets (7.3
      `0108`-`0134`, 6.18 `post/0061`-`0084`) and the install, build and test scripts. `/dev/aipu` is now
      `root:render 0660`: MobileNetV2, 500 runs as a `render` member, 642 runs/s on 7.3.7 and 583 runs/s on 6.18.66;
      a user outside `render` is refused. `install.sh stage` over an existing install kept the boot-log area and
      wrote its header in place; `grub-script-check` passed; with `/boot/sky1/vmlinuz` renamed away the boot reached
      Armbian (`sky1_failed=1`).
- [x] `tools/reboot-cycle.sh stop` now stops the unit already waiting in that boot (checked on the board).
- [x] Board test of `0a67581` (same kernel inputs as the release commit `2a519d4`): both kernels built with every patch
      applied exactly (7.3: 132 patches; 6.18: 214 Sky1 and `post/` patches); all 12 test suites pass on the board
      and CI is green; 25 of 25 warm reboots at 150 s on each kernel with no panic, Oops or WARN, and NVMe Unsafe
      Shutdowns flat.
- [x] Found in that test and fixed before the release (`0a67581`): `setup.sh` wrote `env.sh` with the user's umask
      (664 under Ubuntu's 0002), so the new permission check stopped the repo install at `stage`.
- [x] Found in the .deb test and fixed before the release (`e06856e`): switching from the kernel-7 package to the
      6.18 package failed in the 6.18 postinst (the new `/boot` check did not handle a missing `/boot/sky1`).
- [ ] Not tested yet: a real DP monitor or a dock (waits until I'm at the board). Suspend/resume now passes on both kernels (2026-12-06,
      below); `rtcwake` wakes the board from deep suspend with no RTC cell fitted, so suspend tests need no hands.
- [x] HDMI audio, heard on the monitor (release 7.3.7, 2026-12-09): both channels play on ALSA `hw:1,3` ("HDMI/DP 4"),
      the device for the connected output (DRM connector DP-5); `hw:1,0` is silent with nothing plugged into its
      port. The monitor drops the first second or so of each new stream (its audio-mode switch, normal for HDMI).
- [x] Deep suspend reset the board on my kernels (2026-12-04, fixed on both tracks 2026-12-06): an Oops in `sky1_pinctrl_suspend()` reading pads that
      have no register under ACPI, then `panic=10`. Fixed by 7.3 `0136` and 6.18 `post/0086` (under ACPI the pads are
      left to the firmware across suspend, as on Armbian). Resume then hung with all PCIe links down; fixed by 7.3
      `0137` and 6.18 `post/0087` (under ACPI PERST# is left alone across system sleep, as the vendor driver does);
      the links still stayed down. Cause found: under ACPI my PCIe driver never had its clocks, so nothing turned them
      back on at resume. Fixed by 7.3 `0138` and 6.18 `post/0088` (resume works on 7.3). A power key that read as
      held (pad without its ACPI pull-up) then made logind power off after each resume; fixed by 7.3 `0139` and 6.18
      `post/0089`. With the hogs the HDA codec is found, and its resume then faulted (SError); fixed by 7.3 `0140` and
      6.18 `post/0090`. **7.3.7 passed (2026-12-06):** 2 deep-suspend cycles with a clean HDA resume, no spurious
      power key, all three PCIe links up, audio playing on the analog and HDMI/DP outputs; a warm reboot was fine.
      **6.18.66 passed (2026-12-06)** the same way: 2 cycles, clean HDA resume, no power key, three PCIe links up,
      audio on both cards, warm reboot fine.
      Released in v2026.12.07 on both tracks.
- [x] Reboot panic on the release 7.3.7 with a USB stick plugged in (2026-12-07): at shutdown the usb-storage port
      reset takes a synchronous external abort in `xhci_portsc_readl`, and `panic=10` resets the board (1 in 4
      reboots on the release with a read loop on the stick). Cause: the Sky1 USB glue shutdown gates the controller
      clocks while the xHCI root hub is still live. Fix (7.3 `0141`, 6.18 `post/0091`) removes the host before the
      clocks go off. **Passed on both kernels (2026-12-07):** 6 of 6 reboots on 7.3.7 and 5 of 5 on 6.18.66, clean.
      Released in v2026.12.08.
- [x] xHCI ready timeouts on resume (about 25 s per resume in v2026.12.07): the controller was taken out of D3 after
      the power-lost check. CIX's Orange Pi fix (7.3 `0142`, 6.18 `post/0092`). **Passed on both kernels
      (2026-12-07):** 2 of 2 deep suspends each with no timeouts (the release had 17 in the same test). Released in v2026.12.08.
- [x] USB host died now and then after a resume (found while testing `0142`): "HC died", -22 from the hub's resume,
      and the next suspend aborted. `xhci_resume()` restored the saved state instead of re-initialising. Fix (7.3
      `0144`, PR #179): the Sky1 platform driver sets power-lost on every system resume. **Passed on 7.3.7
      (2026-12-07):** 11 of 11 deep suspends clean. 6.18 copy in `patches/6.18-untested/`. Released in v2026.12.08.
- [x] NVMe unsafe shutdown on a warm reboot after a resume (v2026.12.07, both kernels): the firmware zeroes the SBSA
      watchdog offset over sleep, so when systemd starts the watchdog at shutdown it fires at once, before the kernel
      shuts the drive down. `sbsa_gwdt` now restores the offset and state at resume (7.3 `0143`; 6.18 is frozen, its
      copy is in `patches/6.18-untested/`). **Passed on 7.3.7 (2026-12-07):** 3 of 3 suspend-and-reboot cycles with
      a full shutdown, Unsafe Shutdowns flat at 622 (the release kernel added 1 in the same test). Released in v2026.12.08.
      Since 2026-12-08 `0143` is the smaller mainline form (it only writes the offset again at resume), the patch
      sent to linux-watchdog on 2026-12-08 (upstream list below); it passed 3 of 3 cycles on 7.3.8 with Unsafe Shutdowns flat at 632.
- [x] Network gap after a resume (v2026.12.07, intermittent, about 2 minutes): a systemd-networkd race on the resume's
      carrier drop (it drops the DHCP leases, an RA arrives, and "Nexthop id does not exist" puts the interface in
      Failed); not r8169, USB or PCIe. `install.sh stage` adds `IgnoreCarrierLoss=15s` for each r8169 port (PR #176).
      **Passed (2026-12-07):** 4 of 4 resumes over 2 boots. Released in v2026.12.08.
- [x] Board test of the release .debs (both track switches, checks and warm reboots on both kernels); published
      2026-12-02 and verified with `verify-release.sh --download v2026.12.02`.

## Kernel 7.3.8; 6.18 frozen at 6.18.66 (2026-12-07, released in v2026.12.08)

- [x] All 142 kernel 7 patches (with `0143` and `0144`) apply exactly on 7.3.8, no patch changed. The stable changes in files my patches
      touch are safe for this board (HISTORY 2026-12-07).
- [x] Cloud cross-build, compile check only.
- [x] 6.18 track frozen at 6.18.66 (2026-12-07). All 222 of its patches would apply exactly on 6.18.67 (checked, not applied).
- [x] Native build on the board and a one-time test boot (2026-12-07, `0cc82d3`): boot checks, 2 deep suspends with the
      `sbsa_gwdt` restore line, a warm reboot after a resume reaching "Restarting system", NVMe Unsafe Shutdowns flat at
      630; earlier run (`c9273f8`): HDMI, cpufreq on all 12 CPUs, a reboot under USB load clean.
- [x] Released in v2026.12.08 (the bump merges just before the release build; `--prebuilt` needs a tarball for the new `KV`).
- [x] v2026.12.08 published 2026-12-08 12:01 UTC, marked latest; tag on `a13a72c`, verified with
      `verify-release.sh` (7 assets, both tracks). The `--prebuilt` default since PR #183.
- [x] Upgrade check (2026-12-09): the board moved to v2026.12.08 (7.3.8-sky1) through the normal package path and
      passed 4 `rtcwake` deep suspends and 4 warm reboots: NVMe Unsafe Shutdowns flat at 633, no xHCI ready timeouts,
      no "HC died", no WARN or Oops. The board runs v2026.12.08 from now on.

## Fixes after v2026.12.08 (2026-12-09 to 2026-12-10, released in v2026.12.11; kernel 7 only)
- [x] 7.3 `0147` (PR #198): the PCIe PHY driver tested an unset return value when the firmware splits the second PHY
      into 3 lanes; it now keeps the firmware's PHY setup. Posted as cixtech/cix-linux-main#112 and
      armbian/build#11791. Armbian edge build with PR 11791 board-tested 2026-12-10: no "Invalid Phy Config", all 6
      PCIe links up, 2 of 2 deep suspends. PR 11791 merged by igorpecovnik on 2026-12-10 18:26 UTC; the CIX one is
      open.
- [x] 7.3 `0148` (PR #198): CIX drivers that logged at info level on every runtime PM step or NPU job now log at debug
      level (the serial console flush had held a kworker for 21 s).
- [x] 7.3 `0149` (PR #199): the rx8900 RTC's 1 Hz update interrupt could abort a suspend (1 in 30 on v2026.12.08); it
      is now turned off before the wake-up is armed. **90 of 90** `rtcwake` deep suspends with no abort on 7.3.8.
      Posted 2026-12-09 as cixtech/cix-linux-main#114 (open) and armbian/build#11793 (merged 2026-12-12 21:03 UTC
      by igorpecovnik). Armbian edge build with
      PR 11793 board-tested 2026-12-10: 30 of 30 deep suspends, 0 aborts, NVMe Unsafe Shutdowns flat (633).
- [x] Boot preflight (PR #197): an empty journal search no longer hides the kernels known to boot.
- [x] Suspend soak on release 7.3.8 (v2026.12.08), 2026-12-10 11:42 to 17:54 UTC: **200 of 200** `rtcwake` deep
      suspends (two runs, 33 and 167 cycles), every resume clean: no stuck tasks, no error lines, NVMe Unsafe
      Shutdowns flat at 633, CPU 43 C, SSD 33-34 C.
- [x] Display after resume (found 2026-12-10, release 7.3.8): HDMI lost hot-plug detect at the first deep suspend,
      so the monitor stayed dark after the resume. Fixed on main by 7.3 `0150`-`0154` (PR 212; `0154` restores the
      pinctrl hogs and the PS185 bridge pad at resume). Board-passed 2026-12-10 by HPD and stream readings: 8 of 8
      resumes with HPD back at +1 s and the link trained and stream on by +3 s. Confirmed by eye at 19:46 UTC: the
      monitor shows the text console after the resumes on the test kernel. Released in v2026.12.11 (below). Upstream:
      the Armbian edge port (`cix-7.3` 4036-4039) passed its board test at 20:09 UTC, judged from the board's
      readings: without it one suspend lost the picture; with it the picture was back about 1 s after waking, 5 of 5
      resumes, no errors. Posted 2026-12-10 about 20:27 UTC as cixtech/cix-linux-main PR 115 (4042-4045) and
      armbian/build PR 11810 (4036-4039); PR 11810 merged 2026-12-12 20:51 UTC by igorpecovnik, PR 115 open.
- [x] Released in v2026.12.11 (7.3.8 with `0147`-`0154`; 6.18.66 unchanged), published 2026-12-11 00:23 UTC,
      marked latest; tag on `8a7f5ce`, SHA256SUMS `37b659a...`, verified with `scripts/verify-release.sh --download`.
      Release board test of 7.3.8 (2026-12-10): checks all good, 10 of 10 deep suspends with the ACPI pads restored and
      HDMI back by its registers, 3 warm reboots clean, NVMe Unsafe Shutdowns flat at 634. 6.18.66 is carried, not
      board-tested for this release (only a short check).

## Fixes after v2026.12.11 (2026-12-11 to 2026-12-12, on main, for the next release)
- [x] 7.3 `0155`-`0160` from a log and clang review of v2026.12.11: no kernel addresses in the `pci-sky1` log
      (`0155`), no spurious AER warnings at resume (`0156`), no NULL pointer oops in the linlon-dp plane check
      (`0157`), no unset values on three `pci-sky1` error paths (`0158`) or for an unsupported ASoC sample rate
      (`0159`), and no RTC update interrupt during a suspend (`0160`, completes `0149`). Board soak 2026-12-11:
      **200 of 200** `rtcwake` deep suspends, no aborts, HDMI good at all 20 checks, NVMe Unsafe Shutdowns flat at
      634. 6.18 ports in `patches/6.18-untested/`. Not yet in a release. Upstream: `0160` added to
      cixtech/cix-linux-main PR 114 as `patches-7.3/4046`; `0157` posted as Sky1-Linux/linux-sky1 PR 51
      (`patches-next` 0047); `0160` for Armbian posted as armbian/build PR 11824
      (Armbian edge board test: 150 of 150 deep suspends clean).
- [x] 7.3 `0161` (GPU devfreq reports the OPP in use under SCMI perf, not the 900 MHz core clock rate) and `0162`
      (no DP link check or retrain between stream off and core off), merged (PR 225): board test 2026-12-11: GPU
      clock 72 MHz idle, 1000 MHz under load (was 900 MHz always), 20 of 20 deep suspends, no DP link error. 6.18
      ports in `patches/6.18-untested/`. Not yet in a release.
- [x] 7.3 `0171`-`0174` from a review of the other CIX drivers (USB3 PHY ref clock check, PDC probe calling init
      code, watchdog restart enable-bit test, Type-C role change clock lookups), merged (PR 224): clang W=1 with no
      new warnings; board test 2026-12-11: 10 of 10 deep suspends, USB and HDMI the same as at boot after each. 6.18
      ports in `patches/6.18-untested/`. Not yet in a release. `0172` corrected (PR 242): it now takes the PDC error
      code before freeing the memory that holds it; board test 10 of 10 deep suspends.
- [x] 7.3 `0175` (RX8900: the suspend clears only the update flag, so an alarm flag set at that moment is kept;
      found in review of Armbian PR 11824), merged (PR 234): board test 2026-12-11: 100 of 100 deep suspends, alarm
      on time before and after. 6.18 port in `patches/6.18-untested/`. Not yet in a release. Pushed on 2026-12-12 to
      cixtech/cix-linux-main PR 114 and armbian/build PR 11824.
- [x] 7.3 `0181` (RX8900: a suspend with the wake alarm already due hands the alarm to the RTC core and fails with
      -EBUSY instead of sleeping through it; found in review of Armbian PR 11837), merged (PR 256): board test
      2026-12-12: 15 of 15 `rtcwake` suspends; the due-alarm branch itself was not reached in 8 timing tests. 6.18 port
      in `patches/6.18-untested/`. Not yet in a release. Pushed on 2026-12-13 to armbian/build PR 11824 (4047) and
      PR 11837 (2018) and cixtech/cix-linux-main PR 114 (4053); both Armbian PRs merged 2026-12-13 about 12:00 UTC.
- [x] 7.3 `0176`-`0180` (USB controller waits for its wrapper and PHY under ACPI, DSP remoteproc remove order, HDA
      stop after a failed probe, PWM state restored at resume, display pixel clock put twice at teardown): clang W=1
      with no new warnings; board test 2026-12-12: USB, PWM, HDA as expected, 10 of 10 deep suspends. Not yet in a
      release.
- [x] 7.3 `0182` (backport of mainline `e78236a3cada`: the Cadence GPIO driver takes its chip lock irqsave, so
      lockdep no longer reports an inconsistent lock state at boot and turns itself off): board test 2026-12-14,
      the report at 11.4 s without it, 3 of 3 clean boots with it. 7.3 `0184` (display: the DPU is runtime-resumed
      before the commit's fence signalling section, so lockdep no longer reports a lock cycle at the first modeset):
      board test 2026-12-14, lockdep still on after 120 s and after a deep suspend, console on the display. clang
      W=1 with no new warnings. 6.18 ports in `patches/6.18-untested/`. Not yet in a release.
- [x] 7.3 `0186` (RX8900 RTC: the 1 Hz update interrupt is on only in the alarm minute, not for the whole wait for
      an alarm, so a pending wake alarm no longer costs about 2 interrupts and an I2C alarm rewrite a second): clang
      W=1 clean; board test 2026-12-15: 10 interrupts during a 330 s alarm wait (about 660 before), alarms on
      time, `hwclock` tick OK, 40 of 40 deep suspends. 6.18 port in `patches/6.18-untested/`. Not yet in a release.
      Armbian copy: armbian/build PR 12063, with the review follow-up, merged 2026-12-24 21:04 UTC (HISTORY.md).
- [x] `install.sh` (PR 243): the kernel, initrd, DTB and `.config` are staged together, so a failed step leaves the
      old set whole; a package upgrade makes Armbian the default until the new kernel is staged; an unnamed track is
      refused; `default` clears the stale test-entry marker. Board-tested. Not yet in a release.
- [x] Repo review fixes (PRs 235-240): patch headers and sign-offs, stricter build-script checks, CI shellcheck and
      actionlint, install commands that run as written, first person in STATUS and HISTORY, stale pages brought up
      to 7.3.8.

## Install path for a first-time user (2026-12-02, on main)
- [x] INSTALL rewritten as a newcomer walkthrough (PR #132): `setup.sh --prebuilt` first, two ways to get Armbian onto
      the SSD (an M.2-to-USB adapter, or a USB stick and `dd`), the step that stops GRUB writing UEFI variables right
      after the Armbian install, prerequisites, and a "Reboot and check" step. README quick start and docs/packages.md
      follow.
- [x] `setup.sh --prebuilt` asks only for what it needs (PR #131): checks github.com instead of kernel.org, needs
      3 GB free instead of 20, installs no build tools (`setup.sh npu` installs its own), names the Mali firmware
      package when it is missing, explains how to make a normal user when run as root, and warns on firmware other
      than 20261118. Tests: `tests/test-setup.sh`.
- [x] Board check on Armbian 26.04 (2026-12-03): `KERNEL_TRACK=7 scripts/setup.sh --prebuilt packages` passed,
      but that board already had every package, so it proves no missing-package path.
- [ ] Same check on a freshly flashed Armbian image, to confirm the shorter package list is enough from scratch.

## Kernel hardening (accepted 2026-12-03, released in v2026.12.07)
A small hardening set (slab free-list hardening and randomisation, page allocator shuffle, zeroing on allocation,
hardened user copies, list checks, Yama, no `TIOCSTI`) on both tracks. The first bar (3% overall) was replaced on
2026-12-03 by accepting a cost of about 3.5% with a documented way back. Details: [docs/HARDENING.md](docs/HARDENING.md).
- [x] Kernel 7 (7.3.7), 3 base and 3 hard sessions: **+2.8% overall** (about +1.9% without the noisy NPU number);
      loopback TCP +6.6% is the only test over 5%; NPU-only sessions show no NPU cost. With `init_on_alloc=0`: +1.7%.
- [x] 6.18.66, one base and one hard session: **+2.5% overall**; loopback TCP +6.3% the only test over 5%.
- [x] Way back: `HARDENING=speed` in `/etc/sky1-hardening.conf`, then `install.sh default`, boots with zeroing on
      allocation, user-copy checks and page shuffling switched off.
- [x] Merged (PR #151). Hardened 6.18.66 built from main booted on the board (2026-12-04): all 8 options in effect,
      NPU 567 runs/s, vkmark 3591, all 3 devfreq devices up, peak 50 C, only the usual ACPI/TPM boot messages.
- [x] Released in v2026.12.07 on both tracks, with the deep-suspend fixes, the SCMI clock fix (7.3 `0135`, 6.18
      `post/0085`), the test-kernel slot and the boot and build checklists. (`HARDENING=speed` itself is not measured.)

## Full-load crash (open, since 2026-11-24)
Details: [bench/CRASH-ANALYSIS.md](bench/CRASH-ANALYSIS.md). Every test run follows
[bench/TEST-PROCESS.md](bench/TEST-PROCESS.md).
- [x] Reproducer (`bench/crash-repro.sh`): a module rebuild of a large kernel tree on all 12 cores corrupts memory
      within minutes. It fails the same way on both my kernels and on Armbian's stock kernel.
- [x] Ruled out: power supply, memory rate (5500 MT/s fails too), heat, the HDA driver, deep idle states and the
      missing A720/A520 errata workarounds. `stress-ng --verify` and memtester pass.
- [x] Narrowed to the big A720 pairs (cpu0-1 at 2.6 GHz, cpu10-11 at 2.5 GHz): capped at 2.2 or 2.4 GHz, 0 of 5
      runs failed; at full speed, 4 of 5. Points at voltage margin on the big-core rail.
- [x] Weak pair found: cpu10-11 (policy10, rated 2.5 GHz); cpu0-1 is clean at 2.6 GHz. Edge 2.40-2.45 GHz.
- [x] Workaround documented (README, INSTALL, release notes, 2026-11-28): cap only `cpu{10,11}` at 2.4 GHz under
      such load (0 of 20 on 7.3.5 and 1 of 20 on 6.18.64 with everything else at full speed; 64 of 65 runs at that
      cap clean, the failure a build-tool crash). The 2.2 GHz cap on all four big cores is the zero-failure option.
- [x] Reported to CIX ([cixtech/bios#7](https://github.com/cixtech/bios/issues/7)).
- Separate firmware defect: "Restore AC Power Loss = Power On" has no effect, so the board stays off after a power
  cut. Reported as [cixtech/bios#9](https://github.com/cixtech/bios/issues/9) (2026-11-29); see
  `bench/RTC-AND-POWER-LOSS.md`.
- [x] Firmware `opi6_bios_image_20261118` (2026-11-28/29): 28 of 28 uncapped reproducer runs clean (23 on 7.3.5,
      5 on 6.18.64), CPU at most 66 C, SSD at most 84 C (SSD fan at 5 V then; now 7.5 V). Appears to fix the fault.
      README and INSTALL now recommend 20261118 and keep the caps as the fallback for 20261019.
- [x] ~~A-B-A firmware swap (20261019, then 20261118 again)~~ **Dropped for good (2026-12-02):** no firmware
      rollback or swap will be done. The flash chip is soldered to the board and a programmer clip does not fit its
      leads, so a bad flash could not be recovered. 20261118 stays; the caps remain the fallback for boards on 20261019.
- [x] ~~Reproduced on another CIX P1 board~~ **Withdrawn 2026-12-01:** a Radxa Orion O6N owner on cixtech/bios#7
      saw resets with an int8 `llama-bench` on the A720 cores at 2.3 GHz and above, but they turned out to be his power
      supply (one 30 W port of a multi-port USB-C charger through a 12 V trigger cable). On Radxa's 12 V adapter the
      O6N runs that load uncapped with no resets (30 runs, 51.6 t/s; 9+ hours up). My board failed on 100 W and 65 W
      adapters and showed Oopses, so mine is a different problem. The rail-table comparison (Radxa 1.3.3 = my
      20261019) still holds.
- [x] Firmware diff 20261019 -> 20261118: CPU rail table, OPP tables, BL2/BL31/OP-TEE/ACPI unchanged; the PM firmware
      gained a voltage-regulator retry, and a 32/28 W, 90 C power/thermal limiter was enabled
      (`bench/FIRMWARE-20261118-DIFF.md`). Open question: real fix (VR retry) or throttling (limiter).
- [x] Delivered clocks under load on 20261118: 98-100% of max on every cluster (CPPC counters), so the limiter is
      not throttling. (A 2026-11-29 note that the VR retry could not be the fix, because Radxa 1.3.3 has it and the
      O6N still reset, is withdrawn: the O6N resets were its power supply.) The limiter appears disabled in Radxa 1.3.3
      (its PMCF at 0x404000, layout about 0x24 earlier than mine; the slot matching my enable mask is `ff ff ff ff`).
- [x] What in 20261118 fixes the fault: not the rail table; the VR retry and the limiter are both still candidates.
      Not pursued further on this board: the A-B-A run that would separate them is dropped (above). Left to CIX on
      cixtech/bios#7.
- [x] That `llama-bench` load on 20261118, uncapped, 7.3.5: 3 of 3 clean over about 17 minutes, pp512 47.2-47.3
      t/s, CPU peak 64 °C (`bench/FIRMWARE-20261118-DIFF.md`).
- [x] Crash-hunt campaign on 20261118, release 7.3.7 kernel, uncapped (2026-12-03): 0 crashes in 11.7 hours. Crash
      reproducer 20 of 20; everything at once (reproducer, GPU, memory test and NPU, governor pinned) 12 of 12;
      overnight soak 15 of 15 rounds (a full kernel build plus memory stress each), 0 memory errors. Every core held
      its rated clock (cpu10-11 at 2.5 GHz), no throttle or cap events, the 32/28 W limiter never engaged. Peaks 70 C
      CPU, 37 W at the wall. These sets are the "before" baseline for an A/B of re-pasting the SoC.
- [x] SoC re-paste A/B (2026-12-03, same kernel, loads, cooling and 21 °C room; `bench/REPASTE-AB.md`): the factory
      paste cools best. A thin Kryonaut layer spiked to 81 °C in 8 s; a larger Kryonaut blob ran 6.3 °C hotter on
      the reproducer (mean peak 67.0 vs 60.7 °C) and 8.7 °C hotter on everything at once (76.4 vs 67.7 °C). All runs
      still passed (20/20, 12/12, 0 memory errors), no throttling. The cooler's fixed screw pillars set the gap.
- [x] Third paste, Arctic MX-7 as a centre blob plus a ring around the edge (2026-12-08): all 32 runs passed, no
      throttling; mean peaks 61.0 °C (Set A) and 69.5 °C (Set B) against the factory paste's 60.7 and 67.7, and
      Kryonaut's 67.0 and 76.4. With the fixed-pillar mount, full coverage and a thick layer matter more than the paste.
- [x] ~~The same load on 20261019 as a control~~ Dropped with the A-B-A swap (2026-12-02).

## NVMe probe timeout after a warm reboot (fixed 2026-12-01, released in v2026.12.01)
- [x] Seen on 7.3.5 (v2026.11.29 kernel): 3 of about 60 warm reboots, `I/O QID 0 timeout, disable controller`, NVMe
      probe error -4. The boot fallback recovered to Armbian's kernel, which found the SSD.
- [x] Symptom: the Kingston NV3 never completes the Set Features (Host Memory Buffer) command sent right after
      `allocated 64 MiB host memory buffer`; the 60 s admin timeout fires with CSTS=0x1 and the probe fails. The
      completion queue was polled, so it is not a lost interrupt. Every failure followed a 17-19 s slow start
      (enable to ready), which about 2% of boots show on both 6.18.64 and 7.3.5.
- [x] Root cause (confirmed 2026-11-29): the firmware boots from the drive and leaves its controller enabled; the
      sky1 PCIe probe asserts PERST# and resets the controller and PHY without an NVMe shutdown first. Every sky1
      boot adds 1 to the drive's SMART Unsafe Shutdowns (Armbian kernel boots add 0; total 446 on this drive). The
      kernel's own reboot path already shuts the drive down cleanly.
- [x] First fix attempt (PR #71, both tracks; superseded by the scan-time hand-off below): the sky1 probe takes PERST# as the firmware left it and, if the link is up with
      an enabled NVMe controller behind it, requests a normal shutdown (CC.SHN) before resetting, with an initramfs
      rebind retry (FLR and HMB off on the second try, `rootdelay=180`) as a second line of defence. The first
      version panicked 7.3.5 with an SError at probe. Version 2 (renumbered 7.3 `0097`-`0099`, 6.18
      `post/0050`-`0052`) boots fine but doesn't help yet: by the time the driver probes, the NVMe port's link
      (pcie.2) is already down (LTSSM 0, DETECT_QUIET, PERST# released) while the NIC ports (pcie.3, pcie.4) stay
      in L0. So something earlier in my boot drops the drive's link, and the hand-off has nothing to shut down.
      Unsafe Shutdowns still goes up by 1 per sky1 boot. An instrumented build shows pcie.2 (the NVMe x4 port) is
      already at LTSSM 0 (DETECT_QUIET) when `sky1_pcie_probe` starts, with no probe deferral. A read-only link poll (7.3 `0101`, 6.18
      `post/0054`) then showed the firmware hands over a live link: pcie.2 is in L0 at the ACPI scan (0.156 s) and
      stays up until about 4 ms after `cix-pcie-phy` binds `CIXH2023:00` (5.163 s on that boot), when it drops to
      LTSSM 11 (RECOVERY_RCVRLOCK). The PHY probe itself writes no PHY register, so the prime suspect is what the
      driver core does around that bind: a power domain or ACPI power resource, clocks, or a reset. The firmware
      hand-over is ruled out.
- [x] Final approach (PR #71, merged as `421df9f`): do the NVMe hand-off at ACPI scan time (7.3 `0102`, 6.18 `post/0055`),
      while the firmware's link is still in L0. On the board it works: the firmware's controller shuts down in
      20-48 ms at about 0.22 s, and NVMe enable to HMB drops from about 0.4-0.5 s to 8 ms. (The firmware's BAR0 is
      at 0x60000000, inside the root complex's plain 1 MB `_CRS` range.) One boot hit an intermittent synchronous
      external abort in the older probe-time hand-off on pcie.4 (a NIC port); that path is being removed. The probe-time
      path crashed 2 of about 5 boots on build `666b7f9` (an external abort and an SError 0xbe000011) and was
      removed (`215ffb1`). Unsafe Shutdowns stayed flat even on those boots, because the scan-time hand-off had
      already shut the drive down.
- [x] Confirmed on 7.3.5 (`215ffb1`): one-shot boot clean (24 ms shutdown, no abort); 5 warm reboots with Unsafe
      Shutdowns flat at 458; A/B with `sky1_pcie_nvme_handoff=0` went 458 -> 459, and flat again with it back on.
      Shutdown times 20-288 ms.
- [x] 6.18.64: default boot clean (Unsafe Shutdowns flat at 461) and the forced retry passed. The forced retry had
      first waited the full `rootdelay=180`, because Ubuntu's wait-for-root runs before `local-block`; fixed in
      `b0cdda8` with a background watcher started from `local-top`.
- [x] 50-reboot cycles; then merge PR #71. **Final gate passed 2026-12-01 at `82606a1`** on both kernels: clean
      default boot, forced retry recovered in about 1 s, 50 of 50 warm reboots each with no `CMD_SYNC` timeout, UAF,
      Oops or fallback, and Unsafe Shutdowns flat over each run (597, later 599). PR #71 merged to main as `421df9f`; released in v2026.12.01.
      The link-poll and link-trace diagnostics can be dropped later. Earlier runs: The 6.18.64 run found a use-after-free
      in the diagnostic link-poll kthread (a panic about 1 boot in 25; the fallback at reboot 19). Fixed in
      `382ae75` (7.3 `0103`, 6.18 `post/0056`); the full gate was re-run on both tracks and passed (above).
- [x] New, rare (6.18.64, reboot 6 of 50): an SMMU wedge (fixed by `quiesce=3`; 135 of 135 clean on 6.18.64). `CMD_SYNC` timeouts from 1.56 s while setting up the
      stream table entry for 0000:60:00.0 (the Ethernet slot); the NVMe probe failed as a consequence and the boot
      fell back to Armbian. Update 2026-11-30: **specific to PR #71 on 6.18.64**: 3 stalls in about 85 PR #71 boots on 6.18.64,
      against 0 in 118 earlier 6.18.64 boots and 0 in 190 7.3.5 boots (so the earlier "pre-existing" guess was
      wrong). The command-queue dump shows the SMMU waiting on the `CMD_SYNC` right after `CFGI_CD` for the first PCI
      device (the NIC, SID 0x3000), with MSI-poll completion and no error flagged. Next: a 70-boot cycle with PR
      #71's early-boot switches off, then one with `arm_smmu_v3.disable_msipolling=1`. Update 2026-12-01: **cause
      narrowed to the hand-off, fix found**: 0 stalls in 45 boots with the hand-off off, 8 in about 280 with it on;
      turning off ATS or the PERST# change made no difference. Fully quiescing the SSD after the hand-off
      (`quiesce=3`) ran 85 of 85 reboots clean on 6.18.64; Unsafe Shutdowns rose by 1 over the run, not tied to any
      boot. PR #71 branch at `82606a1`. The final gate passed on both kernels (above); 6.18.64 with
      the quiesce now stands at 135 of 135 clean. Separate link-stability question (the hand-off no longer depends on it):
      binding the PHY lets the NIC ports' drivers probe, and their bring-up asserts PERST#, pulses the controller
      reset and resets and restarts the PHY. Leading suspect: a reset or power bit the SSD's port shares with the
      NIC ports. Diagnostic build #12: right after the PHY probes, reset lines 51-60
      (reset controller register 0x408, bits 0-9) are asserted in pairs, and pcie.2 leaves L0 2.5 ms later. They are
      USB PHY resets, not PCIe: ids 51-58 belong to `cix-usbdp` (`CIXH2033`), which resets PHY0-3 at probe, and
      ids 59-60 to `cix-usb3` (`CIXH2034`), at the end of its probe. Working theory: a reference clock or PLL shared
      with the NVMe port's PHY. Blacklist A/B (step 1g): either USB PHY driver alone triggers the drop,
      about 2.3 ms after it asserts its resets in the reset controller's register 0x408 (51-58 for usbdp, 59-60 for
      the usb3 PHY). Likely a side effect of the shared reset register. The scan-time hand-off keeps the SSD safe
      either way (Unsafe Shutdowns flat). Unsafe Shutdowns
      stays flat (459) throughout, thanks to the scan-time hand-off.

## Boot fallback after a quick reboot (fixed 2026-11-29, released in v2026.12.01)
- [x] Cause 1: `grub-editenv` writes a new grubenv and renames it over the old one. With ext4 `commit=120`, the
      rename can sit in the journal for up to 2 minutes, and GRUB (no journal replay) still reads the old block with
      `sky1_pending=1`, so it treats the confirmed boot as failed. Seen on 6.18.64 in the v2026.11.29 test (confirm
      at boot + 17 s, reboot about 90 s later) and on 7.3.5 on 2026-11-24.
- [x] Cause 2: Ubuntu's `grub-initrd-fallback.service` and `grub-common.service` also run `grub-editenv`, with no
      lock, at the same moment as the boot confirm. Failing boot: grub-initrd-fallback started 11:35:39.588,
      confirm started .666, confirm check failed .828, grub-initrd-fallback finished .834 (UTC).
- [x] Fix merged in PR #68 (`sky1-grubenv`: in-place block writes, fsync, direct read-back and a journal
      checkpoint; confirm ordered after those services and retried): 6.18.64 5/5 at 30, 60 and 150 s uptime and 2/2
      `reboot -f`; 7.3.5 10/10 at 20 s uptime.
- [x] Released in v2026.12.01 (v2026.11.29 does not have it).

## Firmware flash and other firmware images (2026-11-29)
- [x] The firmware is one copy in a 1.8 V W25Q64JW-family SPI NOR (208 mil SOIC-8, `JSPI1` on schematic page 31,
      top side above the SoC, in line with HDMI). No recovery mode: a bad flash needs an external programmer
      (CH341A plus a 1.8 V adapter). Procedure: `bench/SPI-FLASH-RECOVERY.md` (not yet tried).
- [x] Read-only baseline on 20261118 recorded before any test of other images (ACPI table list, TPM state above).
- [x] ~~Test of a community Orange Pi 6 firmware build from HeyMeco (Armbian's CIX maintainer)~~ **Dropped for good
      (2026-12-02):** no unofficial or older firmware will be flashed. The chip is soldered, a clip does not fit, and
      desoldering it is not an option, so there is no recovery path. (That image carries the old 20261019 PM
      firmware, without the VR retry string; `bench/FIRMWARE-20261118-DIFF.md`.) `bench/SPI-FLASH-RECOVERY.md` stays
      as reference only.

## Upstream submissions (state on 2026-12-11)
- [x] armbian/build#11597 (merged 2026-12-05 18:33 UTC by igorpecovnik): "cix-p1: bring CIX 6.18 fixes to current, fix DP detect with no sink"; the 21
      CIX patches this repo carries on 6.18.64, plus the DisplayPort no-sink fix, for Armbian's 6.18 `current`.
      Its review found bugs in the CIX rx8900 RTC, cpuinfo model-name and DP-HDMI bridge code that my copies share;
      fixed on main for both tracks (PR #78: 6.18 `post/0047`-`0049`, 7.3 `0094`-`0096`), build-tested, no board
      test yet. Pushing the same fixes to the Armbian PR waits on me. Also found: Armbian's patch splitter reads a
      body line starting with "From " as an mbox separator, which breaks `cix-6.18/0047-drm-cix-fix-hdmi-str.patch`;
      Fixed: the 0047 patch (its commit body had a line starting with "From ") was reworded and pushed to the PR,
      with a comment explaining it. Review state (2026-12-04): all 21 CodeRabbit review threads answered and
      resolved; the WIP label is off, the PR shows only "Needs review", and igorpecovnik was asked for a review.
      Merged the next day, so Armbian's 6.18 `current` for `cix-p1` now carries the CIX fixes and the DP no-sink fix.
      Board test of that merged kernel (`6.18.66-current-cix-p1`, 2026-12-07): deep-suspend resume hangs, even with
      the system on NVMe. The firmware resume is fine, then the kernel stalls (RCU stall on CPUs 2 and 5) and hangs.
      It lacks my PCIe clock, pin hog and HDA resume fixes (7.3 `0138`-`0140`, 6.18 `post/0088`-`0090`); the fix is
      posted as armbian/build#11761 (below). **Closed (2026-12-08):** Armbian main `466ecc2` `current` (6.18.67, with
      #11597, #11761 and #11758), system on NVMe: 2 of 2 deep suspends passed with PCIe, USB and the network back,
      and a warm reboot under USB load was clean.
- [x] Armbian `current` lacks the watchdog resume fix (7.3 `0143`), found in the same test: the warm reboot after a
      resume was reset by `sbsa_gwdt` before the NVMe shutdown (Unsafe Shutdowns 631 to 632). Posted 2026-12-08 as
      armbian/build#11775 (`cix-6.18/2015`, `cix-7.3/4033`), merged 2026-12-08 15:50 UTC: board-tested on `current`
      and edge, Unsafe Shutdowns flat.
- [x] armbian/build#11776 (2026-12-08): the USB resume re-init (7.3 `0144`) for edge as `cix-7.3/4032`, merged
      2026-12-08 15:49 UTC; board-tested, 0 "HC died" in 7 resumes.
- [x] armbian/build#11761 (opened 2026-12-07, merged 2026-12-08 06:30 UTC by igorpecovnik; all 40 CodeRabbit
      threads answered and resolved first): deep suspend for Armbian `current` (`cix-6.18`). Brings the Sky1 PCIe
      driver, the ACPI pinctrl with the UART name fix (4026), CIX's 0070/0072 resume fixes and 4030 (HDA resume).
      Board-tested on `6.18.67-current-cix-p1`: run 2 passed 2 of 2 deep suspends; run 1 stopped at the UART naming
      stall, before 4026 was added. Later the same day the HDA DMA-pool fix was added as `cix-6.18/2014` (below) and
      re-tested: 7 boots, 6 reboots and 2 deep suspends clean.
- [x] Armbian HDA probe oops (found 2026-12-07 while testing #11758 in the Armbian build framework): intermittent;
      the `cix-ipbloq` HDA DMA pool sat on firmware-reserved (RSVL) RAM, and KASLR could place the kernel over it.
      My kernels already fix it (7.3 `0107`, 6.18 `post/0060`, since v2026.12.02). For Armbian: `current` in #11761
      as `cix-6.18/2014` (merged 2026-12-08); edge in armbian/build#11764 (`cix-7.3/4031`, merged 2026-12-08).
      Both Armbian kernels now carry it.
- [x] Board test of the #11597 build (`6.18.65-current-cix-p1`) on firmware 20261118: **the kernel is not at
      fault.** It locked up at about 49 s (hard LOCKUP on cpu 0 just after userspace starts) only because my test GRUB entry
      inherited the generic image's `/etc/default/grub`, which lacks `clk_ignore_unused` (the generic
      6.18.45-current-arm64 kernel doesn't need it). Confirmed 2026-11-29 22:45 UTC: with Armbian's full cix-p1
      command line, 6.18.65 boots to login. The test kernel has since been removed from the board. Armbian's
      `cix-p1.conf` already passes `clk_ignore_unused` (with `efi=noruntime nowatchdog` and others). Without it,
      `clk_disable_unused` gates the SCMI clocks, which have no ACPI consumers, including the live DDR, CI-700, DSU
      and CPU PLL clocks. That fragility is real on both tracks; a cleaner fix (mark ACPI SCMI clocks
      `CLK_IGNORE_UNUSED`; cix-6.18 `2011`, cix-7.3 `4021`) is in my kernels (7.3 `0135`, 6.18 `post/0085`, PR #138):
      both boot fully without `clk_ignore_unused` (2026-12-03), where they hung at about 4.6 s before. Also seen:
      installing it made `update-grub` put 6.18.65 at GRUB entry 0, the sky1 fallback slot. Side effect to know when testing Armbian kernels:
      `update-grub` put 6.18.65 at GRUB entry 0, which is the slot the sky1 boot falls back to, so a failed sky1 boot
      would land on the hanging kernel.
- [x] armbian/build#11552 (merged): the AER storm guard and the scheduler stop-gap for Armbian's `cix-7.3` set.
      Each one is to be dropped from Armbian once it is upstream.
- [ ] cixtech/cix-linux-main#103 (AER storm guard) and #105 (scheduler stop-gap): open; #103 at v2 since 2026-12-02.
      #104 (7.3.6 fixed-regulator fix): closed.
- [ ] NVMe warm-reboot fix (shut the firmware's NVMe down at the ACPI scan, then quiesce), posted 2026-12-01:
      armbian/build#11628 approved by igorpecovnik and merged into Armbian main the same day;
      cixtech/cix-linux-main#106 and Sky1-Linux/linux-sky1#49 open, both at v2 since 2026-12-02. CIX (2026-12-14):
      PR 106 will not merge as is, CIX wants a more generic approach; I replied proposing to keep the firmware's
      live link in the kernel, with a firmware-side fix as the second option.
      armbian/build#11652 (merged 2026-12-03 04:45 UTC, approved by igorpecovnik, merged by EvilOlaf): updates the
      `cix-7.3` (edge) copies of 4016 (AER) and 4022 (NVMe) to v2, so Armbian edge now carries both v2 fixes.
- [x] armbian/build#11673 (merged 2026-12-04 11:11 UTC by igorpecovnik): Armbian GPU coherency fix (`cix-p1`
      patches 4024/4025). The firmware DSDT marks the GPU coherent (`_CCA` = 1); 4024 overrides it to non-coherent,
      as my kernels do. Verified 2026-12-03 on Armbian `cix-p1` current 6.18.66: the override applies, panthor binds,
      vkmark 3687, and glmark2 `--validate` gives the same per-scene results as my 7.3.7 kernel. The GPU checks also
      pass on edge 7.3.7.
- [x] Armbian `cix-p1` edge 7.3.7 stalled at 1.44 s on my board (2026-12-03): `ARMH0011:00`, `:01` and `:03`
      register, but `ARMH0011:02` (the debug UART at 0x040d0000, which is also the earlycon) never does, and the
      boot goes no further. Cause: `ARMH0011:02` probes late (most likely Armbian's 4005 ACPI pinctrl defer), so
      `:03` takes the name `ttyAMA2` that the command line's console points to, and `pl011_console_write` spins.
      Fix: `cix-7.3/4026`, armbian/build#11672 (merged 2026-12-04 11:11 UTC by igorpecovnik); board-tested, the
      edge kernel boots.
- [x] armbian/build#11681 (opened 2026-12-04, merged by HeyMeco the same day at 13:57 UTC): "cix-p1: edge: keep the Sky1 panthor changes to Sky1, fix the build
      without ACPI" (`cix-7.3` 4027-4029). Board-tested on edge 7.3.7: vkmark 3725 (3758 before), glmark2
      `--validate` identical. Suspend/resume (2026-12-04): 2 of 2 deep suspends with vkmark running, woken by
      `rtcwake`; no panthor faults or resets; vkmark 3708 and 3650 across the suspends and 3717 after, glmark2
      `--validate` identical; the NIC came back at 1 Gbps, NVMe at 1.1 GB/s, the DP output stayed connected.
      After the merge, the Armbian maintainers (igorpecovnik, EvilOlaf) agreed to leave the 6.18 `current` kernel alone
      until 7.3 is announced as LTS, so further CIX fixes for Armbian go to `cix-7.3` (edge).
- [ ] Mainline Linux: the SCMI sensors series (2 patches and a cover letter; `Fixes: 72804d1631b3`, Cc stable; the
      upstream form of my 7.3 `0047`, SCMI hwmon sensors kept when the firmware rejects the sensor-config call), sent by
      me on 2026-12-08: https://lore.kernel.org/r/20261208-scmi-cfg-v1-0-05705bc92b5b@gmail.com. 1/2
      (`firmware: arm_scmi`) was applied by Guenter Roeck on 2026-12-08 and dropped on 2026-12-09 (it belongs in the
      SCMI firmware tree); v2 of 1/2 (https://lore.kernel.org/r/20261209-scmi-cfg-v2-v2-1-f753098854c3@gmail.com)
      has Cristian Marussi's Reviewed-by and waits for Sudeep Holla. 2/2 (hwmon) was applied by Guenter Roeck on
      2026-12-08 (Cristian Marussi's Reviewed-by on 2026-12-09) and is still queued in hwmon, but has no effect until
      1/2 lands. 2026-12-15: 2/2 was added to the 7.3-stable queue (`queue-7.3`).
- [ ] Mainline Linux: the `sbsa_gwdt` resume fix (write WOR again at resume; my 7.3 `0143`), sent by me on
      2026-12-08 to the watchdog maintainers (Wim Van Sebroeck, Guenter Roeck), linux-watchdog and stable:
      https://lore.kernel.org/r/20261208-sbsa-wor2-v1-1-d286d54fadd6@gmail.com. Applied by Guenter Roeck on
      2026-12-08 (watchdog tree); not yet in a release.
- [x] LKML: the SIS_UTIL idle-scan report. Chen Yu's final fix (scale LLCs with fewer than 32 CPUs as if they had
      32; `Fixes: 61ea17a63719`) carries my Reported-by and Tested-by and reviews from Vincent Guittot and
      Christian Loehle; it removes the regression on the Orange Pi 6 and Radxa O6. K Prateek Nayak (AMD) added a
      Tested-by on 2026-11-30 after a 2x128-core Zen4c server run: neutral or better, negatives within run-to-run noise.
      Li kunyu added a Tested-by on 2026-12-01 from a 384-core Hygon server: mostly good, with some hackbench
      regression there; Chen Yu asked about that system's LLC size. It replaces my stop-gap as 7.3 `0055`
      (https://lore.kernel.org/all/20261130081607.3814336-1-yu.c.chen@intel.com/). Applied to tip `sched/urgent` as
      `c8d7d8951baa` ("sched/fair: Expand SIS_UTIL scan depth for small LLC system", 2026-12-07); not yet in Linus's
      tree. 6.18
      doesn't need it (no SIS_UTIL limit in `select_idle_capacity()` there). Armbian `cix-7.3` and
      cixtech/cix-linux-main#105 still carry the stop-gap (4017). `0055` stays until a stable kernel that contains
      the fix is out and track 7 is built on it; queued for 7.3-stable on 2026-12-15 (AUTOSEL), expected in 7.3.10.
- [x] LKML: Usama Arif's RFC "sched/fair: Use the idle hint to bypass SIS_UTIL on !SMT asym systems", tested on the
      board on 7.3.8 (2026-12-10, A/B over about 7.7 h): no regression and no gain (build sets -0.2%, within noise;
      llama-bench within ±1%), no stability issues. Tested-by sent to LKML on 2026-12-10. Details:
      [bench/SCHED-IDLE-HINT-RFC.md](bench/SCHED-IDLE-HINT-RFC.md).
- [x] LKML: Andrea Righi's patch "sched/fair: Ignore marginal capacity gaps in asym idle selection", backported to
      7.3.8 (two hunks fixed by hand; the change itself is the same) and tested on the board (2026-12-20). This board's
      two 984 cores sit within the capacity margin of the two 1024 ones, the case the patch is about. Four heavy
      periodic tasks (stress-ng, 85% load) moved between the 1024 and 984 cores about 2,700 times per 50 s without it
      and about 88 times with it; hackbench within noise; nothing new in dmesg. Tested-by reply drafted.
- [ ] USB shutdown fix (the reboot panic with a USB stick: remove the xHCI host before its clocks go off; 7.3
      `0141`, 6.18 `post/0091`), posted 2026-12-07: armbian/build#11758 merged 2026-12-08 11:26 UTC by
      igorpecovnik (`cix-7.3/4030`, `cix-6.18/2012`; CIX's xHCI resume fix `cix-6.18/0072` went in with #11761);
      cixtech/cix-linux-main#109 open. #11758 board results: edge 4 of 4 reboots and 2 of 2
      deep suspends, `current` 6 of 6 and 2 of 2.
- [ ] PCIe PHY unset return fix (7.3 `0147`), posted 2026-12-09: cixtech/cix-linux-main#112 (open) and
      armbian/build#11791 (merged 2026-12-10 18:26 UTC by igorpecovnik). Board-tested on an Armbian edge build
      (2026-12-10): no "Invalid Phy Config", 6 PCIe links, 2 of 2 deep suspends.
- [ ] Display after resume (7.3 `0150`-`0153`; `0154` is mine only, since CIX's ACPI pinctrl already re-applies the
      bridge's pad), posted 2026-12-10 about 20:27 UTC: cixtech/cix-linux-main PR 115 (4042-4045) and armbian/build
      PR 11810 (4036-4039); PR 11810 merged 2026-12-12 20:51 UTC by igorpecovnik, PR 115 open. The Armbian edge build passed its
      board test first (5 of 5 resumes).
- [ ] RX8900 suspend-abort fix (7.3 `0149`: turn the 1 Hz update interrupt off before arming the wake-up), posted
      2026-12-09: cixtech/cix-linux-main#114 (open) and armbian/build#11793 (merged 2026-12-12 21:03 UTC by
      igorpecovnik). Board-tested on an Armbian edge
      build (2026-12-10): 30 of 30 deep suspends, 0 aborts, NVMe Unsafe Shutdowns flat. Follow-up 7.3 `0160`
      (keep the update interrupt off for the whole suspend) added to cixtech/cix-linux-main PR 114 as
      `patches-7.3/4046` on 2026-12-11; the Armbian copy is armbian/build PR 11824 (edge board test 150 of 150), merged
      2026-12-13 with `0175` and `0181`; the 6.18 copy, armbian/build PR 11837, merged the same day.
- [ ] linlon-dp plane check NULL pointer (7.3 `0157`), posted 2026-12-11 as Sky1-Linux/linux-sky1 PR 51
      (`patches-next` 0047), where the code came from. CIX's own driver is not affected.
- [ ] Posted 2026-12-12 about 20:46 UTC: Sky1-Linux/linux-sky1 PR 52 (`0161`), PR 53 (`0162`), PR 54 (`0155`), PR 55
      (`0158`) and PR 56 (`0173`) as Sky1 LTS patch files 0155-0159, and PR 47 updated to v3 (adds `0156`); cixtech/cix-linux-main PR 119 (`0158` as
      4052); armbian/build PR 11836 (`0158` as edge 4046) and PR 11837 (the RX8900 fix on `cix-6.18` current, 2016 and 2017), both merged 2026-12-13.
- [ ] cixtech/cix-linux-main#110 (issue, 2026-12-07): every CodeRabbit finding on CIX-owned patches from
      armbian/build#11597 and #11761 in one list (41 items), plus the 4 fixes Armbian made to CIX code. Follow-up
      comment: a `config_node` bug in CIX's pinctrl patch 00485 (does not affect the Orange Pi 6).
- [ ] cixtech/cix-linux-main#111 (issue, 2026-12-08): asks CIX to fold 5 fixes already merged in Armbian into its
      next refresh: the HDA DMA pool, GPU coherency, the AER storm guard (#103), the NVMe shutdown (#106) and the USB
      reboot panic (#109). 2026-12-14: Jianfeng Liu plans to merge the GPU coherency and USB reboot panic fixes and
      asked for open-firmware retests of the HDA pool and AER items, which I can't do (soldered SPI flash); I replied
      offering firmware-side fixes. Follow-up the same day: my device-tree boot result, and that the MS-R1 firmware
      source has the same RSVL HDA range and does not reserve it in the UEFI memory map either.
- [ ] Probe-thread error fix (the Sky1 PCIe probe returned 0 when its kthread failed), posted 2026-12-02, both open:
      cixtech/cix-linux-main#107 (`4023` in patches-6.18, -7.0 and -7.3) and Sky1-Linux/linux-sky1#50 (`0142` and
      `0046`, linking #107).
- [ ] cixtech/cix-linux-main#108 (issue, posted 2026-12-04): on 7.4 the SCMI bus creates the `perf` device only for
      a node with `#power-domain-cells`, which the CIX ACPI SCMI node lacks, so the NPU and GPU devfreq lose their
      perf domains. The tested 7.4-rc5 fix (`patches/7.4-rc5/0006` on branch `kernel/7.4-rc-explore`) is inline.
- [ ] Sky1-Linux/linux-sky1: PR #47 (AER storm fix; v2 since 2026-12-02), issue #48 (r8125 warm reboot), comment on
      #27 (7.3.5 port). Sky1's `patches-next` 0001 (device tree) no longer applies to 7.4-rc5 because of upstream
      drift, and the repository has had no pushes since 2026-02-28. My 7.3 series is not affected; I rebase my
      own `0001` when 7.4 is released.
- [ ] cixtech/cix_opensource__npu_driver issue #2 and PR #3; Arm-China/Compass_NPU_Driver issue #5.
- [ ] cixtech/bios#7 (full-load crash; a Radxa O6N owner's similar resets turned out to be his power supply, 2026-12-01;
      I replied agreeing it is a different fault and that the 20261019 A-B-A run waits for a 1.8 V programmer:
      https://github.com/cixtech/bios/issues/7#issuecomment-7309734333). Follow-up posted 2026-11-29 with the
      20261118 result on the O6N `llama-bench` load (3/3 clean, 47.2 t/s, 98-100% of max clock), noting the A-B-A
      control is still pending, and asking CIX to confirm the PM firmware's VR retry is the fix and whether Radxa
      O6/O6N firmware gets it.
- [ ] cixtech/bios#9 (Restore AC Power Loss ignored).
- [ ] cixtech/bios#10 (posted 2026-12-09): ACPI table report for firmware 20261118, checked against the disassembled
      DSDT/SSDTs and the 7.3.8 log: dangling `I2C0.UXC0`-`UXC3` references from the DisplayPort `_DSD` endpoints
      (`AE_NOT_FOUND`, logged by 7.3.8 only), thermal zones with `_PSV` but no `_PSL`, a TPM (`MSFT0101`) with no
      TPM2 table, `PCB_*` SCMI sensors that read 0, the second PCIe PHY's lane-split value (see `0147`), and a
      `_CPC` with null Enable/EPP registers (information only).

## CIX fixes, display and RTC (2026-11-28/29, released in v2026.11.29)
Details: HISTORY.md (2026-11-28 and 2026-11-29).
- [x] RTC in Linux on both tracks: CIX's rx8900 driver plus the cadence I2C ACPI enumeration fix (7.3 `0059`/`0060`,
      6.18 `post/0014`/`0015`); `fake-hwclock` only moves the clock forward. Board-tested on both kernels.
- [x] Every applicable patch from cixtech/cix-linux-main on both tracks (batches A, B, C): USB, watchdog, SCMI
      timeout, suspend/resume, thermal IPA, power domains, display fixes. Builds pass; `poweroff` clean on 6.18.
- [x] Display on 6.18.64 (CIX's 26Q2 display update, `post/0045`): HDMI with a 1080p monitor, EDID read, link
      trained, 5 of 5 replugs. DP ports with HPD but no sink on AUX now report disconnected (`post/0046`), so the
      console lands on HDMI.
- [x] Watchdog reset (2026-12-12 20:00 UTC, release 7.3.8): the SBSA watchdog (10 s timeout) reset the board by
      itself about 9 s after I stopped feeding it, and the board was back on 7.3.8 31 s later. NVMe Unsafe Shutdowns
      went up by 1, as expected for a reset, with 0 media errors. The watchdog does not report the reset as its own
      after the reboot (`WDIOF_CARDRESET` is 0 in its boot status).
- [ ] USB-C data: not tested, and no longer on the to-do list (I have no USB-C storage device to test with).
- [ ] The USB-C DisplayPort output (no monitor with a DP-capable USB-C input yet).
- [ ] TPM: the firmware has an MSFT0101 device but no TPM2 table (firmware ask). Confirmed in a read-only baseline on
      20261118 (2026-11-29): the ACPI table list has no TPM2, MSFT0101 is present, and no driver binds to it.
- [x] Released as v2026.11.29 (both tracks).

## Phase 2: NPU (working, 2026-11-22)
Details: [docs/npu.md](docs/npu.md).
- [x] No firmware needed. The Sky1 series' driver (CIX KMD 1.0.0) has an ABI no current user library speaks.
- [x] CIX's 6.2.0 driver replaces it on both tracks (`post/0012`, `7.3/0056`), with the Sky1 mainline DVFS/ACPI
      changes and a fix for buffer frees from `libaipudrv` 4.1.0.
- [x] Arm China's open `libaipudrv` 4.1.0 builds on the board (`scripts/npu-umd.sh`, `setup.sh npu`).
- [x] 7.3.5 (module swap, no reboot): probes, 3 cores, MobileNetV2 1.84 ms / 542 per second, sensible ImageNet labels.
- [x] 6.18.64 full build and boot: loads at boot, MobileNetV2 1.58 ms / 631 per second, same labels as 7.3.5.
- [ ] Check classification results against the ImageNet labels; more hub models (detection, segmentation).
- [x] Released in v2026.11.22.1 and v2026.11.23 (6.18.64). The 7.3.5 pre-release (v2026.11.22) keeps the old driver until its next build.

## Ruled out
- The CIX/Canonical vendor kernel and the closed Mali stack (`Sky1-Linux/cix-gpu-kmd` + `libmali`): closed userspace and no Vulkan.
- NCZ-OS (including the old "Magnetar" net installer): RC kernel, Orange Pi 6 untested, vendor GPU stack by default, and telnet/root logins on by default.
- The earlier plan in this repo (an Orange Pi vendor image built with `orangepi-build`): abandoned.

## Default boot (2026-11-18)
- `sudo WORK=... scripts/install.sh default` installs `/etc/grub.d/44_sky1_default`, which makes
  the "Sky1 (acpi)" entry the default; Armbian stays entry 0 as the fallback. `undefault` reverts.
- Fallback: GRUB sets `sky1_pending=1` when it boots that entry, and `sky1-boot-confirm` clears it
  once userspace is up. If GRUB still finds it set (a hang, panic or power loss before userspace),
  it boots Armbian and sets `sky1_failed=1`, so Armbian stays the default until `default` is run
  again. One-shot test boots (`arm`) are unaffected. Both paths were tested on the board.
- `stage` must run from Armbian (it reads the real NIC MACs from r8169); `verify`/`arm` work from either.

## Memory stability and benchmarks (2026-11-18)
- The shipped firmware (OPI6BiosV0.8, 2026-04-27) was unstable at its default 6400 MT/s: 1227 corrected
  + 1 uncorrectable DDR ECC errors in 3 min of stress on stock Armbian, plus board resets under load.
- The official 2026-10-19 firmware (`bios_v1.0.bin`, flashed with FlashUpdate.efi from the UEFI Shell)
  fixes it: 0 ECC errors at 5500, 6000 (its new Auto) and 6400, including a 4-hour combined
  CPU+RAM+GPU soak at 6400. Details and the table: `bench/MEMORY-AB-REPORT.md`.
- Benchmarks are the same at every rate: llama.cpp CPU Qwen2.5-1.5B Q4 124/36.6 tok/s (pp/tg),
  7B 33.7/8.75; vkpeak fp32 1.2 TF, fp16 2.1 TF, int8 4.86 TOPS. llama.cpp on panvk: tg ~1.7 tok/s,
  pp fails (ErrorOutOfDeviceMemory at CommandBuffer::end), so use the CPU for LLMs for now.
- Use `-dev none` for CPU-only llama-bench in a Vulkan build (otherwise it still offloads to the GPU).
- Scripts: `bench/` (suite, soak, bandwidth, build, UART logger for Windows).
