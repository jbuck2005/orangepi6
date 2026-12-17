# Untested 6.18 ports of kernel 7 fixes

**Compile-checked only, not board-tested, use at your own risk.**

The 6.18 track is frozen at 6.18.66 since 2026-12-07: releases keep shipping it with the patches in
[`patches/6.18.66/`](../6.18.66/), and new kernel fixes go to the kernel 7 track only. Armbian is expected to drop
its 6.18 kernel for this board at the end of the year, once 7.3 is announced as LTS.

This folder holds 6.18.66 ports of kernel 7 fixes made after the freeze, for anyone who stays on 6.18. **No script
applies them:** the build, `setup.sh`, the packages and the releases only read `patches/6.18.66/` and its `post/`
folder (`tests/test-untested-patches.sh` checks that). To use one, apply it yourself on top of the 6.18.66 series
and build:

```bash
cd ~/sky1-build-6.18/linux-6.18.66        # $WORK/linux-$KV, the patched tree from KERNEL_TRACK=6.18 scripts/setup.sh source
patch -p1 < ~/orangepi6/patches/6.18-untested/watchdog-sbsa-restore-the-offset-and-state-the-firmware-changed-across-sleep.patch
```

A kernel built that way is your own: the repo's build guards, checks and releases know nothing about these patches.

To apply more than one, go down the table below in order, not in the order of a shell glob: `*.patch` puts the
`0160` port (`rtc-rx8900-keep-...`) before the `0149` port (`rtc-rx8900-turn-...`) it is built on. The `0160` port
does not apply without the `0149` port: `patch -p1` applies 6 of its 8 hunks and leaves `rtc-rx8900.c` half-patched.

## Fixes that would apply to 6.18

