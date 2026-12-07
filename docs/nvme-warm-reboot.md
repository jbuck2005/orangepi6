# NVMe missing after a warm reboot (1 in about 40)

## What happens

On 2026-11-29, about 1 in 40 warm reboots into 7.3.5-sky1 (release v2026.11.29, firmware 20261118, Kingston NV3)
found no root disk. The serial console of the failed boot:

```
[19.09] nvme nvme0: allocated 64 MiB host memory buffer
[80.89] nvme nvme0: I/O tag 22 (1016) QID 0 timeout, disable controller
[85.89] nvme nvme0: Device not ready; aborting shutdown, CSTS=0x1
[85.93] nvme 0000:c1:00.0: probe with driver nvme failed with error -4
```

The initramfs then gave up waiting for the root disk and rebooted, and GRUB fell back to Armbian (6.18.45), which
found the drive. The failed boot came after a warm reboot about 150 s into the previous boot; it left no journal.

## What the log says

Read against `nvme_probe()` and `nvme_setup_host_mem()` (`drivers/nvme/host/pci.c`, identical in 6.18.64 and 7.3.5):

- The command that timed out is **Set Features, Host Memory Buffer** (FID 0x0d). The driver prints "allocated ... host
  memory buffer" and sends that command next, as the controller's first command after identify. The timeout fired 61.8 s
  later, which is the 60 s admin timeout. "disable controller" (not "reset controller") is the probe-time branch of
  `nvme_timeout()` (controller state CONNECTING).
- Before giving up, the timeout handler polls the admin completion queue in memory, and the command was still in
  flight. So the drive never wrote a completion; this is not a lost interrupt.
- CSTS=0x1 (ready, no fatal status) and register reads that work: the link is up and the controller answers MMIO, but
  its firmware stopped handling commands. It did not finish the shutdown (CC.SHN) in the 5 s either.
- Error -4 (`-EINTR`) is the cancelled HMB command. Probe gives up and leaves the function without a driver.

So the NV3 (a DRAM-less drive, it asks for a 64 MiB HMB) hung while taking the host memory buffer.

## Second failure and the drive (2026-11-29, board data)

- A second failure on 7.3.5, warm reboot about 30 s after boot: `[1.335] nvme ... enabling device`, `[18.686]
  allocated 64 MiB host memory buffer`, `[78.84] I/O tag 16 (0010) QID 0 timeout, disable controller`, `[83.85] Device
  not ready ... CSTS=0x1`, `[83.89] probe failed -4`. 2 of about 70 warm reboots today, both on 7.3.5.
