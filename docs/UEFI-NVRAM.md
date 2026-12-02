# UEFI variables (NVRAM) and the SPI flash

The board keeps its firmware and its UEFI variables (boot options, setup settings, the firmware's own state) in one
soldered SPI flash chip, with a single copy and no recovery mode. A corrupted variable store or firmware region
leaves the board unable to boot until the chip is reflashed with a 1.8 V programmer. So this repo should never write
UEFI variables, and routine testing should not add needless firmware boots or interrupt the firmware.

This is an audit of the repo (2026-12-01), done while the board was down after a hang in the firmware's boot manager
(`[UEFI] E550 BmAfterConsole`) during a quick reboot test. The flash turned out to be intact: the board booted normally with its firmware unchanged
after hours unplugged (see [bench/NO-POWER-ON.md](../bench/NO-POWER-ON.md)). The audit still stands.

## What this repo writes: no UEFI variables

| Path | What it writes | NVRAM? |
|---|---|---|
| Kernel command line of every sky1 GRUB entry (`cmdline()` in `scripts/install.sh`: default, test and serial entries) | `efi=noruntime`. The kernel logs "EFI runtime services will be disabled." and never calls GetVariable/SetVariable or ResetSystem; reboots go through PSCI. | no |
| Boot confirm (`systemd/sky1-boot-confirm.service`, `sky1-boot-report`, `scripts/grubenv.sh`) | `sky1_pending`/`sky1_failed` in `/boot/grub/grubenv`, a file on the ext4 root disk | no |
| One-shot test boots (`install.sh arm`, `setup.sh`'s `grub-reboot` hint) | `next_entry` in grubenv (what `grub-reboot` does) | no |
| `install.sh default`/`stage`, the kernel .deb's postinst/postrm | `/boot/sky1/`, `/etc/grub.d/` and `update-grub` (writes `grub.cfg` only) | no |
| `tools/reboot-cycle.sh` | its state and log files; reboots with `systemctl reboot` / `reboot -f` | no (but each reboot is a full firmware boot, see below) |
| Crash records (pstore) | ramoops in reserved RAM (`pstore: Registered ramoops as persistent store backend`). The Sky1 configs build `efi_pstore` in (`CONFIG_EFI_VARS_PSTORE=y`), which writes crash dumps into UEFI variables on a panic; `scripts/02-fetch-patch.sh` turns it off, so the kernel has no such backend at all. | no |
| Firmware capsules | The Sky1 configs also have `CONFIG_EFI_CAPSULE_LOADER=y` (`/dev/efi_capsule_loader`, a write path to the firmware itself); `scripts/02-fetch-patch.sh` turns it off. Firmware updates are done from the firmware (`FlashUpdate.efi`). | no |
| `efibootmgr`, `efivar`, `grub-install`, writes under `/sys/firmware/efi/efivars` | none anywhere in the repo | - |

Until v2026.12.01 `efi=noruntime` was the only thing between a panic and an NVRAM write: with the two options above
built in, a boot without that parameter (an entry edited by hand, another boot loader) had `efi_pstore` ready. From
the next release on they are not in the kernel, and `efi=noruntime` stays as the second guard. Check on a running
kernel: `grep -E 'EFI_VARS_PSTORE|EFI_CAPSULE_LOADER' /boot/sky1/config` shows both "is not set". `efivarfs`
(`CONFIG_EFIVAR_FS`) stays built in; with `efi=noruntime` it has no variables to offer.

`tests/test-nvram.sh` checks that the sky1 command line keeps `efi=noruntime`, that `02-fetch-patch.sh` disables
`EFI_VARS_PSTORE` and `EFI_CAPSULE_LOADER`, and that no script calls `efibootmgr`, `efivar` or `grub-install` or
writes efivarfs.

## What can still write the flash (outside this repo)

1. **The firmware itself, at every boot.** EDK II's boot manager (from `BmAfterConsole` on) can rewrite boot options
   (`Boot####`, `BootOrder`) when the set of bootable devices changes, the console variables (`ConOut`, `ConIn`) when
   the console devices change (a monitor attached or removed), and the platform's own variables. Whether CIX's firmware
   writes on every boot is not known; it can be measured read-only (below). Every warm reboot is a full firmware boot,
   so a 50-reboot cycle is 50 runs of this code.
2. **Armbian's kernel (GRUB entry 0, the fallback).** Its entries come from Armbian's `/etc/default/grub` and most
   likely have UEFI runtime services on: `efivarfs` is mounted read-write, and its `efi_pstore` writes crash dumps to
   UEFI variables if it has no ramoops region. Every fallback boot runs it.
3. **Ubuntu's GRUB package upgrades.** `grub-efi-arm64` upgrades run `grub-install`, which rewrites the `ubuntu`/Armbian
   boot entry and `BootOrder` with `efibootmgr` unless the debconf setting `grub2/update_nvram` is false.
4. **Firmware setup (Save & Exit) and `FlashUpdate.efi`.** Expected writes, done by hand.

The writes themselves are rarely the danger; SPI NOR takes about 100,000 erase cycles per sector. The danger is an
erase or write that is cut off: a power cut, a reset press or a watchdog reset while the firmware is writing, or a
firmware bug in reclaiming the variable store when it fills. A reboot from Linux can't interrupt a firmware write
(the firmware isn't running then); a power cut during POST can.

## What I do

- Keep `efi=noruntime` on every sky1 entry (tested), and keep `EFI_VARS_PSTORE` and `EFI_CAPSULE_LOADER` out of the
  kernel config (tested).
- No quick reboot cycles in routine checks. `tools/reboot-cycle.sh` now refuses an uptime under 120 s unless
  `--quick` is given, and under 20 s even with it; use quick cycles only for a test that needs them (the
  boot-confirm race), and keep them short. To stop a cycle: `sudo tools/reboot-cycle.sh stop` (it also stops the
  unit already waiting in this boot); without a login, boot the Armbian entry from the GRUB menu, which ends it.
- Gates count reboots where the rare event needs them; release checks use a few reboots at normal uptime.
- Cut power (plug or button) only when Linux has shut down or the board is already off, never during POST. If the
  firmware hangs, wait at least a minute before cutting power, and note the last `[UEFI]` line in the serial log.
- On Armbian (done on my board 2026-12-02; the step is in [INSTALL.md](../INSTALL.md#recommended-stop-grub-writing-uefi-variables)):
  debconf `grub-efi-arm64 grub2/update_nvram` set to false, so GRUB's package scripts run `grub-install --no-nvram`
  and upgrades stop rewriting boot entries; and `/etc/default/grub.d/99-sky1-efi-noruntime.cfg` with
  `GRUB_CMDLINE_LINUX="$GRUB_CMDLINE_LINUX efi=noruntime"`, then `update-grub`, so both Armbian entries carry
  `efi=noruntime` and the fallback kernel can't write variables either. Test boot of Armbian 6.18.45 passed: "EFI
  runtime services will be disabled", efivars empty, `efibootmgr` unsupported, no failed units. Cost: on the Armbian
  kernel `efibootmgr`, the EFI RTC and efivars are unavailable (firmware setup still works).
- No flash backup: an external programmer is ruled out (the chip is soldered and no firmware work is planned).

## Board checks (read-only, when the board is back)

```
cat /proc/cmdline; dmesg | grep -iE 'EFI runtime|pstore'          # on each kernel: runtime on or off, which pstore
mount | grep efivarfs                                              # Armbian: mounted, and rw or ro
debconf-show grub-efi-arm64 | grep update_nvram
```
Whether the firmware writes variables on every boot, from Armbian's kernel (reading variables is safe):
```
sudo sh -c 'cd /sys/firmware/efi/efivars && for f in *; do printf "%s " "$f"; sha256sum < "$f"; done' > ~/efivars-$(date +%s).txt
```
Run it on two boots a few reboots apart and `diff` the two files: any variable that changed was written by the
firmware (or by Armbian) in between.
