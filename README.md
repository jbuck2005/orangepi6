# orangepi6

An open, low-effort Linux install for the **Orange Pi 6** (standard, non-Plus: 90x90 mm board, CIX P1 / CD8180,
Mali-G720, Zhouyi X2 NPU, 2x RTL8125), on stock Armbian with a mainline-based kernel and open GPU and NPU drivers.
One script takes a fresh Armbian install to a working GPU, NPU and network in a few minutes of hands-on time.

## How this project is built

I built this project with heavy use of an AI assistant, and I want to be upfront about that rather than hide it.

The AI helps me draft patches, review code, hunt bugs, write documentation, and keep a lot of parallel work organized. What it does not do is decide. I orchestrate the whole effort: I direct the work, review every change against how the hardware actually behaves, catch and correct the mistakes it makes, and reject the fixes that look plausible but are wrong. Every kernel 7 patch is tested on my own Orange Pi 6; the 6.18 ports are marked untested. Nothing lands until I've verified it. Every commit is authored, signed, and pushed under my name, and I'm accountable for all of it.

I treat the AI as a fast, tireless pair of hands, not an authority. The engineering judgment, the hardware verification, the security and disclosure decisions, and the final call on what ships are mine. If you find a problem in this repo, it's mine to answer for.

## What works
| | State | How |
|---|---|---|
| CPU, memory, NVMe, both 2.5 GbE ports | working | sky1 kernel, mainline `r8169` for the NICs |
| GPU (Mali-G720) | working, open | mainline `panthor` + Mesa (panvk Vulkan 1.4, Panfrost GLES 3.1) |
| NPU (Zhouyi X2, 3 cores) | working, open | CIX's 6.2.0 driver + Arm China's `libaipudrv` 4.1.0, installed with `setup.sh npu` |
| USB | working | both kernels since v2026.11.29 (the v2026.11.25 7.3.5 kernel had no USB) |
| Display output (HDMI) | working | since v2026.11.29; CIX display drivers; tested with a 1080p monitor on HDMI on 6.18.64 (5 of 5 replugs) and on 7.3.5 (patches `0091`-`0093`). The USB-C DP output is untested |
| Hardware watchdog | working | SBSA watchdog, 10 s timeout: tested on 7.3.8 (2026-12-12), it reset the board about 9 s after it stopped being fed. After the reset it does not report itself as the cause (`WDIOF_CARDRESET` 0) |
| HDMI audio | working | tested on 7.3.7 (2026-12-09): both channels play on the connected HDMI output (ALSA `hw:1,3`); the monitor drops the first second or so of each new stream while it switches audio mode, which is normal |

- **Base OS:** stock Armbian generic **UEFI arm64** image (Ubuntu 26.04 "resolute" userspace) on an NVMe SSD.
- **Kernel (default):** Linux **7.3.11** (long-term) from kernel.org with this repo's forward port of the
  [Sky1-Linux/linux-sky1](https://github.com/Sky1-Linux/linux-sky1) patches ([patches/7.3/](patches/7.3/),
  [docs/KERNEL-7.md](docs/KERNEL-7.md)). It boots in the firmware's **ACPI** mode and matches kernel 6.18 on the GPU,
  the CPU and the NPU. The version is set in [kernel.conf](kernel.conf).
- **Kernel 6.18 LTS (alternative):** Linux **6.18.71** from kernel.org plus the Sky1-Linux patches (commit `57e018a`, pinned in full in `kernel.conf`;
  the 8 that needed rebasing for 6.18.71, and my own fixes, are in [patches/6.18.71/](patches/6.18.71/)). The
  longest-tested kernel; install it with `KERNEL_TRACK=6.18`. It follows the 6.18 stable
  releases, and kernel 7 fixes are ported to it one at a time, each after its own board test.
- **GPU:** mainline **panthor**, with Mesa from Ubuntu 26.04: **panvk** (Vulkan 1.4) and **Panfrost** (GLES 3.1).
  No CIX vendor kernel and no closed Mali (`mali_kbase` / `libmali`) stack.
- **NPU:** CIX's open **6.2.0** `armchina-npu` driver (replacing the old one in the Sky1 series, on both kernels) and
  Arm China's open user library **`libaipudrv` 4.1.0**. No firmware is needed. Models are precompiled `.cix` graphs
  from CIX's model hub; the model compiler is closed and x86-only, and only needed for your own models.
  See [docs/npu.md](docs/npu.md).
- **Safe by default:** Armbian's own kernel stays installed as GRUB entry 0 and as an automatic fallback.
- **Releases:** see [below](#releases); `setup.sh --prebuilt` installs the latest one.
- **CIX's fixes:** since v2026.11.29 both tracks carry every applicable patch from cixtech/cix-linux-main (USB host
  on kernel 7, the RTC in Linux, watchdog, SCMI timeout, suspend, thermal, and the display drivers with HDMI tested
  on both kernels). See [HISTORY.md](HISTORY.md) (2026-11-28 and 2026-11-29).

This repo is for the **standard Orange Pi 6 only**. Don't use the Plus device tree (`sky1-orangepi-6-plus.dtb`) on it.

## Quick start
The full guide, with every firmware step, is [INSTALL.md](INSTALL.md). In short:

