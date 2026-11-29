# RTC battery and power loss

What happens to the clock and the firmware settings when the Orange Pi 6 loses power, how to fit the RTC
battery, and a firmware defect: the board does **not** power itself back on after a power cut, whatever the
"Restore AC Power Loss" setting says.

Board: standard (non-Plus) Orange Pi 6. Tested 2026-11-28 on firmware `opi6_bios_image_20261118`
(`v1.0_for_opi6_linux-W47M261118`, BIOS date 11/18/2026, BL31 still `Beta_2.1.5_release`); the power-on result
was also seen earlier on `opi6_bios_image_20261019`.

## Summary

| Question | Answer |
|---|---|
| Does the board ship with an RTC battery? | No. There is a 2-pin header (`JRTC1`), no holder. |
| What is lost at a power cut without one? | The time and every firmware setting (memory rate, power-loss behavior). |
| Does a CR2032 on `JRTC1` fix that? | Yes. A 65 s cut kept the time within ~3 s, and the settings survived. |
| Does the board power on by itself when power returns? | **No.** "Restore AC Power Loss = Power On" is saved but has no effect (2 of 2 cuts with the battery fitted, and never on 20261019 without one). Press the power button. |
| Can Linux read or set the RTC? | Yes, with a kernel built from `main` (both tracks, since 2026-11-28): `rtc0`, `hwclock`. Not with the v2026.11.25 release kernels. See [Linux and the RTC](#linux-and-the-rtc). |

## Fitting the battery

`JRTC1` is a 2-pin, 1.0 mm pitch vertical header (SH1.0 style; the schematic part is `CON2-1_0-ZHX-H4_4-V`, whose
pins 3 and 4 are the mounting tabs, both ground). It sits on the **front edge**, just left of the corner mounting
hole by the power key, above the `RTC RST` silkscreen.

With the board top side up and the front edge toward you:

- **left pin = pin 1 = `+BAT_RTC` (+, red)**, the pin nearer the heatsink
- **right pin = pin 2 = GND (black)**, the pin nearer the corner hole and power key

![JRTC1 pinout, top view](rtc/jrtc1-pinout-simple.png)

Pin 1 feeds the RA8900CE clock chip's VBAT through diode D8117, alongside +3.3V_LDO through D8116. The cell is
never charged, so use a plain **CR2032** (not a rechargeable LIR2032) on an SH1.0 2-pin lead, and check the lead's
polarity: these leads are not wired the same way by every seller.

![JRTC1 location, footprint and schematic](rtc/jrtc1-location-and-schematic.png)

Sources: Orange Pi's own `OPi_6-V11-SCH.pdf` (page 6, RTC) and `OPi_6-V11-DXF.pdf` (top layout), from the
Orange Pi 6 schematic folder linked on orangepi.org. Both drawings above are not to scale.

## Setting the clock

A fresh battery starts at the RTC's factory default, **10/15/2021**, until it is set (the Orange Pi 6 Plus
report below shows the same date). Set it from the UEFI shell (Boot Manager > UEFI Shell),
in UTC:

```
date 11/28/2026
time 23:36:41
date
time
```

## Hold-over test (2026-11-28)

| Step | Time (UTC) |
|---|---|
| RTC set in the UEFI shell | 23:36:41 |
| Outlet switched off (smart plug) | 23:37:21 |
| Outlet switched on | 23:38:26 (65 s off) |
| Board powered on with the power button; RTC read in the UEFI shell | 23:46:43 |
| Reference clock at the same moment | 23:46:46 |

The RTC kept counting through the cut and read within ~3 s of the reference (a manual read, so the difference is
mostly reading delay). The firmware settings set before the cut, **Restore AC Power Loss = Power On** and memory
rate 6000 MT/s, were still set afterward.

Without a battery, the same cut loses both the time and the settings: the memory rate falls back to `Auto` and the
power-loss setting to its default.

## Defect: "Restore AC Power Loss" has no effect

Setup > **Platform Configuration** > **Restore AC Power Loss** offers `Power On`. The value is saved and, with the
battery fitted, survives a power cut. But the board does not act on it:

- 2026-11-28, firmware 20261118, battery fitted, setting `Power On`: two outlet cuts of about a minute
  each. After power returned, the board stayed off both times until the power button was pressed. 2 of 2 failed.
- Before 2026-11-28, firmware 20261019, no battery: after a power cut the board never powered on by itself. At
  the time this was put down to the setting being lost with the battery missing; with the battery fitted and the
  setting confirmed, the result is the same, so the setting itself does not work.