- Drive: KINGSTON SNV3S1000G, firmware P3IR3A27, PCI vendor 0x2646, HMB preferred = minimum = 64 MiB (16384 pages),
  RTD3E 2 s (so the kernel's shutdown wait stays at its 5 s default), APST supported.
- **17 s from "enabling device" to the HMB.** What runs in between is the controller reset and enable (wait for
  CSTS.RDY, up to CAP.TO) and identify; none of it logs on success. A drive that needs ~17 s to become ready is doing
  internal work at start, typically the recovery a drive does after it was stopped without a normal shutdown.
- **No nvme lines at any reboot.** That is expected when the shutdown works: `nvme_shutdown()` (called by
  `device_shutdown()` through `pci_device_shutdown()` on every reboot) is silent on success and only prints "Device not
  ready; aborting shutdown" when CC.SHN does not complete in 5 s. So the old kernel's shutdown most likely finished,
  but nothing proves it ran; `initcall_debug` makes `device_shutdown()` print a "shutdown" line per device.
- "watchdog did not stop" is systemd leaving the SBSA watchdog armed across the reboot (its reboot watchdog); it is on
  every reboot, good or bad, and not related.

- **The slow start is the precursor** (serial log, all boots): the gap from "enabling device" to the HMB is bimodal.
  Under 1 s on all but 5 of about 270 sky1 boots (7.3.5: 145 boots, max 17.7 s; 6.18.64: 102 boots, max 18.7 s;
  6.18.14: 19 boots, max 0.7 s). The 5 slow ones took 16.7-18.7 s; both failures were among them, and the other 3
  recovered. So the drive starts slowly in about 2% of boots, on both tracks, and then hangs at HMB enable in 2 of 5.
  Not seen on 6.18.14 yet, but 19 boots would show only about 0.4 slow starts at that rate.
- A third failure later the same day (7.3.5, 18.3 s slow start, then the same timeout): 3 failures in about 60
  kernel 7 warm reboots, every one after a 17-18 s slow start; 3 of 6 slow starts so far hung at HMB enable.

Where an unclean stop could come from, even with `nvme_shutdown()` working: the firmware reads GRUB, the kernel and
the initrd from the drive and may leave the controller enabled at ExitBootServices; the sky1 PCIe probe then resets
the controller and PHY and asserts PERST# (`sky1_pcie_really_probe()` -> `sky1_pcie_reset()`) on a drive that was never
shut down. The drive's SMART "Unsafe Shutdowns" counter tells which: the board test reads it around each kind of
reboot.

## Likely causes, in order

1. **The drive's firmware, at HMB enable, after a warm reset.** A warm reset keeps the drive powered: only PERST# (asserted
   by the sky1 syscore shutdown hook and again by the sky1 probe) and the controller resets reach it. A DRAM-less drive
   loads its mapping tables into the new HMB at enable; if some state from the last boot survives, that is the
   step most likely to hang. That it happens only sometimes and recovers on the next boot fits a firmware race.
2. **An unclean stop before this boot** (see above: the firmware-to-Linux hand-off, or the previous kernel's shutdown). If `nvme_shutdown()` did not finish (CC.SHN never reached "complete" within
   `shutdown_timeout`) before the syscore hook asserted PERST# and PSCI reset the SoC, the drive starts the next boot
   after an unclean stop. The kernel prints "Device not ready; aborting shutdown" or "shutdown timeout" in the old
   boot's last lines if so; the board test looks for it.
3. **DMA to host memory.** If the drive's reads of the HMB descriptor list or the buffer stalled (SMMU, PCIe
   completion timeout), the command would hang the same way. There were no SMMU or AER messages in the excerpt;
   the board test collects all of them from the full serial log.
4. Less likely: ASPM/L1SS (both are off for the Kingston ID and the Cadence ports, `quirks.c` in 7.3 `0008`), the
   PERST#-to-config timing (100 ms after link-up at Gen3+ in `sky1_pcie_link_up()`, as the spec asks), and APST (a
   power state change needs a running controller; this one hung at its first command after identify).

Unknown: whether 6.18.64-sky1 is affected (same nvme code, same PCIe driver; the board test runs both), and the NV3's
exact PCI ID, controller and firmware (`lspci -nn`, `nvme id-ctrl`), which an `NVME_QUIRK_*` entry would need.

## Unsafe shutdown on every sky1 boot (confirmed), and the fix (both tracks)

- Board, 2026-11-29: one clean `systemctl reboot` from 7.3.5-sky1 moved the drive's SMART "Unsafe Shutdowns" from 434
  to 435. The total is about the number of boots the board has had, so nearly every boot stops the drive uncleanly.
- Confirmed the same day, reading the counter around each kind of reboot: sky1 -> sky1 +1 on every reboot (435 -> 445
  over 10); sky1 6.18.64 -> Armbian unchanged; Armbian -> Armbian unchanged; Armbian -> sky1 +1. The count rises
  exactly when the next kernel is sky1, and leaving sky1 is clean, so the unsafe stop is the sky1 probe's PERST# and
  controller reset, not the reboot.
- The reboot path itself looks right: `kernel_restart()` runs `device_shutdown()` (which calls `nvme_shutdown()`, CC.SHN
  and a wait of up to 5 s) before `syscore_shutdown()`, where the sky1 hook asserts PERST#. `nvme_shutdown()` has only
  silent ways out for a dead device or a fatal signal.
