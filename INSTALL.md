# Installing the open GPU stack on an Orange Pi 6

This guide is for the **Orange Pi 6 (non-Plus)**: a 90x90 mm board with a CIX P1 (CD8180), a Mali-G720 and 2x RTL8125.
The end result runs Armbian userspace on a mainline-based kernel (7.3.8 by default, or 6.18.66 LTS), with the **panthor** GPU driver and Mesa
(**panvk** Vulkan 1.4, **Panfrost** GLES 3.1). It uses no vendor kernel and no closed Mali blobs. Armbian's own
kernel stays installed as an automatic fallback.

Time needed: about half an hour of hands-on work for the firmware and Armbian, then a few minutes for the
kernel: `setup.sh --prebuilt` downloads a ready-made one (about 30 MB). Building it yourself on the board instead
adds 20-60 minutes, unattended.

The path through this guide, from a new board to a running kernel:

1. [update the board firmware](#1-update-the-board-firmware) and [check one setting](#2-firmware-settings)
2. [install Armbian](#3-install-armbian) on the NVMe SSD and [stop GRUB writing UEFI variables](#recommended-stop-grub-writing-uefi-variables)
3. [run `scripts/setup.sh --prebuilt`](#4-run-the-setup-script), reboot and [check it](#5-reboot-and-check)

## 0. What you need
- An Orange Pi 6 (non-Plus) with an NVMe SSD and the official 20 V Type-C PD power supply (the BIOS manual recommends 100 W)
- **Cooling for the SSD:** an M.2 heatsink, or a small fan blowing across it. A bare SSD overheats under heavy disk
  load, and building the kernel on the board is exactly that (see [Known issues](#known-issues))
- A monitor and USB keyboard for the firmware steps (or a 3.3 V USB-serial adapter, see the end of this guide)
- A USB stick (8 GB or more) and another computer to write it: one stick does for the firmware update and for the
  Armbian installer, one after the other
- Wired network (the board has no Wi-Fi), with internet access
- Free space on the SSD: about 3 GB for `setup.sh --prebuilt`, about 20 GB to build the kernel (`setup.sh` checks it)

## 1. Update the board firmware
Use **`opi6_bios_image_20261118`**, the newest. The steps are the same for any version, and also apply to a board
already on 20261019: on my board 20261118 passed 28 of 28 runs of a full-load test that made 20261019 crash in most
runs (see [Known issues](#known-issues)).

Check the version: in firmware setup (press **Esc** or **F2** at power-on) or under Linux, `cat /sys/class/dmi/id/bios_version`.
20261118 reports `v1.0_for_opi6_linux-W47M261118`; anything else, update.

The shipped `OPI6BiosV0.8...` (April 2026) is the one that most needs it. With that firmware's default memory speed (6400 MT/s), my
board logged **1,227 corrected and 1 uncorrectable DDR ECC errors in 3 minutes** of memory stress on stock Armbian, and
reset itself under load. With the 2026-10-19 firmware, the same board ran a **4-hour combined CPU+RAM+GPU stress at
6400 with zero errors** (see `bench/MEMORY-AB-REPORT.md`).

1. Download `opi6_bios_image_20261118.img` (`20261019` at the least) from orangepi.org → Orange Pi 6 → Download → **BIOS**.
   If Google Drive says "quota exceeded", use "Make a copy" and download the copy.
2. The `.img` holds a FAT32 partition with `bios_flash/FlashUpdate.efi` and `bios_flash/bios_v1.0.bin` (the Linux
   build). Write the `.img` to the USB stick as it is (balenaEtcher, Rufus), or copy those two files to any FAT32
   USB stick (7-Zip opens the `.img` on Windows), or to the EFI partition of an installed system
   (`/boot/efi/bios_flash/`).
3. Power on and press **Esc** → **Boot Manager** → **UEFI Shell**.
4. `fs0:` then `ls`. If `bios_flash` isn't listed, try `fs1:`, `fs2:` and so on. Then `cd bios_flash`.
5. `FlashUpdate.efi -f bios_v1.0.bin`. It shows the old and new versions, flashes, and **reboots by itself**.
   Don't cut the power while it runs.

## 2. Firmware settings
In setup (**Esc**): CIX System Manager → Soc Configuration → **Memory Configuration** → **Memory Data Rate**.
- On 20261118, leave it at **`Auto`** (6000 MT/s). That is the setting I tested on it.
- On the 2026-10-19 firmware, `Auto` (6000 MT/s) or `6400` are both fine. I measured no speed difference for CPU, GPU or LLM work.
- If you're stuck on V0.8, set **5500 MT/s**. That was error-free on my board.

Save & Exit with **F10**, then **Y**, and let the board boot.

**No RTC battery?** The board ships without one. Then every power loss resets the time and these settings (memory
speed goes back to `Auto`, 6000). The board has a 2-pin 1.0 mm **JRTC1** header on the front edge with no holder,
and it doesn't charge the cell: fit a plain **CR2032** with an SH1.0 (JST 1.0 mm) 2-pin lead, **+ on the left pin**
(front edge toward you). Then set the clock once in the UEFI shell (`date MM/DD/YYYY`, `time HH:MM:SS`, UTC). Since v2026.11.29
the kernel also reads and sets the RTC from Linux (`hwclock`).
Until a battery is fitted, don't cut the power right after saving a setting.

**After a power cut the board stays off** until you press the power button, even with "Restore AC Power Loss" set
to `Power On`: the firmware ignores that setting. See
[bench/RTC-AND-POWER-LOSS.md](bench/RTC-AND-POWER-LOSS.md).

## 3. Install Armbian
Use the generic **Armbian UEFI arm64** image with the Ubuntu 26.04 ("resolute") userspace, from
[armbian.com/uefi-arm64](https://www.armbian.com/uefi-arm64/). I used Armbian 26.8.3; in December 2026 the page
lists 26.11.3. Take the Ubuntu 26.04 "Resolute" **Minimal (CLI)** image in the standard format (an `.img.xz`), not
one of the ISO or cloud (VHD, QCOW2) files, and not a Debian one: this guide is tested on the Ubuntu userspace only.
Armbian now also has an Orange Pi 6 page ([armbian.com/boards/orangepi6](https://armbian.com/boards/orangepi6))
with images of its own. I have not tested this guide on those, so use the generic UEFI arm64 image. Two ways to get
it onto the NVMe SSD:

**With an M.2 NVMe-to-USB adapter (what I did):** take the SSD out, put it in the adapter on another computer, write
the `.img.xz` straight onto the SSD (balenaEtcher, Rufus or `xzcat ... | dd`), and put the SSD back in the board.
Power on and log in: Armbian's first login asks for a root password and then creates a normal user: create one.
`setup.sh` runs as that user and uses `sudo`. Armbian grows the root file system to fill the SSD on that first boot.

**With a USB stick, without taking the SSD out:**

1. Write the `.img.xz` to the USB stick on another computer (balenaEtcher, Rufus or `xzcat ... | dd`).
2. Plug the stick into the board, power on, press **Esc** → **Boot Manager** and pick the USB stick.
3. Armbian's first login asks for a root password and then creates a normal user: create one. `setup.sh` runs as
   that user and uses `sudo`.
4. Copy the image onto the SSD from the running stick (check the SSD's name first with `lsblk`; this erases it):
   ```bash
   curl -fLO <the same .img.xz link you downloaded>
   xzcat Armbian_*.img.xz | sudo dd of=/dev/nvme0n1 bs=4M conv=fsync status=progress
   sudo poweroff
   ```
5. **Take the USB stick out** (the stick and the SSD now hold file systems with the same UUID, and with both in,
   Linux may mount the wrong one), power on, and log in on the SSD. Armbian grows the root file system to fill the
   SSD on that first boot, and asks for the passwords and user again.

The board should now be on the wired network (DHCP). Armbian starts an SSH server, so from here on you can also work
over SSH.

Keep `/boot` on the root file system, as the image has it: the sky1 kernel's GRUB entries need that (a separate
`/boot` partition is refused, see [How the fallback works](#how-the-fallback-works)).

### Recommended: stop GRUB writing UEFI variables

Don't skip this: the boot checklist that `setup.sh` offers before the reboot (`scripts/preflight-boot.sh`) refuses
to reboot until every GRUB entry has `efi=noruntime` and `update_nvram` is false.
Do this right after installing Armbian, before the first `apt upgrade`, which can upgrade GRUB's package and with it
rewrite the firmware's boot entries. The firmware lives in one soldered SPI flash with no recovery mode, and its UEFI
variables are stored in that same flash, so every variable write is a small risk ([docs/UEFI-NVRAM.md](docs/UEFI-NVRAM.md)).
The sky1 kernel's entries already boot with `efi=noruntime`. These two steps do the same for Armbian's own kernel and
stop GRUB package upgrades from rewriting the boot entries:

```bash
echo 'grub-efi-arm64 grub2/update_nvram boolean false' | sudo debconf-set-selections
echo 'GRUB_CMDLINE_LINUX="$GRUB_CMDLINE_LINUX efi=noruntime"' | sudo tee /etc/default/grub.d/99-sky1-efi-noruntime.cfg
sudo update-grub
sudo reboot
```

With `update_nvram` false, GRUB's package scripts run `grub-install` with `--no-nvram`. After `update-grub` both
Armbian entries carry `efi=noruntime`. Check it after the reboot: `dmesg` shows "EFI runtime services
will be disabled", `/sys/firmware/efi/efivars` is empty and `efibootmgr` reports that EFI variables are not
supported. That is expected: on the Armbian kernel `efibootmgr`, the EFI RTC and efivars are no longer available.
Boot order and boot entries can still be changed in firmware setup (Esc at power-on). To undo: delete the `.cfg`
file, run `sudo update-grub`, and set the debconf value back to `true`.

Also stop `update-grub` from adding entries for other systems it finds, such as an OS on a plugged-in USB stick
(`os-prober`). Those entries come and go with whatever is plugged in, carry none of the options above, and on my
board one made the boot checklist (`scripts/preflight-boot.sh`) refuse the next boot:

```bash
echo 'GRUB_DISABLE_OS_PROBER=true' | sudo tee /etc/default/grub.d/99-sky1-no-os-prober.cfg
sudo update-grub
```

## 4. Run the setup script
From Armbian, as your normal user (not root):
```bash
sudo apt-get update
sudo apt-get install -y git
git clone https://github.com/jbuck2005/orangepi6 ~/orangepi6
cd ~/orangepi6
scripts/setup.sh --prebuilt
```
`--prebuilt` downloads the ready-to-run kernel of the release named in `kernel.conf` (now v2026.12.11, Linux 7.3.8)
from this repo's GitHub Releases. It is built by exactly the process below, its SHA-256 is checked against the
release's `SHA256SUMS`, and the matching patched kernel source is published next to it. The script checks the board
and firmware, installs the packages it needs and Mesa from the Ubuntu archive, installs the kernel into
`/boot/sky1/` and makes it the GRUB default. It asks for your `sudo` password at the start.

**Build it yourself instead?** `scripts/setup.sh` without `--prebuilt` makes the same kernel on the board: it
fetches Linux 7.3.8 (the version in `kernel.conf`) from kernel.org (and checks its signature: it must be valid and
made by Greg Kroah-Hartman's release key, or Linus Torvalds' for a first X.Y release; both fingerprints are pinned
in `kernel.conf`), applies this repo's port
of the Sky1 patches and its non-Plus device tree, and builds the kernel (`-j6`, 20 minutes to an hour). It then
installs the kernel into `/boot/sky1/` and makes it the GRUB default. Cool the SSD first (see [What you
need](#0-what-you-need)).

Either way, every step is checked, and the script stops with a clear message on the first failure.
Re-running it skips a step only when it is done for the same inputs: `source` and `build` run again if the patches,
`kernel.conf` or the device tree changed, and `stage` and `default` if the kernel changed (`FORCE=1` redoes a step
anyway). On a board that already has a sky1 kernel installed, name the track when re-running
(`KERNEL_TRACK=7 scripts/setup.sh`, or `KERNEL_TRACK=6.18`); without it the script stops rather than guess. Only
`setup.sh check` and `setup.sh npu` work without it.

**Prefer packages?** The same kernel (and the NPU library) also comes as `.deb` packages that install with
`sudo apt install ./orangepi6-kernel-7_*_arm64.deb`, and upgrade and remove like any other package. No clone of this
repo is needed for that. See [docs/packages.md](docs/packages.md).

## 5. Reboot and check
```bash
sudo reboot
cd ~/orangepi6
uname -r                      # 7.3.8-sky1 (6.18.66-sky1 on the LTS track)
scripts/setup.sh check        # panthor, /dev/dri/renderD128, Vulkan = panvk, GLES = Panfrost, NPU driver
scripts/gpu-test.sh           # optional: vulkaninfo, glmark2, vkmark; asks for sudo to read the kernel log
```
At the end `setup.sh` prints a checked reboot, `sudo SERIAL_CAPTURE=none NETCONSOLE=none scripts/preflight-boot.sh
--reboot`: it runs the boot checklist ([docs/BOOT-PREFLIGHT.md](docs/BOOT-PREFLIGHT.md)) and reboots only if it
passes. Without a serial adapter or a log host, those two settings are right; a plain `sudo reboot` also works.

If `uname -r` shows Armbian's own kernel instead, the sky1 boot did not come up and GRUB fell back to Armbian
([How the fallback works](#how-the-fallback-works)); `sudo scripts/install.sh bootlog` shows how far it got, and
[Posting logs](#posting-logs) says what to send when you report it.

### Optional: kernel 6.18.66 LTS instead of 7.3.8
The repo has two kernel tracks (see `kernel.conf`). **Kernel 7 is the default** (since v2026.11.24): kernel.org 7.3.8
with this repo's forward port of the Sky1 patches (`patches/7.3/`). **6.18.66 LTS** is the long-tested alternative,
with the same GPU and NPU support (see `docs/KERNEL-7.md` for how they compare). It is frozen at 6.18.66 since
2026-12-07: it gets no more fixes, and it lacks two resume fixes that kernel 7 has (see
[Known issues in the README](README.md#known-issues)). To install 6.18.66, put
`KERNEL_TRACK=6.18` in front of the setup command:
```bash
KERNEL_TRACK=6.18 scripts/setup.sh --prebuilt  # or KERNEL_TRACK=6.18 scripts/setup.sh to build it
sudo reboot
scripts/setup.sh check                         # uses the installed track; no prefix needed
```
Only one sky1 kernel is installed at a time; Armbian's kernel stays entry 0 either way. Once a kernel is installed,
every `setup.sh` step except `check` and `npu` needs the track named again (`KERNEL_TRACK=7` or `KERNEL_TRACK=6.18`);
without it the script stops rather than guess, so a board set up on 6.18.66 is never switched by surprise. To switch an installed board between the tracks, boot Armbian's kernel, then run
`FORCE=1 KERNEL_TRACK=7 scripts/setup.sh --prebuilt` (or `KERNEL_TRACK=6.18` to go back), reboot, and run
`scripts/setup.sh check`. Both kernels have display output (HDMI tested) and USB since v2026.11.29; the
v2026.11.25 7.3.5 kernel had neither.

### Optional: the NPU
Kernels built from this repo carry CIX's 6.2.0 NPU driver. On the sky1 boot, `scripts/setup.sh npu` builds and
installs Arm China's open NPU library (`libaipudrv` 4.1.0, into `/usr/local`) and `npu-run`, and prints what the NPU
reports. The NPU's device node `/dev/aipu` belongs to the `render` group (mode 0660): add yourself once with
`sudo usermod -aG render "$USER"` and log in again, or use `sudo npu-run`. Compiled models come from CIX's model hub; see [docs/npu.md](docs/npu.md). No firmware is needed. Releases
v2026.12.11, v2026.12.08, v2026.12.07, v2026.12.02, v2026.12.01, v2026.11.29 and v2026.11.25 (both tracks), v2026.11.24 (7.3.5) and v2026.11.22.1 and v2026.11.23 (6.18.64) have it; the earlier releases, including the 7.3.5
pre-release v2026.11.22, have the older driver, which the library does not work with.

### Other boards
The kernel carries the device tree of the Orange Pi 6 (non-Plus) and becomes the default boot, so every way of
installing it checks the board first: `setup.sh` (preflight), `install.sh stage` and `install.sh default` (also when
run on their own) and the `.deb` (preinst). The check is DMI board name `CIX Board` plus at least one RTL8125 network
port on PCI; the Plus fails the second part. `SKY1_FORCE=1` in the environment skips the check
(`SKY1_FORCE=1 scripts/setup.sh stage`, `sudo SKY1_FORCE=1 apt install ./orangepi6-kernel-...deb`). It is meant for
image builds in a chroot, and for an Orange Pi 6 whose network ports are missing from PCI after a failed link
training (see Known issues); on any other board the kernel may not boot.

## How the fallback works
- Armbian's kernel stays entry 0 in GRUB. The sky1 kernel lives separately in `/boot/sky1/`, so Armbian kernel
  updates don't touch it.
- GRUB marks every sky1 boot as pending (`sky1_pending=1` in grubenv), and `sky1-boot-confirm.service` clears the
  mark once the system is up. If GRUB finds the mark still set (a hang, panic or power loss before boot finished),
  it boots **Armbian** instead and sets `sky1_failed=1`. Armbian then stays the default until you run
  `sudo WORK=~/sky1-build scripts/install.sh default` again (installed from the `.deb`:
  `sudo orangepi6-install default`; the package's wrapper takes the same commands as `install.sh`).
- What "confirmed" means, and does not: the mark is cleared when userspace has started and the local filesystems
  are mounted (`sky1-boot-confirm.service` runs after `local-fs.target`). It does not mean the network, the display,
  SSH or anything later works. A sky1 boot that reaches that point and then has no network stays the default; on a
  headless board you then need the serial console, a monitor and keyboard, or the GRUB menu (pick Armbian) to get
  back in. Test a new kernel once with a way in before relying on it remotely.
- A kernel or initrd GRUB cannot load at all (file missing or unreadable) also leads to Armbian: the entry checks
  both, sets `sky1_failed=1` and loads the menu again, whose default is then entry 0. `stage` builds the new initrd
  first and then replaces the kernel, initrd, DTB, `.config` and `kernel.release` together, each by rename, so a
  failed initramfs build or a full disk leaves the old set whole (a failed initramfs build used to leave the new
  kernel with the old initrd under the default entry), and a power cut leaves old or new files, never truncated
  ones; `grub.cfg` is replaced by rename too. Run by hand, `stage` needs the track after `sudo`
  (`sudo KERNEL_TRACK=7 WORK=$HOME/sky1-build scripts/install.sh stage`; sudo drops variables set before it), and
  every `install.sh` command that reads the build folder only takes a tree made for that track.
- `/boot` must be on the root filesystem (Armbian's default). With a separate `/boot` partition `stage`, `default`
  and `arm` refuse: the entries load `/boot/sky1/...` from the root filesystem.
- `sudo scripts/install.sh undefault` makes Armbian the default for good.
- To test the fallback: `sudo systemctl disable sky1-boot-confirm sky1-boot-report`, then reboot twice. The first
  boot comes up on sky1 with `sky1_pending=1` left set, and the second falls back to Armbian with `sky1_failed=1`.
  Then `sudo systemctl enable sky1-boot-confirm sky1-boot-report` and run
  `sudo WORK=$HOME/sky1-build scripts/install.sh default` again.
  (`systemctl mask` does not work here: the units are real files in `/etc/systemd/system`, so mask reports
  "File ... already exists".)
- `sudo scripts/install.sh bootlog` shows the GRUB markers and the raw early-boot log of the last sky1 boot.
  The log lives in `/var/lib/sky1/bootlog.bin`, which the initramfs writes straight to the disk. Leave that file
  alone (it is marked immutable): the logger only writes where it finds the file's header, so after the file was
  deleted or moved, or the root filesystem was resized or copied to another disk, there is no boot log until
  `sudo KERNEL_TRACK=7 WORK=$HOME/sky1-build scripts/install.sh stage` (`KERNEL_TRACK=6.18` on the 6.18 track) has
  run again (`install.sh verify` reports it).

### Posting logs
When you report a problem, these help: `sudo scripts/install.sh bootlog`, `/var/log/sky1-boot-report.txt` and
`sudo dmesg`. They are readable by root and the `adm` group only, because they identify your machine and network:
the kernel command line (root filesystem UUID), the network ports' MAC
addresses, and serial numbers (NVMe, DMI) in the kernel log. Before posting them in public (an issue, a forum),
replace MAC addresses, UUIDs, IP addresses and serial numbers, e.g.:

    sed -E 's/([0-9a-f]{2}:){5}[0-9a-f]{2}/xx:xx:xx:xx:xx:xx/gi; s/[0-9a-f]{8}-([0-9a-f]{4}-){3}[0-9a-f]{12}/UUID/gi; s/([0-9]{1,3}\.){3}[0-9]{1,3}/x.x.x.x/g' log.txt

and look through the result for serial numbers and host names.

## Known issues
- **Network ports missing after a reboot (fixed by the `r8169` default):** with Realtek's `r8125` driver
  (`NIC_DRIVER=r8125` builds), every warm reboot from the sky1 kernel makes the firmware fail PCIe link training for
  the RTL8125s (`ip -br link` shows only `lo`; the serial console shows `Root Port 2/3: Link Up Fail,Ltssm State:40C80`).
  The state `r8125` sets in the chip when it loads survives the reset. The sky1 kernel now uses `r8169`, which
  doesn't do this. A second warm reboot usually recovers; otherwise cut the power for about 30 s. To automate that, put the board on a smart plug with a local HTTP API (Shelly Gen2+/Gen3
  with its cloud switched off, or a Tasmota plug) and run `tools/plug-watch.ps1` on the PC that logs the serial
  console: it power-cycles the board when the firmware reports the failure (at most 3 times an hour), and
  `-Once` does a cycle by hand. `tools/plug-powercycle.sh` does a single cycle from Linux (the token is passed to
  `curl` on stdin, not on its command line, and if the script is killed or its ssh session drops while the plug is
  off, it turns the plug back on before exiting). The plug's address
  and password live in a JSON file outside the repo. With **Home Assistant** (any plug HA can switch), create a long-lived
  access token and use `{"type":"homeassistant","url":"http://<ha>:8123","entity":"switch.<plug>","token_file":"<file>"}`
  (the file holds just the token, chmod 600; or add `"token_var":"HA_TOKEN"` to read one variable from an env file;
  both `plug-watch.ps1` and `plug-powercycle.sh` read these keys, and a `"token"` in the JSON itself still works):
  the watcher calls `switch.turn_off`, waits 30 s, then `switch.turn_on`, retrying for up to 10 minutes and
  logging loudly if the plug doesn't come back on. **This does not work on the current firmware:** the board
  stays off after the plug comes back on, even with an RTC battery and "Restore AC Power Loss = Power On", so
  someone has to press the power button ([bench/RTC-AND-POWER-LOSS.md](bench/RTC-AND-POWER-LOSS.md)). (`scripts/nic-power.sh`, which switches the NIC rails
  through GPIO038/039, is experimental: it froze the board under Armbian.)
- **Heavy full-chip load can corrupt memory (firmware 20261019; appears fixed by 20261118).** On firmware
  `20261118` this load passed 28 of 28 runs at full speed on both kernels (not confirmed by swapping back to
  20261019), so update the firmware first; the caps below are the fallback for 20261019. Rebuilding every module of a large kernel tree (each post-processed
  by `pahole`) on all 12 cores at full speed makes build tools crash, and sometimes the kernel, within minutes (2 to 5
  of 5 runs failed, on both kernels and on Armbian's stock kernel). On my board it comes from one big A720 pair, cpu10-11
  (rated 2.5 GHz), which lacks margin under this load: capped at 2.4 GHz with every other core at full speed
  (cpu0-1 at 2.6 GHz), 64 of 65 runs at that cap were clean on the two kernels (the one failure was a build-tool
  crash on 6.18, with no kernel crash), while at 2.45 GHz and above it failed 10 of 15. Ordinary use, my own kernel builds and `stress-ng` don't trigger it. If you hit
  unexplained crashes under such load, cap that pair until the next boot (same command on both kernel tracks; it
  names CPUs, not cpufreq policies):
  `echo 2400000 | sudo tee /sys/devices/system/cpu/cpu{10,11}/cpufreq/scaling_max_freq`.
  Check it with `cat /sys/devices/system/cpu/cpu10/cpufreq/scaling_max_freq`. Other boards may differ. For no failures at
  all under this load, cap all four big cores (`cpu{0,1,10,11}`) at 2.2 GHz instead.
  Details: [bench/CRASH-ANALYSIS.md](bench/CRASH-ANALYSIS.md).
- **Cool the NVMe SSD.** On a bare board the M.2 slot gets no airflow. Under heavy disk load (a full kernel build)
  the controller of a heatsink-less SSD reached 97-100 C on my board, and I saw a hang and a kernel panic during
  such builds. With a small fan blowing across the SSD it stayed around 50 C and an 8-hour build-and-memory-stress
  run passed. Fan speed matters: at 5 V (with a heatsink) the controller still reached 80-84 C under the heaviest
  load; at 7.5 V it idles around 61 C. `nvme smart-log /dev/nvme0` shows the sensors; the composite value can look fine while "Sensor 1"
  (the controller) is far hotter. Fit an M.2 heatsink or give the SSD some airflow.
- **LLMs on the GPU:** llama.cpp's Vulkan backend on panvk generates text at only ~1.7 tok/s, and prompt processing
  fails with `ErrorOutOfDeviceMemory`. Use the CPU for now: Qwen2.5-1.5B Q4 runs at ~124 tok/s for prompts and ~37 tok/s
  for generation, and 7B at ~34/9 tok/s. In a Vulkan build, pass `-dev none`.
- **panvk** is not yet a conformant Vulkan driver. GPU temperature sensors don't read.
- Only with an `r8125` build: that driver can't read the NICs' MAC addresses, so `stage` pins the real MACs from
  Armbian. **Run `stage` from Armbian's kernel** (`setup.sh` checks this).
- **2.5 Gbit/s:** reports put `r8125` ahead of `r8169` at 2.5 Gbit/s (it spreads traffic over several cores). At
  1 Gbit/s `r8169` reaches line rate. If you need full 2.5 G throughput and can live with the reboot issue, build with
  `NIC_DRIVER=r8125`.

## Debug serial console (optional)
The **2x2 "DEBUG" header** sits just below the left network jack. The row nearest the jack is RX (left) and TX
(right), and the far row is GND. It's UART2: 3.3 V, 115200 8N1. Connect adapter TX to board RX and adapter RX to
board TX, and leave the adapter's VCC unconnected. The firmware, GRUB and the sky1 kernel all log there.
`install.sh arm acpi` with `SERIAL=1` arms a one-time test boot that keeps all output on the serial console.
Arming runs the boot checklist ([docs/BOOT-PREFLIGHT.md](docs/BOOT-PREFLIGHT.md)), so say whether the capture is
running: `sudo SERIAL=1 SERIAL_CAPTURE=on KERNEL_TRACK=7 WORK=$HOME/sky1-build scripts/install.sh arm acpi`
(`KERNEL_TRACK=6.18` on the 6.18 track), then reboot with
`sudo SERIAL_CAPTURE=on scripts/preflight-boot.sh --reboot`.
`bench/serial-log.ps1` is a timestamping logger for Windows.

<p>
  <img src="docs/images/debug-header-location.svg" width="600" alt="Orange Pi 6 top side to scale with all connectors: the 2x2 DEBUG header is just below the left network jack, beside the top of the 40-pin header">
  <img src="docs/images/debug-header-pinout.svg" width="600" alt="DEBUG header pinout: RX and TX on the row nearest the jack, GND on the far row; board TX to adapter RXD, board RX to adapter TXD, GND to GND, adapter VCC unconnected">
</p>

## Benchmarks
`bench/` holds the A/B suite (`ab-test.sh`), the combined soak (`soak.sh`) and the results from my board.