1. **Update the board firmware** to `opi6_bios_image_20261118` (the newest; `20261019` is the minimum) if it
   shipped with V0.8 or 20261019. See [Firmware and BIOS](#firmware-and-bios).
2. **Install Armbian** (the generic [UEFI arm64](https://www.armbian.com/uefi-arm64/) image, Ubuntu 26.04) on the
   NVMe, boot it, create a normal user and get on the wired network. Then, before the first `apt upgrade`,
   [stop GRUB writing UEFI variables](INSTALL.md#recommended-stop-grub-writing-uefi-variables) (three commands).
3. **Run the setup script** from Armbian, as your normal user:
   ```bash
   sudo apt-get update && sudo apt-get install -y git
   git clone https://github.com/jbuck2005/orangepi6 ~/orangepi6 && cd ~/orangepi6
   scripts/setup.sh --prebuilt     # or scripts/setup.sh to build from source (20-60 min on the board)
   sudo reboot
   cd ~/orangepi6 && uname -r      # 7.3.11-sky1
   scripts/setup.sh check          # panthor, /dev/dri/renderD128, Vulkan = panvk, GLES = Panfrost, NPU driver
   scripts/setup.sh npu            # optional: NPU library and npu-run (built on the board)
   ```

Hands-on time is about half an hour for the firmware and Armbian (steps 1 and 2), then a few minutes for the setup
script ([INSTALL.md](INSTALL.md)). `--prebuilt` downloads the release kernel and checks it against the release's
`SHA256SUMS`; the source path fetches kernel.org 7.3.11, checks its signature against the key fingerprint pinned in `kernel.conf`, patches it strictly (no fuzz) and
builds it on the board. Either way the kernel goes into `/boot/sky1/` and every step is verified (`install.sh verify`).

`setup.sh npu` runs on the sky1 boot: it checks that the NPU driver is 6.2.0, builds and installs `libaipudrv` into
`/usr/local`, installs `npu-run` and prints what the NPU reports (target `X2_1204MP3`, 3 cores). Then fetch a model
from the hub and try it, for example `npu-run bench mobilenet_v2.cix 200`; the commands are in
[docs/npu.md](docs/npu.md#running-a-model).

For the 6.18.71 LTS kernel instead, put `KERNEL_TRACK=6.18` in front of the setup command
(`KERNEL_TRACK=6.18 scripts/setup.sh --prebuilt`, or without `--prebuilt` to build it). `scripts/setup.sh check`
needs no prefix: it uses the installed track. Every other step needs the track named again once a kernel is installed
(`KERNEL_TRACK=7` or `6.18`); without it, `setup.sh` stops instead of guessing. To switch an installed board between
7 and 6.18, boot Armbian's kernel and run `FORCE=1 KERNEL_TRACK=<7|6.18> scripts/setup.sh --prebuilt`.
Only one sky1 kernel is installed at a time.

## Releases
Each release has a prebuilt kernel, its exact patched source and `SHA256SUMS`. Since v2026.11.23 it also has the kernel and the NPU
library as .deb packages (`sudo apt install ./orangepi6-kernel-7_*_arm64.deb`, see [docs/packages.md](docs/packages.md)).

| Release | Kernel | NPU | State |
|---|---|---|---|
| [v2026.12.28](../../releases/tag/v2026.12.28) | 7.3.11 and 6.18.71 LTS | 6.2.0 driver | **Latest**: kernel 7 moved to 7.3.11 and 6.18 to 6.18.71, with fixes from logs, reviews and static analysis in the display, RTC, GPU, NPU, PCIe, USB, audio and other CIX drivers; the NPU's clock can be set on its own; a USB 3 device in the USB-C port runs at 5 Gb/s with the plug reversed too; what `setup.sh --prebuilt` installs; also as .deb packages |
| [v2026.12.11](../../releases/tag/v2026.12.11) | 7.3.8 and 6.18.66 LTS | 6.2.0 driver | superseded by v2026.12.28: HDMI comes back after a deep suspend (7.3.8), no RTC tick aborting a suspend, the PCIe PHY's unset return fixed, quieter CIX drivers on the serial console; 6.18.66 unchanged (frozen); also as .deb packages |
| [v2026.12.08](../../releases/tag/v2026.12.08) | 7.3.8 and 6.18.66 LTS | 6.2.0 driver | superseded by v2026.12.11: kernel 7 bumped to 7.3.8 (6.18 frozen at 6.18.66), no reboot panic with a USB stick, USB back at once after a resume, no network gap after a resume, a clean NVMe shutdown on a reboot after a resume (7.3.8); also as .deb packages |
| [v2026.12.07](../../releases/tag/v2026.12.07) | 7.3.7 and 6.18.66 LTS | 6.2.0 driver | superseded by v2026.12.08: deep suspend (suspend to RAM) works on both kernels, kernel hardening on both tracks (about 2.5-2.8% slower, `HARDENING=speed` gives it back), SCMI clocks kept on under ACPI, a separate test-kernel slot, checklists before every build and boot; also as .deb packages |
| [v2026.12.02](../../releases/tag/v2026.12.02) | 7.3.7 and 6.18.66 LTS | 6.2.0 driver | superseded by v2026.12.07: new stable kernels, HDA boot panic fix, quiet empty DisplayPort port, review fixes for the patches and scripts, NPU limited to the `render` group; also as .deb packages |
| [v2026.12.01](../../releases/tag/v2026.12.01) | 7.3.5 and 6.18.64 LTS | 6.2.0 driver | superseded by v2026.12.02: NVMe warm-reboot fix, boot fallback fix after a quick reboot, boot logger stall fix, upstream SIS_UTIL fix on 7.3.5; also as .deb packages |
| [v2026.11.29](../../releases/tag/v2026.11.29) | 7.3.5 and 6.18.64 LTS | 6.2.0 driver | superseded by v2026.12.01: CIX's fixes, USB on 7.3.5, RTC in Linux, HDMI on both kernels; also as .deb packages |
| [v2026.11.25](../../releases/tag/v2026.11.25) | 7.3.5 and 6.18.64 LTS | 6.2.0 driver | superseded by v2026.11.29 (its 7.3.5 has no USB and no display) |
| [v2026.11.24](../../releases/tag/v2026.11.24) | 7.3.5 | 6.2.0 driver | superseded by v2026.11.25 |
| [v2026.11.23](../../releases/tag/v2026.11.23) | 6.18.64 LTS | 6.2.0 driver | superseded by v2026.11.25 |
| [v2026.11.22.1](../../releases/tag/v2026.11.22.1) | 6.18.64 LTS | 6.2.0 driver | the same kernel, without packages |
| [v2026.11.22](../../releases/tag/v2026.11.22) | 7.3.5 | old driver (`setup.sh npu` refuses it) | pre-release, superseded by v2026.11.24 |
| v2026.11.19.1, v2026.11.19 | 6.18.64, 6.18.14 | old driver | superseded |

## Building for distribution
Every release asset is made on the board from a normal build, per track, from one clean commit. The full procedure
and every check it makes are in [docs/RELEASE-PROCESS.md](docs/RELEASE-PROCESS.md); in short:

```bash
# 1. per track, in its own folder: build from source (kernel.org signature checked, strict patching) and package
export KERNEL_TRACK=7 WORK=~/sky1-build-7      # then the same with KERNEL_TRACK=6.18 WORK=~/sky1-build-6.18
scripts/setup.sh preflight && scripts/setup.sh packages && scripts/setup.sh source && scripts/setup.sh build
scripts/package-release.sh v2026.12.28         # into $WORK/release-<track>/; NPU_DEB=0 for the 6.18 track
# 2. combine both tracks and check every asset before upload; after publishing, check the published release
scripts/assemble-release.sh v2026.12.28 ~/release-v2026.12.28 ~/sky1-build-7/release-7 ~/sky1-build-6.18/release-6.18
scripts/verify-release.sh --download v2026.12.28
```

`package-release.sh` refuses to package unless the track is named, the tree was built for it by `setup.sh` from the
current patches, and the checkout is clean and at the commit the tree was made from. It checks that the shipped
source is the one that was built, then calls `scripts/package-deb.sh`, which writes:

| File | What |
|---|---|
| `sky1-kernel-<release>-<tag>-arm64.tar.xz` | Image, non-Plus DTB, `.config`, modules (what `setup.sh --prebuilt` installs) |
| `linux-<release>-<tag>-source.tar.xz` | the exact patched source that was built |
| `orangepi6-kernel-7_<kernel>-<tag>-<rev>_arm64.deb` (or `-6.18`) | the same kernel as a package for `apt install` |
| `orangepi6-npu_4.1.0-<tag>-<rev>_arm64.deb` | Arm China's open NPU library, headers and `npu-run`, built on the board |
| `SHA256SUMS` | checksums of all of the above |

The packages can also be made on their own:

```bash
KERNEL_TRACK=7 scripts/package-deb.sh from-release v2026.12.28   # kernel-7 package from a published release tarball
KERNEL_TRACK=6.18 scripts/package-deb.sh from-release v2026.12.28
scripts/package-deb.sh npu v2026.12.28                    # NPU package (on the board, arm64)
sha256sum ~/sky1-build/release/*.deb
```

Package versions are `<kernel>-<tag>-<rev>` (`7.3.5-2026.11.24-1`). `<rev>` is 1 for a tag's first build; a
rebuild of the same tag with changed packaging takes `DEB_REVISION=2`, 3, ... in front of the command, so `apt`
upgrades over it. `from-release` only repacks the published tarball after checking it against the release's `SHA256SUMS`, so it runs
on any Linux machine with `dpkg-deb`. What the packages do when installed: [docs/packages.md](docs/packages.md).

## Firmware and BIOS
Firmware setup opens with **Esc** (or **F2**) at power-on. Check the installed version there or from Linux with
`cat /sys/class/dmi/id/bios_version`. The firmware is a single copy with no recovery mode, so flash only official
images; if a flash fails, see [bench/SPI-FLASH-RECOVERY.md](bench/SPI-FLASH-RECOVERY.md).

- **Use firmware `opi6_bios_image_20261118`** (`bios_v1.0.bin`, version `v1.0_for_opi6_linux-W47M261118`, from
  orangepi.org > Orange Pi 6 > Download > BIOS), flashed with `FlashUpdate.efi` from the UEFI Shell
  ([INSTALL.md step 1](INSTALL.md#1-update-the-board-firmware)). On my board it passed
  **28 of 28** runs of the full-load crash reproducer with every core at full speed, on both kernel tracks (23 on
  7.3.5, 5 on 6.18.64), where `20261019` failed 2 to 5 of every 5 runs. It appears to fix the
  [full-load crash](#known-issues); not yet proven by a swap back to 20261019 and forward again (A-B-A), so the
  frequency caps stay documented for 20261019. Memory still trains at 6000 MT/s (`Auto`). Details:
  [bench/CRASH-ANALYSIS.md](bench/CRASH-ANALYSIS.md#firmware-20261118-2026-11-2829).
- `opi6_bios_image_20261019` is the minimum. The shipped **V0.8** firmware (April 2026) was unstable at its default
  6400 MT/s: 1,227 corrected and 1 uncorrectable DDR ECC errors in 3 minutes of stress, and resets under load.
- **Memory speed:** Esc > **CIX System Manager** > **Soc Configuration** > **Memory Configuration** >
  **Memory Data Rate**. On the 2026-10-19 firmware, `Auto` (6000 MT/s) and `6400` both passed 1 h of combined
  build + `stress-ng` load on 6.18.64 with 0 ECC errors and 0 resets (and an earlier 4 h CPU+RAM+GPU soak at 6400).
  I measured no speed difference for CPU, GPU or LLM work. If you're stuck on V0.8, use 5500.
- Then **Save & Exit** (F10, then Y) and let the board boot. Don't cut the power right after changing a setting:
  without an RTC battery (below), a power cut loses it.
- On both firmware versions the "Restore AC Power Loss" setting has no effect ([bench/RTC-AND-POWER-LOSS.md](bench/RTC-AND-POWER-LOSS.md)).

## RTC battery and power loss
The board ships **without an RTC battery**, so every AC power loss resets the time and the firmware settings
(memory speed goes back to `Auto`, 6000).

The board has a 2-pin **1.0 mm JRTC1** header on the front edge (left of the corner hole by the power key) with no
battery holder, and the circuit does **not** charge the cell (it's diode-fed). Fit a plain **CR2032** with an
**SH1.0** (JST 1.0 mm) 2-pin lead: with the front edge toward you, **+ is the left pin** (heatsink side). Don't use a
rechargeable cell. With a battery the time and settings survive a power cut. Set the clock once in the UEFI shell
(`date`, `time`). Since v2026.11.29 Linux also has the RTC (`rtc0`, `hwclock`, the clock set from it at boot,
both kernels).

**The board does not power itself on when power returns**, even with "Restore AC Power Loss = Power On" set and
kept (firmware 20261019 and 20261118): press the power button. So a smart-plug power cycle can't restart a hung
board on its own (reported as [cixtech/bios#9](https://github.com/cixtech/bios/issues/9)). Details, diagrams and the hold-over test: [bench/RTC-AND-POWER-LOSS.md](bench/RTC-AND-POWER-LOSS.md).

## Hardware notes
- **Network:** both RTL8125B 2.5 GbE ports use the mainline `r8169` driver, built into the sky1 kernel (as in
  Armbian's kernel), with the `rtl_nic/rtl8125b-2.fw` firmware from linux-firmware. Realtek's own `r8125` is still
  available (`NIC_DRIVER=r8125` for `02-fetch-patch.sh`), but with it every warm reboot loses both ports until a
  power cut, and it can't read the MACs in ACPI mode (`stage` then pins them with `.link` files). Trade-off:
  reports put `r8125` ahead at 2.5 Gbit/s (it spreads traffic over several cores); at 1 Gbit/s `r8169` reaches line
  rate (941 Mbit/s each way on my board). Full write-up: [docs/nic-r8125-vs-r8169.md](docs/nic-r8125-vs-r8169.md).
- **NVMe / PCIe:** the Sky1 PCIe driver could hit an **AER interrupt storm** on the NVMe root port (`sky1-pcie.2`)
  right after PHY bring-up, which caused silent resets under load. `post/0003` and `post/0004` fix it (spurious
  interrupts return `IRQ_NONE`, the line is disabled after 64 in a row, and latched local errors are cleared).
- **Cool the NVMe SSD.** The M.2 slot gets no airflow on a bare board. The controller of a heatsink-less SSD reached
  97-100 C during full kernel builds on my board, and that is when I saw a hang and a panic. With a small fan on the
  SSD, an 8.4 h run of 15 full builds and 14 `stress-ng` rounds at 6000 MT/s passed. Fit an M.2 heatsink or airflow.
  Fan speed matters: with a heatsink and a small fan at 5 V the controller still reached 80-84 C under the crash
  reproducer; at 7.5 V it idles around 61 C. A closed metal case with no fan gave 81-82 C, so a case needs a fan too.
- **Think twice before re-pasting the SoC.** The stock cooler sits on fixed screw pillars with no springs, so the gap
  is fixed and the thick factory paste fills it. On my board a thin Kryonaut layer spiked to 81 C within seconds, and
  a larger blob still ran 6-9 C hotter under load than the factory paste. Arctic MX-7 as a centre blob plus a ring
  around the edge (full coverage, thick layer) came within 0.3-1.8 C of the factory paste, but did not beat it
  ([bench/REPASTE-AB.md](bench/REPASTE-AB.md)).
- **Blue LED only, will not start:** once (2026-12-01) my board stopped powering on after a warm reboot: standby
  LED only, no output on the debug UART, the button and a 1-minute drain did nothing. It came back after about 9 hours
  unplugged with the firmware intact, so leave the board unplugged for several hours before treating it as dead. See
  [bench/NO-POWER-ON.md](bench/NO-POWER-ON.md).
- **NPU:** Arm China Zhouyi X2 (architecture v3), ACPI device `CIXH4000`, 3 cores behind the SMMU, `/dev/aipu`.
- **Power draw at the wall** (including the supply): ~1 W off, ~17 W idle, 30-36 W under build or stress load.
- **Power supply:** the official 20 V USB-C PD supply (the BIOS manual recommends 100 W).

## Results on my board
| | |
|---|---|
| GPU | panthor 1.5.0, Mali-G720 MC10, CSF firmware v3.13, Mesa 26.0.8 |
| Vulkan (vkpeak) | FP32 1.20 TFLOPS, FP16 2.11 TFLOPS, INT8 dot 4.86 TOPS |
| glmark2-es2-drm (off-screen) | 1591 |
| vkmark (headless) | 3460-3544 (llvmpipe: 741) |
| llama.cpp CPU, Qwen2.5-1.5B Q4_K_M | 124 tok/s prompt, 36.6 tok/s generation |
| llama.cpp CPU, Qwen2.5-7B Q4_K_M | 33.7 / 8.75 tok/s |
| NPU, CIX MobileNetV2 (s8), 6.18.64 | 555-590 runs/s (v2026.11.29, 500-run benches; 631/s in an earlier 200-run bench) |
| NPU, CIX MobileNetV2 (s8), 7.3.5 | 1.44-1.53 ms per run, **655-692 runs/s** (v2026.11.29, 500-run benches; 562/s on earlier builds) |
| Memory stability | firmware 2026-10-19: 0 ECC errors at 5500/6000/6400 MT/s; 1 h load at 6000 and 6400 on 6.18.64 |

Details: [bench/MEMORY-AB-REPORT.md](bench/MEMORY-AB-REPORT.md), [docs/npu.md](docs/npu.md) and [STATUS.md](STATUS.md).

## Known issues
- **A deep suspend can be cut short by the RTC (v2026.12.11 and older; fixed in v2026.12.28):** rare.
  It happened once in 10 `rtcwake` suspends on a test kernel with the same RTC fix (`0149`), which had also passed 90
  of 90; the release's own test was 10 of 10. The log says "rtc-rx8900 ... detected rtc wakeup event". Nothing is
  lost; suspend again. 7.3 `0160` closes the gap (200 of 200 suspends on my board); 6.18.71 has it too.
- **HDMI could stay dark after a deep suspend (v2026.12.08 and older; fixed in v2026.12.11 on kernel 7 and in
  v2026.12.28 on 6.18.71):** HDMI lost
  hot-plug detect at the first resume (7.3 `0150`-`0154`). On older
  releases, use the console over serial or SSH after a resume if the monitor stays dark.
- **Network ports missing after a warm reboot (fixed):** with Realtek's `r8125` driver, every warm reboot from the
  sky1 kernel made the firmware fail PCIe link training for both RTL8125s (`ip -br link` shows only `lo`, even on
  Armbian) until a 30 s power cut. The sky1 kernel now uses `r8169`, which doesn't do this. If you still see it
  (for example after an `r8125` build), a second warm reboot or a power cut recovers.
- **Heavy full-chip load can corrupt memory (firmware 20261019; appears fixed by 20261118).** On firmware
  `20261118` this load passed 28 of 28 runs at full speed on both kernels, so update the firmware first
  ([Firmware and BIOS](#firmware-and-bios)); the caps below are the fallback for 20261019. Rebuilding every module of a large kernel tree (each post-processed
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
- **Shutdown could panic with a busy USB storage device (v2026.12.07 and older; fixed in v2026.12.08):** a reboot
  or a poweroff could panic in `xhci_portsc_readl` and reset the board instead of powering it off. At shutdown the
  Sky1 USB glue gated the controller clocks under a live xHCI root hub (7.3 `0141`, 6.18 `post/0091`).
- **After a suspend and resume (v2026.12.07; fixed in v2026.12.08):** USB took about 25 s to come back (7.3 `0142`,
  6.18 `post/0092`); the network could drop for about 2 minutes (systemd-networkd race; `install.sh` drop-in
  `IgnoreCarrierLoss=15s`); and a warm reboot after a resume counted as an NVMe unsafe shutdown (7.3 `0143`).
- **6.18.66 (v2026.12.11 and older) lacks two resume fixes; fixed in v2026.12.28 on 6.18.71:** a warm reboot after a
  suspend and resume counted as an unsafe shutdown in the NVMe SSD's SMART data, and once in a while the USB host could
  die on a resume ("HC died"; unplug and replug, or reboot).
- **LLMs on the GPU:** llama.cpp on panvk is slow (~1.7 tok/s) and prompt processing fails with
  `ErrorOutOfDeviceMemory`. Use the CPU (`-dev none` in a Vulkan build).
- **panvk** is not yet a conformant Vulkan driver, and the GPU temperature sensors don't read.
- **NPU access is limited to the `render` group (since v2026.12.02):** the NPU driver's ioctls are
  not memory-safe, so `/dev/aipu` is now `root:render 0660` instead of world-writable. Accounts outside `render`
  get "Permission denied": join it with `sudo usermod -aG render <user>` and log in again. Services under their own
  account, containers and new users need the same step; see
  [docs/npu.md](docs/npu.md#access-to-devaipu) for each case.
- **NPU models:** only precompiled graphs from CIX's model hub run without the closed x86 compiler, and the hub has
  no YOLO graphs. Classification has been checked for consistency (same top 5 on both kernels), not yet against
  ImageNet ground truth. CIX's closed `libnoe` and ONNX Runtime provider are not used or shipped.
- **Rare panic in the HDA audio probe (v2026.12.01 and earlier, both tracks; fixed in v2026.12.02):** the firmware's
  HDA DMA region (0xd0700000) is ordinary RAM in the UEFI memory map, and when the kernel image is loaded over it
  the audio probe panics about 9.5 s into the boot. Seen about 1 boot in 9 on a 6.18.66 test build; 6.18.64 never hit
  it in hundreds of boots, as it depends on where the kernel is loaded. v2026.12.02 takes the pool from CMA instead
  (7.3 `0107`, 6.18 `post/0060`).
- **NVMe missing after a warm reboot (rare; v2026.11.29 and earlier; fixed in v2026.12.01):** 3 of about 60 warm reboots on 7.3.5 failed to bring up the NVMe SSD
  (`nvme ... I/O QID 0 timeout, disable controller`, probe error -4). The boot fallback then started Armbian's
  kernel, which found the SSD, so the board came back by itself; `install.sh default` sets the sky1 default again.
  Cause: the firmware boots from the SSD and leaves it running, and the sky1 PCIe driver resets it (PERST#) at
  probe without shutting it down first. Every sky1 boot so far has counted as an unsafe shutdown in the drive's
  SMART data (Armbian's kernel boots add none). About 2% of boots on both tracks then take 17-19 s for the drive to
  come ready, and some of those hang on the host memory buffer command. Fix in PR #71 (shut the drive down cleanly at ACPI
  scan time, before the reset, plus an initramfs retry): passed its final board gate on both kernels on
  2026-12-01: 50 of 50 warm reboots each, the forced retry recovering in about 1 s, and Unsafe Shutdowns flat (an
  early 6.18.64 SMMU stall was fixed by fully quiescing the drive after the hand-off; 135 of 135 clean since). Merged to
  main (`421df9f`) and released in v2026.12.01; upgrade.
- **A reboot soon after a boot can make GRUB fall back to Armbian's kernel next time (v2026.11.29 and earlier, both
  tracks; fixed in v2026.12.01):** the boot confirm clears `sky1_pending` in grubenv, but `grub-editenv` replaces the file by a rename that ext4
  (`commit=120`) may not write to its final place for up to 2 minutes, and GRUB reads the old copy. Ubuntu's own
  `grub-initrd-fallback` service also edits grubenv at the same moment, and the two can collide. `install.sh
  default` sets the sky1 default again. Fixed on main (PR #68: `sky1-grubenv` writes grubenv in place, flushes it
  and checkpoints the journal, and the confirm runs after Ubuntu's services); released in v2026.12.01.
- **Boots can stall for minutes in the initramfs (v2026.11.29 and earlier, both tracks; fixed in v2026.12.01):** the early
  boot logger wrote its raw log area with klibc's `dd`, which reads through the disk to reach `seek=`. With the area
  near the end of a large drive (about 909 GiB into a 1 TB NVMe on my board) that took about 4 minutes per boot.
  Fixed on main (PR #103: the logger uses a busybox `dd` that seeks, and `install.sh verify` times a 1 TiB
  self-test write). On the board the initramfs now finishes in 2.85 s with a fresh log. Released in v2026.12.01.
- **No USB on 7.3.5 kernels before v2026.11.29:** their USB glue never set up the controller roles, so no USB host
  came up on any port. Fixed in v2026.11.29 (7.3 `0061`); upgrade.
- **Kernel 7 (7.3.11, long-term) is the default.** Its proving run on the 7.3.5
  release build: 10 of 10 warm reboots and 3 of 3 cold boots clean, and 8 hours of full kernel builds and `stress-ng --verify`
  with all 16 stress rounds passing and 15 of 16 builds passing. One build failed after 49 s; its log was lost and
  no kernel or memory error was logged, so the cause is not known. A 10 h rerun with per-cycle logs passed 20 of 20
  builds and 19 of 19 stress rounds, and on firmware 20261118 the 7.3.7 release kernel ran 11.7 hours of crash
  hunting with no crash ([STATUS.md](STATUS.md)). 6.18.71 (`KERNEL_TRACK=6.18`) has the longest history. Also:
  - the CIX display drivers are on since v2026.11.29 (patches `0091`-`0093`, HDMI tested); earlier 7.3.5
    releases have no display output;
  - two debug patches (`0050`, `0051`) are still in the series: they add a few log lines on each reboot and a
    register dump if an AER line is ever cut off;
  - the NVMe hand-off's link-trace and link-poll diagnostics (7.3 `0100`/`0101`, 6.18 `post/0053`/`0054`, both
    tracks) log a few `link trace`/`link poll` warnings at each boot; they are harmless and will be dropped later;
  - on v2026.11.29 and earlier, a reboot soon after a boot can fall back to Armbian next time (see the grubenv item
    above; fixed in v2026.12.01).

## Debug serial console
The **2x2 "DEBUG" header** just below the left network jack is UART2: 3.3 V, **115200 8N1**. The row nearest the
jack is RX (left) and TX (right); the far row is GND. Cross TX/RX to a 3.3 V USB-serial adapter and leave its VCC
unconnected. The firmware, GRUB and the sky1 kernel all log there. The firmware has no SPCR table, so serial test
boots (`sudo SERIAL=1 SERIAL_CAPTURE=on KERNEL_TRACK=7 WORK=$HOME/sky1-build scripts/install.sh arm acpi`) use
`earlycon=pl011,mmio32,0x040d0000`.
`bench/serial-log.ps1` is a timestamping logger for Windows. Every board test follows
[bench/TEST-PROCESS.md](bench/TEST-PROCESS.md): boot-persistent loggers, temperatures on the serial console,
pre-flight checks, per-run records and status reports.

<p>
  <img src="docs/images/debug-header-location.svg" width="600" alt="Orange Pi 6 top side to scale with all connectors: the 2x2 DEBUG header is just below the left network jack, beside the top of the 40-pin header">
  <img src="docs/images/debug-header-pinout.svg" width="600" alt="DEBUG header pinout: RX and TX on the row nearest the jack, GND on the far row; board TX to adapter RXD, board RX to adapter TXD, GND to GND, adapter VCC unconnected">
</p>

## Roadmap
- **Phase 1, GPU:** done (2026-11-18), released as v2026.11.19 and v2026.11.19.1.
- **Phase 2, NPU:** done (2026-11-22) on an open stack (CIX's 6.2.0 driver, Arm China's open `libaipudrv` 4.1.0),
  see [docs/npu.md](docs/npu.md). Released in v2026.11.22.1, v2026.11.23, v2026.11.25, v2026.11.29 and v2026.12.01 (6.18.64) and v2026.11.24, v2026.11.25, v2026.11.29 and v2026.12.01 (7.3.5), and in
  v2026.12.02 and v2026.12.07 (6.18.66 and 7.3.7), v2026.12.08 and v2026.12.11 (6.18.66 and 7.3.8), and v2026.12.28 (6.18.71 and 7.3.11; `/dev/aipu` limited to the
  `render` group).
- **Kernel 7:** 7.3.5 merged as an optional track on 2026-11-22 (pre-release v2026.11.22), proven on the board and
  made the default on 2026-11-24 in v2026.11.24 (CPU gap fixed, NPU driver 6.2.0). 6.18.64 LTS stays available.
- **CIX fixes and display (2026-11-29, released in v2026.11.29):** every applicable patch from cixtech/cix-linux-main on both
  tracks; HDMI tested on 6.18.64 and 7.3.5; RTC in Linux on both tracks.
- **Kernel bump and review fixes (2026-12-02, released in v2026.12.02):** 7.3.7 and 6.18.66 LTS, the HDA boot panic
  fix, the quiet empty DisplayPort port and the review fixes for both patch sets and the scripts.
- **Kernel hardening, deep suspend (2026-12-03 to 2026-12-06, released in v2026.12.07):** a low-cost hardening set on
  both tracks, measured on the board (+2.8% on 7.3.7, +2.5% on 6.18.66; `HARDENING=speed` gives most of it back), see
  [docs/HARDENING.md](docs/HARDENING.md); deep suspend and resume under ACPI on both kernels; the SCMI clock fix, the
  test-kernel slot and the boot and build checklists.
- **USB and resume fixes, 7.3.8 (2026-12-07, released in v2026.12.08):** the USB reboot panic, the xHCI resume
  timeouts and USB host re-init, the post-resume network gap and the NVMe shutdown after a resume; kernel 7 bumped to
  7.3.8; 6.18 frozen at 6.18.66.
- **Display after resume, PHY and RTC fixes (2026-12-09 to 2026-12-10, released in v2026.12.11):** HDMI back after a
  deep suspend, the PCIe PHY unset return, the RX8900 suspend abort and quieter CIX drivers, all on 7.3.8; the
  release path ready for the mainline 7.4 tag.
- **Two long-term kernels, 7.3.11 and 6.18.71 (released in v2026.12.28):** kernel 7 with 220 patches; 6.18 gets
  the kernel 7 fixes again, one at a time after a board test. 7.4 only as an early warning, not released.
- **Open:** NPU classification checked against ImageNet labels and more hub models;
  the USB-C DP output; auto power-on
  after a power cut (firmware). The full list is at the end of [HISTORY.md](HISTORY.md#open-items).
- Ruled out: the CIX/Canonical vendor kernel and closed Mali stack, NCZ-OS, and the original Orange Pi vendor image
  (it didn't boot on this board). See [HISTORY.md](HISTORY.md).

## Security
A coordinated disclosure of security problems in CIX vendor kernel code is in progress, and CVE IDs have been
requested.
See [SECURITY.md](SECURITY.md) for what that means for this repo, and for how to report a security problem
privately.

## History
[HISTORY.md](HISTORY.md) records every patch, change, release and finding to date, in order. It is updated with every
change (see [CONTRIBUTING.md](CONTRIBUTING.md)).

## Layout
| Path | What |
|---|---|
| `scripts/setup.sh` | one-command install from stock Armbian (preflight, packages, source, build, stage, default, check); `--prebuilt` uses the release |
| `udev/60-sky1-npu.rules` | `/dev/aipu` (the NPU) as `root:render 0660`; join the `render` group to use it ([docs/npu.md](docs/npu.md)) |
| `scripts/02-fetch-patch.sh`, `03-build.sh` | kernel source (signature checked), Sky1 patches, my DTS, config; build at `-j6` |
| `scripts/install.sh` | `stage`, `verify`, `default`/`undefault`, one-time test boots (`arm acpi\|dt`, `disarm`), `bootlog`, `prune` |
| `scripts/preflight-boot.sh`, `preflight-build.sh` | the checklist before every boot and every kernel build: live PASS/FAIL per item, refuses on any failure (`--reboot` reboots only after a pass) ([docs/BOOT-PREFLIGHT.md](docs/BOOT-PREFLIGHT.md)) |
| `scripts/kcheck.py` | per-case test result checks: serial capture first, kernel log with wrap detection, taint and warning counters, per-boot self-test, dirty-boot rule, firmware/kernel identity per case ([docs/TEST-RESULT-CHECK.md](docs/TEST-RESULT-CHECK.md)) |
| `scripts/boot-report.sh` | boot report: GPU/NIC state, GRUB's fallback mark; network fallback for test boots |
| `tools/reboot-cycle.sh` | board test: N warm reboots at a chosen uptime (120 s or more unless `--quick`, never under 20 s; `stop` ends it; see [docs/UEFI-NVRAM.md](docs/UEFI-NVRAM.md)), logging the GRUB fallback marks (`/var/log/sky1-reboot-cycle.log`) |
| `scripts/grubenv.sh` | `sky1-grubenv`: confirms the default boot (`sky1-boot-confirm.service`) and makes every grubenv edit in place and flushed, so GRUB sees it after a quick reboot |
| `scripts/gpu-test.sh` | vulkaninfo, glmark2 and vkmark as your user, the kernel log through sudo; results to `~/sky1-gpu-test.txt` (`/var/log/sky1-gpu-test.txt` as root) |
| `scripts/package-release.sh` | builds one track's release tarballs, .deb packages and `SHA256SUMS` |
| `scripts/assemble-release.sh`, `verify-release.sh` | combine the tracks into the upload folder; check every asset before upload and after publishing ([docs/RELEASE-PROCESS.md](docs/RELEASE-PROCESS.md)) |
| `scripts/lib-guard.sh`, `tests/` | build guardrails (explicit track, tree stamps, version and commit checks) and their tests (`tests/run.sh`, run by CI) |
| `scripts/package-deb.sh`, `packaging/` | the .deb packages: kernel per track and the NPU library ([docs/packages.md](docs/packages.md)) |
| `kernel.conf` | the two kernel tracks (`KERNEL_TRACK=7`, the default, or `6.18`): version and patch set used by every script |
| `patches/6.18.71/` | rebased Sky1 patches; `post/` holds my fixes (syscore API, r8125 netpoll, AER storm, NPU driver 6.2.0) |
| `patches/7.3/` | kernel 7 track: the Sky1 patches forward-ported to 7.3; every file applies to 7.3.11 with no fuzz (`0001`-`0043`); my fixes (`0044`-`0054`, and `0091` onward except `0142`); CIX's patches from cixtech/cix-linux-main, with my ports and a few fixes of mine among them (`0056`-`0090`, `0142`) |
| `docs/` | kernel 7 notes and board results (`KERNEL-7.md`), the CPU scheduling fix, r8125 vs r8169, the NPU (`npu.md`), my fixes sent upstream and their status (`UPSTREAM-CONTRIBUTIONS.md`) |
| `initramfs/`, `scripts/bootlog-area.sh` | early-boot logger: writes the kernel log to a raw disk area before root is mounted; the area has a header with a random id that is checked before every write, and the disk is found by its WWID, not its kernel name |
| `dts/sky1-orangepi-6.dts` | non-Plus device tree (for the optional DT/`acpi=off` route) |
| `bench/` | test process ([TEST-PROCESS.md](bench/TEST-PROCESS.md)), boot-persistent loggers (sensors every 10 s, kernel log, 1 s clocks and limiter flags), pre-flight and status tools, benchmark and memory-soak suite, crash reproducer, Windows UART logger and log puller, A/B report |
| `tools/` | netconsole listener (run it as `netconsole-listener.py --bind <this host> --from <board>`, so it takes packets from the board only) and self-test; read-only smart-plug power report (`plug-power.py`); `npu-run` and `npu-prep.py` |
| `scripts/npu-umd.sh` | builds and installs Arm China's open NPU library (`libaipudrv` 4.1.0); `setup.sh npu` runs it |
| `scripts/01-toolchain.sh` | unprivileged toolchain from Ubuntu debs (only needed without root; `setup.sh` uses apt instead) |

## How the fallback works
GRUB marks every sky1 boot as pending, and `sky1-boot-confirm.service` clears the mark once userspace is up (written
in place and flushed past the ext4 journal, so a reboot right after boot keeps it). If the
mark is still set at the next boot (a hang, panic or power loss), GRUB boots **Armbian** instead and keeps it as the
default until you run `sudo WORK=$HOME/sky1-build scripts/install.sh default` again.
`sudo scripts/install.sh undefault` makes Armbian the default for good. GRUB changes are generated into a temp file
and checked (`grub-script-check`, Armbian is still entry 0) before they're installed, and `grub.cfg`, the kernel, the initrd and the DTB are replaced by rename, never written in
place. If GRUB cannot load the sky1 kernel or initrd at all, the entry itself marks the boot failed and returns to the
menu, which then boots Armbian.

"Confirmed" only means userspace started with the local filesystems mounted. A kernel that gets that far and then has
no network or display is still the default; see [INSTALL.md](INSTALL.md#how-the-fallback-works) before relying on the
fallback for a board you can only reach over the network. A separate `/boot` partition is not supported (the scripts
refuse it).

## Safety and verification
`install.sh verify` fails loudly if anything is missing or mismatched. It checks the module tree (present, owned by root and writable by root only, also when it came from a
`--prebuilt` download unpacked by your user) and panthor vermagic for the exact release, the built-in boot and network drivers, that `/boot/sky1` matches the build, the DTB
model, that the initrd's tools run inside the initrd with nothing leaked from the build environment, the boot logger
(by a self-test with the initrd's own `dd`, including that it writes nothing where the area's header is missing, and
that the initrd finds the real area by disk id and header), the NIC MAC pins, and the Mali firmware.

`install.sh` runs as root but takes two files from the build folder, which belongs to your user: `env.sh` (sourced)
and the optional `netconsole.conf`. It refuses either when it is not owned by root or by the user running `sudo`, or
when its group or others can write it. `netconsole.conf` is read as four `KEY=value` addresses (`REMOTE_IP`,
`REMOTE_MAC`, `LOCAL_IP`, `LOCAL_MAC`), checked, and never executed. With it, `sky1-netcon.service` sends the kernel log
to that log host once the network is up (`scripts/netcon.sh`). The addresses are not put on the kernel command line:
the `netconsole=` option does nothing on these kernels, because it starts before the NIC exists.

## Device-tree route
With the Sky1 patches, the GPU is powered through SCMI in ACPI mode, so the `acpi=off` + device-tree route
documented for the Plus isn't needed. It's still available as a one-time test boot:
`sudo SERIAL_CAPTURE=on KERNEL_TRACK=7 WORK=$HOME/sky1-build scripts/install.sh arm dt` (`KERNEL_TRACK=6.18` on the 6.18 track).
It is not usable yet: on release 7.3.8 (tested 2026-12-14) the board logs in and finds the NVMe, but the onboard HDA
audio (the analog ALC269VC codec) finds no codecs, and the wired ports get other names than under ACPI (`enP1p97s0`
instead of `enp97s0`), so network settings tied to a name don't apply.