- The start of every sky1 boot does stop a running drive: the firmware reads GRUB, the kernel and the initrd from the
  NVMe and leaves the controller enabled; the sky1 probe takes the PERST# GPIO with `GPIOD_OUT_LOW` (which asserts
  PERST#), asserts it again and resets the PCIe controller and PHY. Nothing shuts the controller down first. The drive
  then recovers at the next enable, the same boot: usually in under a second, about 2% of boots in ~17 s, and then it
  may hang at HMB enable.

Fix:
- 7.3 `0099` / 6.18.64 `post/0052` (`pci-sky1.c`, ACPI boot only): take PERST# as the firmware left it
  (`GPIOD_ASIS`) and assert it at the start of `sky1_pcie_really_probe()` instead of in `sky1_pcie_probe()`, right
  after the hand-off and still before `sky1_pcie_reset()`. The hand-off touches a controller only if the firmware left
  its link up, checked without going through it: the LTSSM in L0, L0s or L1 (RCSU status register, which the probe
  writes before the reset anyway). Then, if the device on the root port's secondary bus is an NVMe
  controller that is enabled and ready, it shuts it down normally (CC.SHN, wait up to 10 s for SHST complete) through
  the firmware's config space and BAR0. Logged as "nvme hand-off: ...". `sky1_pcie_nvme_handoff=0` turns it off.
- First version (2026-11-29, `990ce82`): panicked at 0.87 s with an SError in `sky1_pcie_probe()` for
  `sky1-pcie.4.auto`. It read the controller's link status register on every controller, also on one the firmware never
  brought up and that is still in reset. Fixed as above; GRUB fell back to Armbian, nothing else was affected.
