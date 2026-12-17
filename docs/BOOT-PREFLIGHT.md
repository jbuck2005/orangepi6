# Pre-boot and pre-build checklist

Every kernel build and every test boot on my board goes through a written checklist first, run by a script that
refuses to go on when anything fails. Most of my lost board time came from avoidable mistakes in the setup, not from
the kernel: a test entry without `clk_ignore_unused` that hung at 4.6 s and looked like a PCIe bug (2026-12-03, and
the same hang on 2026-11-29), a "kernel 7" release build that built 6.18 (2026-11-29), quick reboot cycles that hung
the firmware (2026-12-01). A person would remember these most of the time; a script remembers them every time.

| When | Run | What happens on a failure |
|---|---|---|
| Before every kernel build | `scripts/03-build.sh` runs `scripts/preflight-build.sh` itself | nothing is built |
| Before a kernel change is pushed | `scripts/preflight-build.sh --both-tracks` | fix it first |
| While configuring a tree | `scripts/02-fetch-patch.sh` checks the config rules below | the tree is not stamped as ready |
| Arming a one-time test boot | `sudo SERIAL_CAPTURE=on KERNEL_TRACK=7 WORK=$HOME/sky1-build scripts/install.sh arm acpi` runs `scripts/preflight-boot.sh` on the armed entry (the variables go after `sudo`, which drops variables set before it; arm stops before changing anything without it) | it is disarmed again |
| Before every reboot into a new or test kernel | `sudo SERIAL_CAPTURE=on scripts/preflight-boot.sh --reboot` | no reboot |
| Checking an entry before arming it (a hand-made one too) | `sudo SERIAL_CAPTURE=on scripts/preflight-boot.sh --entry '<title>'` | fix the entry |

Each check prints one line the moment it is done, numbered, `PASS`, `FAIL`, `WARN` or `INFO`, and the run ends with
`== boot PREFLIGHT PASS` or `FAIL (n failed)`. A `WARN` never stops anything; read it anyway. There is no switch to
skip a check: fix the cause, or state the fact the script can't see (`SERIAL_CAPTURE`, `NETCONSOLE`).

After a test boot is up, the test cases themselves go through `scripts/kcheck.py` (`boot-check`, `selftest`, then
each case between markers): [TEST-RESULT-CHECK.md](TEST-RESULT-CHECK.md).

When a board session posts that a boot is ready, it posts the verdict line with it. The boot check also writes its
report to `/var/log/sky1-preflight/boot-<time>.txt` (root and adm only: it holds the root UUID) and one verdict line to
the kernel log, so it reaches the serial capture and netconsole.

## Boot checklist (`scripts/preflight-boot.sh`)

It reads `grub.cfg` and `grubenv` the way GRUB does, finds the entry that boots next (`next_entry`, else the default),
and checks that entry, the way back, and the board. It changes nothing in GRUB.

**What boots next**
- `grub.cfg` passes `grub-script-check`; `grubenv` is a 1024-byte GRUB environment block.
- The next entry (a title, an id, a number or a `submenu>entry` path) matches exactly one entry.
- `sky1_pending=1` is reported: GRUB would treat the last default boot as failed.

**Kernel, modules and initrd**
- The kernel file exists, and its compiled-in version string is read (plain Image, or gzip, zstd or xz inside a
  vmlinuz). Its `/lib/modules/<release>` has `modules.dep` and `modules.builtin`.
- The initrd exists, and has `lib/modules/<release>`: an initrd made for another kernel is refused.
- `nvme-core`, `nvme` and the root filesystem driver (ext4) are built into the kernel or in the initrd. Armbian's
  kernels have NVMe as a module; without it in the initrd the root disk never appears.
- Device tree: never the Plus DTB (`sky1-orangepi-6-plus.dtb`), anywhere in `grub.cfg`. A DT entry loads
  `sky1-orangepi-6.dtb` (model "Orange Pi 6") with `acpi=off`; an ACPI entry has no `devicetree` line and no
  `acpi=off`.
- The board is an Orange Pi 6 non-Plus (DMI "CIX Board" and an RTL8125 on PCI).
- A kernel config with `EFI_VARS_PSTORE=y` is a warning (then `efi=noruntime` is the only guard).

**Kernel command line**
- Required on every entry: `clk_ignore_unused`, `efi=noruntime`, `console=ttyAMA2,115200`, `ro`, `rootwait`, and
  `root=UUID=` of this root filesystem (only one `root=`).
  - `clk_ignore_unused`: without it `clk_disable_unused()` gates about 250 firmware-owned SCMI clocks (DDR,
    interconnect, CPU PLLs, UART/I2C) at `late_initcall_sync` and the SoC hard-locks with no backtrace, a few seconds
    in. It looks like a PCIe or NVMe failure because those probes are what was running.
  - `efi=noruntime`: Linux never calls the firmware's variable services; the SPI flash is single-copy with no
    recovery ([UEFI-NVRAM.md](UEFI-NVRAM.md)).
  - `console=ttyAMA2,115200`: the debug UART on the DEBUG header. Armbian's `cix-p1.conf` says `ttyAMA0`, which is
    not this board's debug port (a warning when it is there).
