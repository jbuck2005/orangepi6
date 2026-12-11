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
| (no patch) | upstream | The 6.18.67 stable release and later ones: the repo stays at 6.18.66 |