- Second version (`5880a81`): booted on 7.3.5, all controllers probed, but no hand-off line at all and the counter
  still rose (448 -> 449 -> 450): one of its silent checks (PERST# GPIO reading high, or LTSSM exactly L0) failed. Now
  the gate is the LTSSM alone (L0, L0s or L1; a link that is up means PERST# is released), and every decision is
  logged at warning level with the PERST# value and the raw RCSU status, so the next boot shows which check it was.
- 7.3 `0098` / 6.18.64 `post/0051` (`nvme_shutdown()`): one line per reboot, "shutdown complete in N ms" or a warning
  with CSTS, so the reboot side is visible in every serial log.
- Both build with clang (W=1) on the v2026.11.29 source trees of both tracks; no new warnings. Not yet booted.
- Third version (`cfa3e5d`, board 2026-11-29): the hand-off ran on every controller. The two NIC ports were in L0 and
  correctly skipped (no NVMe behind them); the NVMe port (`sky1-pcie.2`, probed about 135 ms after the others) showed
  PERST# 1 but RCSU status `0x000402e0`, LTSSM 0 (DETECT_QUIET), so it skipped with "link not up" and the counter still
  rose. The reboot side is clean ("nvme nvme0: shutdown complete in 220 ms" before "reboot: Restarting system"), but a
  sky1 boot adds 2 to SMART "Power Cycles" and 1 to "Unsafe Shutdowns" (764 -> 766 / 451 -> 452, then 766 -> 768 /
  452 -> 453), while a boot into Armbian adds 1 and 0. lspci after probe: c0:00.0 and c1:00.0 at 16 GT/s x4 on both
  kernels. So the sky1 boot cuts the slot's power once, with the drive running, before the hand-off point.
- Under ACPI this driver uses no regulators (`sky1_pcie_parse_ep_pwr_supply()` returns early), so the power cut is the
  ACPI side: the platform core attaches the node's ACPI PM domain before `->probe()` and, when a probe fails or
  defers, detaches it with power off (`device_unbind_cleanup()` -> `acpi_dev_pm_detach(dev, true)`, D3: `_PS3` and the
  node's power resources). The next attempt powers it back on. A deferred first probe of the NVMe port (it waits for
  its PHY, GPIO or clock provider) fits the late probe and the one extra power cycle. Armbian does not bind this
  driver, so it never does that.
- 7.3 `0100` / 6.18.64 `post/0053`: under ACPI clear `dev->power.detach_power_off` before probing, so a failed or
  deferred probe keeps the firmware's power state (`sky1_pcie_keep_power=0` restores the old behaviour), and trace the
  link at warning level through the probe ("link trace <step>: PERST# ..., status ... (LTSSM N) ..., strap8/9/40/41
  ..."): probe entry (with the node's ACPI power state), after parse_mem, after the PHY lookup or its failure, after
  parse_property, bridge allocation, endpoint power and on, refclk_b, pm_runtime_get_sync, the clocks, at
  `sky1_pcie_really_probe()` entry, and "probe returned N, slot power kept/cut" on a failed probe. It reads only the
  RCSU block and the GPIO, never the controller. `sky1_pcie_link_trace=0` turns the trace off. The first step whose
  LTSSM is 0 is where the link drops; if that is a deferral, the keep-power change is the fix and the hand-off then
  sees L0.
- Board result for `d95bb8c` (k7, 2026-11-29): no deferral (no "probe returned" line) and the node is not ACPI
  power-manageable (D0, manageable 0, no power resources), so the keep-power change does not apply. At the very first
  line of `sky1_pcie_probe()` (3.6786 s) `sky1-pcie.2` is already at LTSSM 0 (status `0x000402e0`, PERST# not yet taken),
  and it stays there through every probe step up to the hand-off. Counters still +2 power cycles / +1 unsafe. Order:
  cix-pcie-phy `CIXH2023:00` (the x4 PHY of the NVMe port) probes at 3.5218 s, the NIC hand-offs at 3.532 s still see
  L0, pcie.2 enters probe at 3.6787 s, genpd "Disabling unused power domains" at 3.6816 s (after, so not the cause),
  the x4 PHY's register sequence at 3.6820 s. Prime suspect: the `CIXH2023:00` PHY probe, though its source maps
  registers and writes none at probe, so the drop may also come from something else in 3.52-3.68 s, or the link was
  never up at hand-over.
- 7.3 `0101` / 6.18.64 `post/0054`: from the ACPI scan (when each CIXH2020 platform device is created) to that
  controller's probe, a read-only kthread polls the RCSU LTSSM words every ~0.3 ms and logs each change with its
  timestamp ("link poll at create / changed / at probe"); the PHY driver logs markers at probe entry and exit and at
  the start of its register sequence. The timestamp of the first change on pcie.2 names the step.
  `sky1_pcie_link_poll=0` turns it off.
- Board result for `01cd055` (k7, 2026-11-29): the firmware hands over a live link. pcie.2 (CIXH2020:00) is in L0 at
  the ACPI scan (0.16 s) and stays there until 5.167 s, when it drops to RECOVERY_RCVRLOCK (LTSSM 11), 4 ms after the
  cix-pcie-phy devices bound (`CIXH2023:00` probe 5.1628-5.1629 s, no PHY register written; `CIXH2023:02` 5.1631 s)
  and before `sky1_pcie_probe()` (5.1712 s). The NIC ports' used lanes stay in L0. Counters still +2 / +1. The
  operation that drops the lanes is not found yet (candidates: something the driver core does at the PHY bind, a
  clock, a reset).
- 7.3 `0102` / 6.18.64 `post/0055`: do the hand-off at the ACPI scan as well (subsys_initcall_sync), while the
  firmware's link is still up: resources straight from the CIXH2020 `_CRS`, the status word from
  `sky1,pcie-ctrl-id`, the same gate and checks as the probe-time hand-off (now shared), logged as
  "nvme hand-off (scan): ...". The probe-time one stays as a fallback ("(probe)").
- Board result for `0be859f`: boots; the scan hand-off ran at 0.218 s with the link in L0 (RCSU `0x00044000`) but
  skipped with "BAR 0x60000000 outside the bridge windows" (0x60000000 is the start of the range the driver later maps
  as "msg"); counters still +2 / +1. It had taken only `_CRS` entries marked IORESOURCE_WINDOW, which the kernel sets
  only for ResourceProducer descriptors. Now the windows are the `_CRS` DWordMemory/QWordMemory descriptors with their
  translation offsets whatever that bit says, and every `_CRS` entry and window is logged ("_CRS ...", "window ...").
- Board result for `3fe7201`: still "BAR 0x60000000 outside the bridge windows". The CIXH2020:00 `_CRS`: plain ranges
  0x0a010000 (controller), 0x0a000000 (RCSU), 0x2c000000-0x2fffffff (ECAM), 0x60000000-0x600fffff ("msg"); windows: bus
  c0-ff, I/O 0x60100000-0x601fffff, memory 0x60200000-0x6fffffff and 0x1800000000-0x1bffffffff, all offset 0. The
  firmware put BAR0 at the very start of the RC's 0x60000000 aperture, in the 1 MB below the windows. The scan
  hand-off now accepts a BAR inside that range, untranslated (the firmware's outbound mapping, which its own NVMe
  driver used), and both hand-offs check the NVMe version register (1.x/2.x) before they write anything.
- Board result for `666b7f9` (build #10): **the scan hand-off works.** CIXH2020:00 took BAR 0x60000000 "as the firmware
  left it" and shut the controller down in 48 ms (20 ms on the next boot); the NVMe then enabled with an 8 ms gap to the
  HMB (was 0.4-0.5 s) and root mounted. But on the one-shot boot, whose probes ran late (5.7 s), the probe-time pass took
  a synchronous external abort reading `sky1-pcie.4`'s registers (a NIC port in L0) and panicked; the next boot did not.
  The probe-time pass is now removed (the NVMe link is always down by then anyway); only the scan pass remains, and
  PERST# is still asserted at the start of `sky1_pcie_really_probe()`.
- Board result for `215ffb1` (build #11, k7, 2026-11-29): **passes.** One-shot boot "shut down in 24 ms", no abort;
  5 of 5 reboots at 150 s came back with unsafe_shutdowns flat at 458 (power_cycles +2 per boot, as on every boot);
  A/B: with `sky1_pcie_nvme_handoff=0` the counter rose 458 -> 459, with the hand-off back on it stayed at 459.
  Shutdown times seen: 20, 24, 48, 64 and 288 ms; no admin (QID 0) timeouts. 6.18 not yet booted; the 50-reboot
  cycles on both kernels and the forced initramfs retry are still to run.
- Why the link drops at the PHY bind (diagnostic branch `diag/nvme-link-drop-markers`, not part of this fix): the
  link leaves L0 ~2.3-2.5 ms after a write to the reset controller's USB PHY register (0x408), reset ids 51-60 (the
  USB-DP PHY0-3 and USB3 PHY reset/preset lines), asserted by the cix-usbdp (CIXH2033) and cix-usb3 (CIXH2034) PHY
  probes. Either driver alone does it. Why that write disturbs the x4 PCIe link is not known yet.
- This does not weaken the fix: both PHY drivers are `module_platform_driver`s (device_initcall), which always run
  after subsys_initcall_sync, where the scan hand-off has already shut the drive down (0.22-0.27 s; the earliest USB
  PHY reset seen is at 0.84 s). The drive is shut down cleanly before the link drops, and the probe retrains the
  link (16 GT/s x4 after boot). The link drop is a stability question only.
- 6.18 gate run (2026-11-29): the scan hand-off passed (unsafe_shutdowns flat at 461), and the forced retry recovered
  on its first attempt, but only after the 180 s root delay. On Ubuntu, initramfs-tools waits in `wait-for-root` for
  the whole root delay before it runs local-block scripts at all ("in Ubuntu, we should never actually enter this
  loop", `scripts/local`), so the local-block hook could only act after 180 s, on a real failure too. Now the
  local-top hook also starts the retry in the background as a watcher (`sky1-nvme-retry watch`): once a second,
  until an NVMe disk exists or 175 s pass, it runs the same retry; a lock keeps it and the local-block fallback from
  retrying at the same time. A real failure now recovers about 1 s after the failed probe (~60 s into the boot),
  the forced test within ~2 s.

## Unsafe shutdown on a warm reboot after a resume (fixed on 7.3, board tested)

- Release v2026.12.07, 2026-12-07: a warm reboot after a deep-suspend resume adds 1 to SMART "Unsafe Shutdowns" on
  both kernels (614 -> 615 on 7.3.7, 615 -> 616 on 6.18.66). Warm reboots without a suspend first stay flat (3 of 3).
- Not the NVMe driver: at suspend my kernels take the full-shutdown path (`nvme_suspend()` shuts the drive down,
  because ASPM is off behind the Cadence root port; the 12 ms `pci_pm_suspend_noirq` is the D3hot step), and resume
  runs a full controller reset ("12/0/0 default/read/poll queues"). A power-off right after a resume logged
  "shutdown complete in 42 ms" (2026-12-04).
- What the serial log shows (7.3.7 test kernel, 2026-12-04, three resumes then `systemctl reboot`): systemd reaches
  "System Reboot", prints `[603.787111] watc` and the firmware banner starts in the same line. Missing are the rest of
  "watchdog: watchdog0: watchdog did not stop!", every `systemd-shutdown` line, "nvme nvme0: shutdown complete" and
  "reboot: Restarting system". On every reboot without a suspend first, that line is complete and the shutdown runs
  to the end. So the board resets at the moment systemd hands the hardware watchdog (SBSA, `sbsa-gwdt`) over for
  the reboot, before the kernel shuts the drive down.
- Cause, as far as the code goes: `sbsa_gwdt` stops the watchdog at suspend and at resume only re-enables it,
  trusting that the offset register (WOR) still holds what Linux wrote. If the firmware powers the watchdog down over
  sleep or uses it itself, the next enable (systemd at shutdown) refreshes it with whatever offset the firmware left,
  and a short one fires at once. Both tracks have the same driver.
- Fix (7.3 `0143`; the 6.18 track is frozen, so the same fix is kept outside its build in
  `patches/6.18-untested/`): the driver remembers the offset it writes. At resume it logs what the firmware
  left if that differs (`sbsa-gwdt ...: resume: firmware left WCS ... WOR ...`), disables the watchdog, writes the
  offset back, and re-enables it only if it was running. `start` also puts the offset back if something changed it.
  Builds clean (clang, W=1) on both release source trees.
- Board test (2026-12-07, Ottawa time): on the release 7.3.7 kernel one suspend and a reboot reproduced it (Unsafe
  Shutdowns 621 after the resume, 622 after the reboot; the serial log resets 0.1 s into the shutdown with no NVMe
  "shutdown complete"). The 7.3.7 test kernel with `0143` passed: after every resume it logged "resume: firmware left
  WCS 0x0 WOR 0x0 (Linux left 0x0, 0x12a05f200), restoring", so the firmware zeroes the offset over sleep (with WOR 0,
  the next enable fires at once). 3 of 3 suspend-and-reboot cycles plus a control reboot reached "nvme nvme0: shutdown
  complete" (52 to 79 ms) and "reboot: Restarting system"; Unsafe Shutdowns stayed at 622 throughout. systemd has no
  runtime watchdog here (RuntimeWatchdogUSec=0); it starts the watchdog only for the 10 min reboot watchdog at shutdown,
  which is why only reboots after a resume were hit.

## Link-poll use-after-free (fixed, both tracks)

Boot 19 of the restarted 6.18 cycle panicked at 8 s: the link-poll diagnostic thread exits by itself once every
port has probed (0.81 s, "sky1 link poll: thread done"), and `sky1_pcie_link_poll_end()` at late_initcall_sync then
called `kthread_stop()` on the freed task (`refcount_t: addition on 0; use-after-free` at 0.95 s, Oops in
`kthread_stop`). It depended on whether the freed memory had been reused, about 1 boot in 25. 7.3 `0103` / 6.18.64
`post/0056` keep a task reference from `kthread_create()` until after `kthread_stop()` and make the thread wait for
`kthread_should_stop()` after its polling loop. `sky1_pcie_link_poll=0` (no thread) avoids it on older builds.

## SMMU command queue stuck at boot (6.18 cycle, boot 6 of 50)

One boot of the 6.18 50-reboot cycle fell back to Armbian for a different reason. The scan hand-off ran normally
(0.64 s, the drive shut down in 16 ms). The SMMU (`arm-smmu-v3.0`, the PCIe SMMU) probed at 0.93 s and completed its
first seven commands; at 1.56 s, while it attached `0000:60:00.0` (pcie.3's root port), it stopped consuming
commands: `CMD_SYNC timeout at 0x00000007 [hwprod 0x00000008, hwcons 0x00000007]`, then one timeout a second with
hwcons stuck at 7 until the reboot, and `failed to clear cr0` at shutdown. With the queue stuck no translation entry
is installed, so the NVMe at `0000:c1:00.0` (added at 28 s) DMAs to addresses that aren't mapped: the admin queue
times out (95 s), Identify fails, and the retry fails the same way. Only a reboot clears it.

- **The hand-off is very unlikely to be the cause**: it finishes before the SMMU probes and sends it no command, the
  SMMU worked after it, and the first stuck command was for another controller.
- **Possible cause (unproven)**: the stuck sync came about 7 ms before pcie.2 re-trained after the USB PHY reset (see
  above), which happens at every boot. With the Sky1 "ATS override" (7.3 `0022`, 6.18.64 `0118`) the PCIe
  controllers' DTI ATS masters take part in sync completion, so a controller in the middle of re-training could
  fail to answer.
- **The retry**: on that boot the failed probe (98.6 s) was only retried after the 180 s root delay (279.7 s),
  one attempt per local-block run, and `panic=10` rebooted before attempt 2. With the watcher (`b0cdda8`) both
  attempts run within about 40 s, but neither can recover a stuck SMMU.
- **Next occurrence**: branch `diag/smmu-cmdq-dump` (not for merge) adds 7.3 `0199` / 6.18.64 `post/0199`, which on
  a timeout logs GERROR, CR0/CR0ACK, the CONS error code and the queue entries around the consumer index with their
  opcode and stream ID (`arm_smmu_v3.cmdq_dump=0` turns it off). An A/B with `sky1_pcie_nvme_handoff=0` would
  settle the hand-off question if it happens again.

## Mitigation (both tracks)

Kept as a second line of defence. A boot with this hang now recovers by itself instead of falling back to Armbian:

- **initramfs retry** (`initramfs/sky1-nvme-retry`, a background watcher started from local-top, with the
  `local-block` hook as a fallback, while the root disk is missing): when an NVMe function has no driver after "probe with driver nvme failed", it binds the driver again, with
  the admin timeout at 15 s for the attempt. Attempt 1 is a plain re-probe (a new controller reset). Attempt 2 also
  does a function-level reset (only if the drive offers FLR; never a bus reset) and turns the HMB off for the rest of
  that boot. The admin timeout goes back to 60 s after each attempt. Each step is logged as `sky1-nvme-retry:`.
- **`rootdelay=180`** on the sky1 kernel command line, so the initramfs still waits when the probe fails at about 86 s
  (the default is 30 s). A boot whose root disk never comes now falls back about 150 s later than before.
- **Kernel patch** 7.3 `0097` / 6.18.64 `post/0050`: `nvme.max_host_mem_size_mb` becomes writable, which attempt 2
  needs. A new value only affects the next probe, reset or resume; nothing changes at a normal boot.

This doesn't stop the hang. If the board test shows it is the HMB, the next step is an `NVME_QUIRK`-style fix for this
drive (for example HMB off for its PCI ID, at a cost in random-read speed) or a report to Kingston/upstream.

## Board test

Test plan: [nvme-warm-reboot-board-test.md](nvme-warm-reboot-board-test.md). Results go below.