- Armbian `cix-p1` kernels (`*-cix-p1*`): also `nowatchdog watchdog_dev.handle_boot_enabled=0`, the rest of the
  family's command line. A hand-made entry copies the family's whole line and only adds debug options
  (`earlycon keep_bootcon loglevel=8 initcall_debug`); it never drops one.
- This repository's kernels (`*-sky1`): also `rootdelay=180`, which the initramfs NVMe probe retry needs.
- Serial evidence on a one-time test boot (a warning on the everyday default boot): the **last** `console=` is
  `ttyAMA2,115200`, so the debug UART is the primary console (`/dev/console`), with `console=tty1` or `tty0` before
  it; `earlycon=pl011,mmio32,0x040d0000` (a bare `earlycon` prints nothing in ACPI mode, there is no SPCR table); and
  `keep_bootcon`. On 2026-12-03 an Armbian edge 7.3.7 test entry had `console=tty1` last: at 0.0176 s the log says
  "legacy console [tty1] enabled" and "bootconsole [pl11] disabled", then the serial capture went silent and the
  board hung with no log. That entry had passed the checklist before this rule.
- `panic=` unset or 0 is a warning: a panic then stops the board instead of rebooting to the way back.
- `quiet` or `loglevel=` on a one-time test boot is a warning: the serial capture would miss most of the boot.
- Diff against the way-back entry (the one known to boot): any parameter it has that the new entry drops is a warning,
  apart from console and debug options; what the new entry adds is listed.

**First boot and the way back**
- `grub.cfg` clears `next_entry` when it uses it, so a one-time boot stays one-time.
- The first boot of a kernel is a one-time entry (`install.sh arm`, or `grub-reboot`), and the default stays on a
  kernel known to boot. A kernel never seen booting on this board as the default is refused. This repository's
  "Sky1 (acpi)" default with its automatic fallback is a warning only (a hang still needs a reset either way).
- The one-time entry is not also the default (no way back otherwise).
- The way-back kernel exists and has booted on this board. One exception, a warning: `install.sh stage` replaces
  `/boot/sky1`, so after staging a test kernel the "Sky1 (acpi)" default boots that same kernel. That is accepted
  when the default's automatic fallback is in `grub.cfg` and entry 0 (Armbian) is a kernel seen booting here: a hang
  then costs up to two resets (back to the Sky1 default, then GRUB falls back to Armbian). With no proven fallback
  behind an untested way back, the boot is refused. "Booted here" means: in
  `/var/lib/sky1/preflight/booted-kernels` (every run records the running kernel once it is up 120 s), running now,
  in a bench logger's per-boot kernel log, or in a persistent journal. A distribution kernel not yet seen is a warning.