| Patch | Kernel 7 patch | What it fixes |
|---|---|---|
| `watchdog-sbsa-restore-the-offset-...` | 7.3 `0143` | After a suspend and resume the firmware has changed the SBSA watchdog's offset and state; a reboot then resets the board before the NVMe shutdown (an unsafe shutdown on the SSD) |
| `usb-cdns3-cdnsp-plat-re-initialise-...` | 7.3 `0144` | On a system resume the xHCI restored its saved state instead of re-initialising; once in a while the USB host died ("HC died") and the next suspend failed |
| `phy-cix-pcie-keep-the-firmware-s-setup-...` | 7.3 `0147` | The second PCIe PHY with its x2 port at one lane (3 lanes) has no register sequence: it logged "Invalid Phy Config" and then tested an unset return value; only a zeroed stack kept both NIC ports working |
| `rtc-rx8900-turn-the-update-interrupt-off-...` | 7.3 `0149` | About 1 in 30 `rtcwake` deep suspends aborted with EBUSY: the RTC's 1 Hz update interrupt counted as a wake event while the driver was suspending |
| `drm-cix-dptx-start-the-stream-when-the-sink-wakes-up-...` | 7.3 `0150` | After a resume, KMS enabled the DP/HDMI output before the monitor answered; the driver skipped the stream ("[host not ready]") and nothing retried it, so the screen stayed dark |
| `drm-cix-dptx-don-t-return-an-unset-value-...` | 7.3 `0151` | The DP PHY training helper returned an unset value when the PHY has no ops (clang warning; no effect on this board) |
| `drm-cix-linlon-dp-resume-the-drm-clients-...` | 7.3 `0152` | When resume dropped the saved display state, the console's DRM client stayed suspended, so later hot-plug events never reached it |
| `drm-cix-dptx-check-hpd-once-after-resume` | 7.3 `0153` | A monitor change during sleep gives no HPD interrupt, so KMS kept a stale "connected" after resume |
| `pinctrl-cix-sky1-restore-the-ACPI-pads-...` | 7.3 `0154` | Deep suspend loses the pad setup: the HDMI bridge's pad (I2S2_TWS as GPIO074) went back to its reset function and HDMI lost hot-plug detect from the first resume; also restores the ACPI hog pads |
| `PCI-sky1-don-t-print-the-mapped-register-addresses` | 7.3 `0155` | Every boot logged the kernel virtual address of each PCIe register mapping (`vaddr:ffff...`, unhashed `%px`), readable by any local user |
| `PCI-sky1-don-t-warn-about-the-AER-interrupt-replayed-at-resume` | 7.3 `0156` | Every resume logged one "spurious AER irq ... no error status" per PCIe controller: the interrupt replayed after the links came back up, with nothing latched |
| `PCI-sky1-don-t-use-unset-values-on-three-error-paths` | 7.3 `0158` | Three unset values on error paths (clang): the ACPI bridge set-up returned an unset value when the bus range could not be made, plus a PHY status read and a debugfs speed string |
| `ASoC-cix-reject-a-sample-rate-with-no-mclk-setting` | 7.3 `0159` | An in-range sample rate with no mclk setting wrote an unset divider into the audio clock unit (clang; no such rate is offered today) |
| `rtc-rx8900-keep-the-update-interrupt-off-for-the-whole-suspend` | 7.3 `0160` | Apply after the `0149` port above. The `0149` fix still let a suspend abort now and then (once in 10 in one run): most likely the RTC core turned the 1 Hz update interrupt back on with the next alarm after `0149` had turned it off |
| `rtc-rx8900-clear-only-the-update-flag-at-suspend` | 7.3 `0175` | Apply after the `0160` port above. When suspend dropped a latched update flag it wrote the whole flag register back, which could clear an alarm flag set between the read and the write |
| `rtc-rx8900-abort-the-suspend-when-the-wake-alarm-is-already-due` | 7.3 `0181` | Apply after the `0175` port above. An alarm that came due just before a suspend could lose the 1 Hz tick that expires it, so the suspend armed no wake-up and slept through the wake time; a failed turn-off of the update interrupt was also dropped |
| `rtc-rx8900-turn-the-update-interrupt-on-only-in-the-alarm-minute` | 7.3 `0186` | Apply after the `0181` port above. With a wake alarm pending, the driver kept the RTC's 1 Hz update interrupt on for the whole wait: about two interrupts and an I2C alarm rewrite every second, for hours with a far alarm. It is now on only in the alarm minute |
| `drm-panthor-scale-from-the-OPP-in-use-under-SCMI-perf` | 7.3 `0161` (part) | The GPU governor scaled from the core clock rate (900 MHz, not an OPP) instead of the OPP in use under SCMI perf, so it picked too high a clock at moderate load. 6.18 has no `get_cur_freq()`, so only this part applies |
| `drm-cix-dptx-don-t-check-or-retrain-the-link-while-no-stream-is-on` | 7.3 `0162` | Now and then a suspend (or reboot) logged "clock_recovery_ok[NO], chanel_eq_ok[NO]" and retrained the DP link right after the stream was turned off; harmless, the display came back |
| `phy-cix-usb3-check-the-ref-clock-lookup-...` | 7.3 `0171` | A failed USB3 PHY ref clock lookup went unchecked (the apb clock was tested twice) |
| `irqchip-sky1-pdc-don-t-call-init-code-from-probe` | 7.3 `0172` | The PDC interrupt controller's probe called `__init` code (a late probe or rebind jumps into freed memory) |
| `watchdog-sky1-fix-the-enable-bit-test-in-restart` | 7.3 `0173` | Operator precedence in the Sky1 watchdog restart (no CIXH1005 on the Orange Pi 6) |
| `usb-cdnsp-sky1-don-t-look-the-clocks-up-again-...` | 7.3 `0174` | Every Type-C role change added four clock lookups that were never released |
| `gpio-cadence-restore-irqsave-locking-for-the-generic-chip-lock` | 7.3 `0182` | Backport of mainline `e78236a3cada`: the GPIO driver took its chip lock with interrupts on in request and free, while the heartbeat LED takes it from a timer; lockdep reports an inconsistent lock state and turns itself off |
| `drm-cix-linlon-dp-resume-the-DPU-before-the-fence-signalling-section` | 7.3 `0184` | The display commit resumed the DPU inside its fence signalling section, where the ACPI power resource mutex makes a lock cycle with memory reclaim; lockdep reported it at the first modeset and turned itself off |
| (no patch) | upstream | The 6.18.67 stable release and later ones: the repo stays at 6.18.66 |

## Kernel 7 fixes not ported, on purpose

| Kernel 7 patch | Why not |
|---|---|
| 7.3 `0148` | It only changes log levels: chatty CIX driver messages go from info to debug, and the mailbox base is printed with `%p` instead of `%px` |
| 7.3 `0157` | The NULL pointer in the linlon-dp plane check came with the Sky1-Linux kernel 7 forward port (7.3 `0012`); the 6.18 series uses CIX's own form of that check and is not affected |