**Reported to CIX:** [cixtech/bios#9](https://github.com/cixtech/bios/issues/9) (2026-11-29).

**Likely cause** (from CIX's firmware source and the board schematic; not confirmed by CIX): in
[cixtech/edk2-platforms](https://github.com/cixtech/edk2-platforms) (commit `1a48c65`), the setting is only applied
by `SetStateAfterG3()`, which passes it to an ITE IT5570 embedded controller (`EC_CMD_EC_AUTO_POWER_ON`); the EC is
what powers the board back on. In the reference for boards without an EC
(`Platform/CIX/Sky1/Edge/Library/PlatformEnvHookLib/PlatformEnvHookLib.c`) that hook is commented out. The Orange
Pi 6 has no EC: the power key (SW0) drives `PWRBTN_L_HW` straight into the SoC's `PWRBTN_L` ball. So the menu entry
is saved, but nothing on this board reads it. No kernel or Linux change can help: the board is fully off when power
returns.

Ways around it, lowest risk first: a UPS, so the board doesn't lose power; a battery-powered button pusher on the
power key that a home-automation system triggers once the outlet is back on (no change to the board); or a small
one-shot circuit across the power key that pulls it low for a fraction of a second when power returns (soldering on
the board). The real fix has to come from CIX or Orange Pi firmware.

What this means:

- An unattended board does not come back after a power outage. A UPS or someone at the power button is needed.
- An outlet power cycle (smart plug) **cannot restart a hung board** on its own. The NIC warm-reboot workaround in
  [INSTALL.md](../INSTALL.md) (`tools/plug-watch.ps1`) and the crash handling in [TEST-PROCESS.md](TEST-PROCESS.md)
  both assumed it could. The NIC issue is fixed by the `r8169` driver, so that workaround is rarely needed.
- Not tested yet: longer cuts (a few minutes or more), cuts while the board is off (shut down) rather than running,
  and the other values of the setting. Reports from other boards are listed below.

## Linux and the RTC

**Fixed on `main` (2026-11-28), both tracks:** CIX's rx8900 driver with an ACPI match (7.3 `0059`, 6.18
`post/0014`) and a cadence I2C fix so ACPI devices on the I2C buses are created at all (7.3 `0060`, 6.18
`post/0015`). The board logs `rtc-rx8900 i2c-RX008900:00: registered as rtc0`, the system clock is set from it at
boot, and `hwclock -r`/`-w` work. Armbian's `fake-hwclock` is set to move the clock forward only, so it no longer
sets the RTC's time back. The non-Plus board's ACPI tables describe the chip as `\_SB.I2C3.RTC0` (`RX008900`,
I2C address 0x32). Kernels from release v2026.11.25 and earlier don't have this; for them, the rest of this section
still applies.

Before that fix, Linux on this project's kernels had **no RTC device** (`/sys/class/rtc` is empty, `hwclock` finds nothing):

- The boot entries pass `efi=noruntime` (to make warm reboots go through PSCI, see
  [docs/KERNEL-7.md](../docs/KERNEL-7.md)). That turns off the EFI runtime services, so `rtc-efi` does not load.
- The RA8900CE itself is not bound in ACPI mode. On the Orange Pi 6 Plus, the ACPI tables describe it as
  `\_SB_.I2C3.RTC0` (HID `RX008900`, I2C address 0x32), and the in-kernel `rtc-ds1307` driver knows the chip but
  has no ACPI match for it (cixtech/cix-linux-main [#39](https://github.com/cixtech/cix-linux-main/issues/39)).
  CIX's kernel tree carries a driver patch for it (`0049-add-hym8563-rx8900-rtc-driver.patch` in `patches-7.0`).
  We have not checked whether the non-Plus board's ACPI tables describe the chip the same way, and we have not
  tried that patch.

So on those kernels Linux takes its time from the network (systemd-timesyncd/NTP), and the battery-backed time is
only used by the firmware. A board that boots without network starts with whatever time systemd last saved.

## Other reports

Searched 2026-11-28: cixtech/bios, cixtech/cix-linux-main, Sky1-Linux/linux-sky1, radxa-pkg/edk2-cix, the Radxa
forum and docs, the Orange Pi and Armbian forums, and general web search.

- **RTC not seen by Linux:** reported for the Orange Pi 6 Plus in cixtech/cix-linux-main
  [#39](https://github.com/cixtech/cix-linux-main/issues/39) (BIOS 1.4, kernel 7.0, ACPI mode). There the system
  fell back to `rtc-efi` and the clock reset to 2021-10-15 at each power cycle. Closed after the reporter pointed
  Ubuntu's kernel at CIX's driver patch.
- **"Restore AC Power Loss" not acting:** no earlier report found for any CIX P1 board. The Radxa Orion O6
  firmware has a "Restore power after AC loss" option that users mention in
  [geerlingguy/sbc-reviews#62](https://github.com/geerlingguy/sbc-reviews/issues/62), but only as the likely cause
  of odd power-button behavior, not as failing to power the board on.
- **Settings lost at power loss:** on the Radxa Orion O6N, Radxa staff say the firmware is "configured to reset to
  default when RTC power loss is detected"; there, settings that would not stick turned out to be a flat battery
  ([Radxa forum, O6N issues](https://forum.radxa.com/t/o6n-issues-bios-settings-reset-pcie-connectivity/30016)).
  That matches what we see: no battery, no settings.
- **Board not powering on when power is applied:** an Orion O6 thread
  ([Radxa forum](https://forum.radxa.com/t/issues-with-power-on-for-o6/27677)) describes boards that sometimes
  don't respond at all at power-up, put down to USB-C PD negotiation. That is a different symptom: our board powers
  on normally from the button every time.
- **JRTC1 location and polarity:** no earlier write-up found for the Orange Pi 6.

## 20261118 firmware and the full-load crash

On firmware 20261118 the full-load crash reproducer passed 28 of 28 runs with every core at full speed, on both
kernel tracks ([CRASH-ANALYSIS.md](CRASH-ANALYSIS.md#firmware-20261118-2026-112829)), so it appears to fix the
crash; an A-B-A swap is still to do. The README and INSTALL now recommend 20261118 and keep the cpu10-11 2.4 GHz cap
as the fallback for 20261019. The power-loss defect on this page is the same on both versions.