- Every GRUB entry, the fallbacks included, has `efi=noruntime`, and `grub2/update_nvram` is false, so GRUB package
  upgrades write no UEFI variables ([INSTALL.md](../INSTALL.md#recommended-stop-grub-writing-uefi-variables)).
  `update-grub` should also run with `GRUB_DISABLE_OS_PROBER=true`: otherwise a plugged-in USB stick with another OS
  adds entries without `efi=noruntime`, and this check refuses the boot (seen 2026-12-06).

**Logging**
- `SERIAL_CAPTURE=on` is the operator saying the serial capture is running and logging (software on the board cannot
  see the PC). Without it the run fails; `SERIAL_CAPTURE=none` (no adapter) is a warning.
- netconsole: a service (`sky1-netcon` or `opi6-netcon`) is enabled for the next boot and a target is sending now.
  `NETCONSOLE=none` when there is no log host (a warning). The new kernel has netconsole (built in or a module).

**The board right now**
- Up at least 120 s: no quick reboot cycles (a 40 s reboot hung the firmware in `BmAfterConsole`, 2026-12-01).
- No reboot cycle running (`tools/reboot-cycle.sh`).
- No build, package install, `mkinitramfs` or stress run in progress: a reboot would kill it mid-run.
- `sync`, then the amount of dirty data (a reset after heavy writes once left every `.ko` zero-length).
- Firmware 20261118 (a warning otherwise); pstore records waiting to be saved (info).
- Reminders it can't check: never cut power during POST (if the firmware hangs, wait at least a minute and note the
  last `[UEFI]` line), and watch a new kernel's first boot to the login prompt.

## Build checklist (`scripts/preflight-build.sh`)

- The track is named (`KERNEL_TRACK=7` or `6.18`), never taken from the build folder.
- `SKY1_COMMIT` pinned in full; strict patching (`ALLOW_FUZZ=1` refused: fuzz once put an `arm_scmi` hunk in the
  wrong place); a repository with local changes is a warning.
- Patches that stay on both tracks until their fixes are fully in mainline Linux: the AER storm guard, the NVMe
  warm-reboot hand-off and its fixes, the shutdown log, `max_host_mem_size_mb`, and the link-trace and link-poll
  diagnostics (7.3 `0097`-`0104`, `0111`, `0113`, `0115`, `0045`, `0049`; 6.18 `post/0050`-`0057`, `0064`, `0066`,
  `0068`, `0003`, `0004`). One missing on either track fails. The list is `PF_KEEP_PATCHES` in
  `scripts/lib-preflight.sh`; take a patch off it only when it is meant to go.
- The tree was made for this track from this checkout's patches (the tree stamp, `scripts/lib-guard.sh`).
- The kernel config: the SoC, its clocks and mailbox in ACPI mode, PCIe with AER, NVMe and ext4 built in, the
  debug UART, the initramfs, pstore in RAM, netconsole with configfs targets, the RTC, the NVMe temperature sensor,
  panthor, the NPU and CPPC; `EFI_VARS_PSTORE` and `EFI_CAPSULE_LOADER` off; on 7.3 the display drivers built in; the
  NIC driver chosen. The list, with why each one is there, is `PF_CONFIG_ALL` in `scripts/lib-preflight.sh`. Both
  v2026.12.02 release configs pass it.
- `make -j6` at most (a full 12-core build hard-crashed the board), and no other build running: one at a time.
- 20 GB free in the build folder (measured on its nearest existing parent when the build has not made it yet); the
  clock synced (a warning).
- Not tied to an interactive terminal (a warning): a dropped ssh session kills a build mid-run. Use tmux or
  `systemd-run`, and never stop a running build.
- On the board itself: the SSD under 70 C before a build starts (warning 75 C, critical 80 C on the Kingston NV3), and
  its fan on.
- `--both-tracks`: needs no `KERNEL_TRACK` (it sets each track from `kernel.conf`). It runs the tree and config
  checks on each track's own tree when one exists in that track's build folder, so a stale tree fails here too. For each track it unpacks kernel.org's source into a scratch
  folder and applies the whole series exactly, the way `02-fetch-patch.sh` does. Each track's build folder is the
  first of `WORK7` / `WORK618`, `$WORK`, `$WORK-<track>`, `~/sky1-build-<track>`, `~/sky1-build` that holds its
  kernel.org tarball (`linux-<KV>.tar.xz`, or `linux-X.Y.tar.xz` for a mainline X.Y.0; 02-fetch-patch.sh downloads and
  checks it), so one folder per track and one shared folder both
  work. A `linux-sky1` checkout at the pinned commit in any of them serves both tracks. Progress every 15 s.

## Test kernels (`SKY1_TEST=1`)

A kernel under test never replaces the release kernel. Built with `SKY1_TEST=1` its release is `<KV>-sky1t`, with
its own `/lib/modules/<KV>-sky1t`, and `install.sh` stages it in `/boot/sky1-test`. The "Sky1 (acpi)" default keeps
booting the release kernel in `/boot/sky1`, a kernel known to boot, so the way back from the test boot is proven in
one step.

```
SKY1_TEST=1 KERNEL_TRACK=7 WORK=~/sky1-build-test-7 scripts/setup.sh source      # its own build folder
SKY1_TEST=1 KERNEL_TRACK=7 WORK=~/sky1-build-test-7 scripts/setup.sh build
sudo SKY1_TEST=1 KERNEL_TRACK=7 WORK=~/sky1-build-test-7 scripts/install.sh stage
sudo SKY1_TEST=1 KERNEL_TRACK=7 WORK=~/sky1-build-test-7 SERIAL_CAPTURE=on scripts/install.sh arm acpi
sudo SERIAL_CAPTURE=on scripts/preflight-boot.sh --reboot
# on the test kernel's boot:
SKY1_TEST=1 KERNEL_TRACK=7 WORK=~/sky1-build-test-7 scripts/setup.sh check
# afterwards, back on the release kernel:
sudo scripts/install.sh disarm; sudo scripts/install.sh unstage-test
```

`unstage-test` also removes a test entry still in GRUB (its snippet, a one-time boot armed for it), so a forgotten or
failed `disarm` doesn't block it. An entry it did not make that boots `/boot/sky1-test` stops it, with nothing removed.

A test kernel is refused by `install.sh default`, by `setup.sh` (except `preflight`, `packages`, `source`, `build`,
and `check` and `npu`, which only read the running system) and by
`package-release.sh`; its tree's stamp differs from a release tree's, so neither is taken for the other.

## Adding a rule

A new way for a build or boot to go wrong gets a check here, in the same change as its fix: the rule in
`scripts/lib-preflight.sh` or the script, a line in this file with why, and a case in `tests/test-preflight-boot.sh`
or `tests/test-preflight-build.sh` that reproduces the mistake and shows it refused.
