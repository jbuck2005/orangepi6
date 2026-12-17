# Exploring kernel 7.4-rc (forward port of the kernel 7 series)

Status (2026-12-17): **exploratory; on v7.4-rc7 and up to main (7.3 `0186` carried as `0176`); all 168 files
apply exactly to v7.4-rc7 and to Linus Torvalds' tree after rc7 (`db76e4b`, 2026-12-16), and none of them is in
either tree yet; board test pending.** My kernel 7 series (`patches/7.3/`, 7.3.8) is forward-ported to mainline **v7.4-rc7**, the newest 7.4
release candidate, in `patches/7.4-rc7/` (168 patches). This is not a release track and changes
nothing for the 7 and 6.18 tracks: they keep building 7.3.8 and 6.18.66 exactly as before.

Board results:

- 2026-12-03, first boot: boots to login; NVMe hand-off, Panthor (vkmark 3808), both NICs, USB, RTC and cpufreq work
  with no oops or warning. SCMI perf domains were missing, so the NPU and GPU devfreq had none; fixed in `0006`.
- 2026-12-03, second boot (7.4.0-rc5-sky1t, test slot): 12 SCMI perf domains registered, the protocol 13 fastchannel
  lines are back as on 7.3.7, the NPU probes (`/dev/aipu` root:render 0660, MobileNetV2 667.6 runs/s), devfreq works
  on the GPU, NPU and VPU devices (GPU on simple_ondemand at 900 MHz), vkmark 3779, no oops, warning or BUG.
- 2026-12-04: rebased on main. The kernel hardening options (`kernel.conf` `HARDEN_*`, docs/HARDENING.md) apply to
  this track like the others and all stay set after `olddefconfig` on 7.4-rc5. 7.3's new `0135` (SCMI clocks kept
  on under ACPI) is carried as `0136`; it applies as-is.
- 2026-12-04, two boots of that build (`7da79ee`, hardening and `0136`), test slot, back on 7.3.7 afterwards:
  - Normal command line: hardening in effect, NPU 561 runs/s, vkmark 3782, 3 devfreq devices, 7 cpufreq policies,
    peak 52 C.
  - Without `clk_ignore_unused`: no hang, every device up (NICs, NVMe, displays, GPU, NPU, devfreq), NPU 520 runs/s,
    vkmark 3752, peak 52 C. So `0136` keeps the SCMI clocks on here as on 7.3.7 and 6.18.66.
  - A USB hub needed a couple of enumeration retries on both boots. 6.18 did the same that morning, so it is most
    likely not caused by this port.
- 2026-12-07: moved from v7.4-rc5 to **v7.4-rc6** and rebased on main (2f518cb). All 132 rc5 files apply to rc6
  exactly with `git apply` (no fuzz, no edits), and 7.3's new `0136`-`0142` (deep suspend under ACPI: pinctrl, PCIe
  PERST# and clocks, pin hogs, HDA resume; USB shutdown and xHCI resume) are carried as `0137`-`0143`, also exactly.
  A full arm64 cross build (Image, all modules, the non-Plus DTB) passes with the hardening options. Not booted yet;
  the board test is a one-shot test-slot boot with serial plus two `rtcwake -m mem` deep suspends.
  rc6 itself touches eight files the series also touches (panthor `panthor_drv.c`/`panthor_mmu.c`, NVMe `pci.c`,
  `pmdomain/core.c`, `sbsa_gwdt.c`, `alc269.c`, two Kconfigs); none needed a change. Worth watching on the board:
  rc6's NVMe driver now waits up to 10 s for a controller whose MMIO reads all-ones after resume, instead of
  declaring it dead.
- 2026-12-07, rc6 board test (`f9cf99e`, test slot): the v7.4-rc6 tag's signature verified and all 139 patches
  applied exactly. cppc_cpufreq on 5 policies, NPU MobileNetV2 632 runs/s, vkmark 3786, both NICs, NVMe and all 3
  PCIe links up, no WARN or Oops. Two deep suspends clean, with no xHCI ready timeouts.
- 2026-12-07 evening: rebased on main again and 7.3's `0143` (SBSA watchdog: restore the offset and state the
  firmware changed across sleep) and `0144` (cdnsp-plat: re-initialise the xHCI on every system resume) carried as
  `0144` and `0145`. Both apply exactly; rc6 reordered `sbsa_gwdt_probe()` (version read after the WCS check), but
  the first WOR write still comes after the version is known, so `0144` needs no change. Cross build passes.
- 2026-12-08 01:40 UTC, board test of that build (`918be91`, test slot): cpufreq on all 12 CPUs, NPU MobileNetV2
  801 runs/s, vkmark 3787, HDMI and all 3 PCIe links up. Two deep suspends clean, each with the `sbsa-gwdt`
  restore line; a warm reboot after a resume reached "Restarting system" and the NVMe Unsafe Shutdowns count stayed
  at 630.
- 2026-12-08 afternoon: rebased on main (316b4bc: 7.3.8, release v2026.12.08). 7.3 replaced its `0143` with the
  smaller form of the watchdog fix that went to mainline (`watchdog: sbsa_gwdt: restore WOR on resume`, PR #189), so
  rc6 `0144` is now that same patch; `0145` (xHCI re-init on every resume) stays. No rc7 or 7.4 yet: rc6 is still the
  newest. All 141 files apply exactly to a clean v7.4-rc6 and a full arm64 cross build passes.
- 2026-12-08 2:15 PM Ottawa, board test of that build (`0f26776`, test slot): signature verified, 141 patches with no
  fuzz; cpufreq on all 12 CPUs, NPU MobileNetV2 1.41 ms mean, vkmark 3721, both NICs, 3 PCIe links, no WARN or Oops.
  Two deep suspends clean (no xHCI ready timeouts, 17 USB devices back); a warm reboot after a resume shut the NVMe
  down in 46 ms and Unsafe Shutdowns stayed flat at 632.
- 2026-12-09 evening: main (9e219e2) merged into the branch, without a rebase this time. 7.3's `0147` (PCIe PHY:
  keep the firmware's setup for a 3-lane split, no uninitialised return), `0148` (CIX drivers' per-event messages
  to debug level) and `0149` (RX8900: update interrupt off before arming the suspend wake-up) are carried as rc6
  `0148`-`0150`. `0148` and `0150` are the 7.3 files unchanged; `0149` differs only in one hunk's line numbers
  (`virtio_rpmsg_bus.c` is 2 lines shorter on rc6). All 144 files apply exactly to a clean v7.4-rc6 and give the
  same tree as `git am` of the 7.3 files. Still no rc7 or 7.4. A full arm64 cross build (Image, all modules, the
  non-Plus DTB) with the hardening passes; the touched drivers build with `W=1` with no new warnings. Board test
  pending: one-shot test-slot boot with the preflight, two `rtcwake` deep suspends, a warm reboot after a resume.
- 2026-12-09 9:42 PM Ottawa, board test of that build (`32f4a35`, test slot): all 144 patches applied exactly, 2 of 2
  deep suspends, Unsafe Shutdowns flat. NPU `mobilenet_v2` took 1.70 ms per inference against 1.33 ms on 7.3.8; not
  yet looked into.
- 2026-12-11: main (295b36e, release v2026.12.11) merged into the branch. 7.3's `0150`-`0154` (DP display after a
  deep suspend: start the stream when the sink wakes, no unset PHY return, resume the DRM clients on the discard
  path, one HPD check after resume, Sky1 pinctrl ACPI pads and HDMI bridge group restored at resume) are carried as
  rc6 `0151`-`0155`, the 7.3 files unchanged. All 149 files apply exactly (`git apply`, no fuzz) to v7.4-rc6 and to
  Linus Torvalds' tree as of 2026-12-10 (`b3b75d4`, after rc6). No rc7 or 7.4 yet. A full arm64 cross build
  (Image, all modules, the DTBs) with the hardening passes on that tree. Chen Yu's SIS_UTIL fix is not in mainline
  yet, so `0055` stays. Board test pending: one-shot test-slot boot with the preflight, two `rtcwake` deep suspends
  with HDMI back after each, a warm reboot after a resume.
- 2026-12-11: 7.3's `0160` (RX8900: keep the update interrupt off for the whole suspend; completes `0150`) carried
  as rc6 `0156`, the 7.3 file unchanged. The series gives the same `rtc-rx8900.c` on rc6 as on 7.3, and the RTC
  core code it relies on is the same in v7.4-rc6. Board test pending.
- 2026-12-11: 7.3's `0155`-`0159` (pci-sky1 register addresses not printed, no warning for the AER interrupt
  replayed at resume, linlon-dp plane check without an unset CRTC, pci-sky1 unset values on error paths, ASoC cix
  rate with no mclk setting) carried as rc6 `0157`-`0161`, the 7.3 files unchanged; all 155 files apply exactly to
  v7.4-rc6. Board test pending.
- 2026-12-11: 7.3's `0161` (panthor reports the GPU OPP in use under SCMI perf) and `0162` (dptx: no link check or
  retrain while no stream is on) carried as rc6 `0162` and `0163`, the 7.3 files unchanged; all 157 files apply
  exactly to v7.4-rc6. Board test pending.
- 2026-12-11: 7.3's `0171`-`0174` (CIX USB3 PHY ref clock check, Sky1 PDC init code not called from probe, Sky1
  watchdog restart enable-bit test, cdnsp-sky1 clocks looked up once) carried as rc6 `0164`-`0167`, the 7.3 files
  unchanged; all 161 files apply exactly to v7.4-rc6. Board test pending.
- 2026-12-12: 7.3's `0175` (RX8900: clear only the update flag at suspend) carried as rc6 `0168`, the 7.3 file
  unchanged, and the 7.3 patch header fixes (authorship, sign-offs, diff headers, file modes) applied to the rc6
  copies; all 162 files apply exactly to v7.4-rc6. Board test pending.
- 2026-12-15: moved from v7.4-rc6 to **v7.4-rc7** and main (d16e2ab) merged in. rc7 brings three of the fixes I
  carried, so two files are dropped and one is refreshed:
  - `0144` (`sbsa_gwdt`: restore WOR on resume) is in rc7 as I sent it; dropped.
  - `0055` (Chen Yu's SIS_UTIL scan depth) is in rc7; dropped. 7.3 keeps it until a 7.3.y has it.
  - `0018`: rc7 has Hiroki Nakajima's `gpio-cadence` irqsave fix (7.3 `0182`), which changes one context line of
    the Sky1 GPIO hunk; only that context line changed, the Sky1 code is the same.
  - `0047`: rc7 has the hwmon half of my SCMI sensors series (a sensor is kept when SENSOR_CONFIG_SET answers
    `-EOPNOTSUPP`). The firmware half is not in rc7, and the Sky1 firmware answers `-ENOENT`, so `0047` now keeps
    the sensor on any error on top of the mainline change, as before.
  - 7.3's `0176`-`0181` and `0184` carried as rc7 `0169`-`0175`, the 7.3 files unchanged. 7.3 `0182` is in rc7;
    7.3 `0183` (codec flexible arrays) is not on main yet and is not carried.
  - All 167 files apply exactly (`git apply`, no fuzz) to v7.4-rc7. Board test pending.
- 2026-12-15: 7.3's `0186` (RX8900: the update interrupt only in the alarm minute) carried as rc7 `0176`, the 7.3
  file unchanged; all 168 files apply exactly to v7.4-rc7. Board test pending (7.3.8 passed).
- 2026-12-17: main (79c2387) merged in; it adds no patch the branch lacks. `scripts/upstream-check.py --track 7.4rc`
  against v7.4-rc7 and against Linus Torvalds' tree after rc7 (`db76e4b`, 2026-12-16): all 168 files still apply
  and none is upstream yet (the firmware half of my SCMI sensors series is still not in, so `0047` stays). A full
  arm64 cross build of that tree with the series (Image, all 1576 modules, the non-Plus DTB, the hardening) passes;
  clang `W=1` shows no warning in the files the newest patches touch.

## Building it

```
KERNEL_TRACK=7.4rc scripts/setup.sh source
KERNEL_TRACK=7.4rc scripts/setup.sh build
```

`KERNEL_TRACK=7.4rc` (`kernel.conf`) is like the 7 track with `KV=7.4.0-rc7` (what `make kernelversion` reports for
v7.4-rc7) and `LOCAL_PATCHES=patches/7.4-rc7`. It is not in `KERNEL_TRACKS`, so release builds and checks never see
it, and it has no prebuilt kernel.

Release candidates are not published as signed tarballs on cdn.kernel.org. For a track that sets `KERNEL_RC_TAG`,
`02-fetch-patch.sh` takes the source from Linus Torvalds' git tree (git.kernel.org) at that tag instead, and accepts
it only when the tag has a valid signature by exactly his key (`KERNEL_RC_SIGNING_KEY`, checked with the same
`guard_check_sig` as the tarball signature). The tree is exported from a shallow bare clone kept in `$WORK`, so it
has no `.git` and the kernel release stays `7.4.0-rc7-sky1`. The release tracks keep the tarball path unchanged.

The first boot of this kernel must be a one-shot GRUB entry with the serial console on, as for any new build. It
must never become the default entry.

## How the port was made

Each patch was committed on 7.3.7 and cherry-picked onto v7.4-rc5 in order (a 3-way merge with the patch's own
parent as base), as for the 7.3 port. The exported files keep each patch's original author, date and description; a
bracketed "Forward-ported to v7.4-rc5" note says what changed where the port differs. Applying all 132 files with
`git apply` to a clean v7.4-rc5 gives the compile-checked tree exactly (same tree hash).

| Result | Count | Patches |
|---|---|---|
| Applied as-is (clean 3-way merge) | 118 | everything not listed below, including `0001` (device trees); `0017` then needed a build fix |
| Only cosmetic drift (7.4 converted allocations to `devm_kzalloc_obj()`; I kept the patch's version) | 4 | `0003`, `0004`, `0007`, `0008` |
| Hand-merged with a real 7.4 change | 8 | `0006`, `0014`, `0016`, `0018`, `0019`, `0042`, `0085`, `0116` (see below) |
| Folded into another patch (dropped as files) | 2 | `0130` (into `0042`), `0131` (into `0085`) |
| New | 1 | `0135` (display drivers on the 7.4 DRM API) |
| Added on 7.3 later, carried as-is | 1 | `0136` (7.3 `0135`, SCMI clocks kept on under ACPI) |
| Added on 7.3 later, carried as-is to rc6 | 9 | `0137`-`0145` (7.3 `0136`-`0144`, deep suspend, USB, watchdog; `0144` is the mainline form since 2026-12-08) |
| Added on 7.3 later, carried to rc6 | 3 | `0148`-`0150` (7.3 `0147`-`0149`, PCIe PHY return, quiet CIX logs, RX8900 suspend; `0149` only re-offset) |
| Added on 7.3 later, carried as-is to rc6 | 5 | `0151`-`0155` (7.3 `0150`-`0154`, display after resume) |
| Added on 7.3 later, carried as-is to rc6 | 1 | `0156` (7.3 `0160`, RX8900 update interrupt off for the whole suspend) |
| Added on 7.3 later, carried as-is to rc6 | 5 | `0157`-`0161` (7.3 `0155`-`0159`, PCIe messages and error paths, linlon-dp plane check, ASoC mclk) |
| Added on 7.3 later, carried as-is to rc6 | 2 | `0162`-`0163` (7.3 `0161`-`0162`, GPU frequency under SCMI perf, DP teardown) |
| Added on 7.3 later, carried as-is to rc6 | 4 | `0164`-`0167` (7.3 `0171`-`0174`, USB3 PHY clock, PDC probe, watchdog restart, cdnsp clocks) |
| Added on 7.3 later, carried as-is to rc6 | 1 | `0168` (7.3 `0175`, RX8900 clears only the update flag at suspend) |
| Added on 7.3 later, carried as-is to rc7 | 7 | `0169`-`0175` (7.3 `0176`-`0181` and `0184`, CIX driver teardown and resume, RX8900 wake alarm, display lock order) |
| Added on 7.3 later, carried as-is to rc7 | 1 | `0176` (7.3 `0186`, RX8900 update interrupt only in the alarm minute) |
| Already in mainline 7.4-rc7, dropped | 2 | `0055` (SIS_UTIL), `0144` (`sbsa_gwdt` WOR on resume) |
| Refreshed for rc7 | 2 | `0018` (one context line, `gpio-cadence` irqsave), `0047` (on top of the mainline hwmon change) |

The table describes the port to rc5. The move to rc6 changed no patch: the same files apply exactly. The move to rc7
dropped and refreshed the files listed above.

`0001` (the Sky1 device trees) applies cleanly on 7.4-rc5. The conflict reported for Sky1-Linux's own `patches-next`
0001 on 7.4-rc5 does not hit this series, whose `0001` was already rebased to 7.3.

The NVMe debug patches stay, as decided on 2026-12-02: `0050`/`0051` and the link-trace/link-poll patches
(`0100`/`0101`) apply as-is.

No patch is fully upstream yet. Two are partly covered: 7.4's `hdmi-codec` now skips parsing an empty ELD (half of
`0042`), and 7.4's SCMI core is fwnode-based with ACPI support for the PCC transport (the plumbing half of `0006`).

### The hand merges

- **`0006` SCMI over ACPI.** 7.4 moved the SCMI core from device-tree nodes to fwnodes and added ACPI support, but
  only for Arm's PCC transport (`ARML0001`, protocols named in `_DSD`). The CIX firmware uses the mailbox transport
  (`CIXHA006`) and describes one shared channel. I kept 7.4's fwnode code and macros and ported only the CIX parts
  onto it: on an ACPI node the mailbox transport gives a channel to the base protocol only (the others fall back to
  it), and the probe creates devices for every protocol the firmware reports in base-protocol discovery. The old
  `SCMI_NO_DT_NODE` sentinel and the `bus.c` fwnode fallback are gone (7.4 stores and passes fwnodes itself), and the
  other transports keep 7.4's five-argument `DEFINE_SCMI_TRANSPORT_DRIVER`.
  7.4's SCMI bus also creates the `perf` device only when the SCMI node has `#power-domain-cells`. The CIX ACPI
  node has none (the perf domain driver registers its provider on the `DVFS` protocol child), so on the first boot
  (2026-12-03) the perf protocol was never used: no `Failed to get FC for protocol 13` lines as on 7.3.7, the NPU
  failed with `Failed to get perf domain` (no `/dev/aipu`) and the GPU devfreq had no perf domain either. `0006`
  now keeps the perf device on ACPI nodes. Reported with the fix inline as cixtech/cix-linux-main#108 (2026-12-04).
- **`0018` SMMU-v3.** 7.4 took option bit 5 for `ARM_SMMU_OPT_OVR_INSTCFG_DATA` and added an `INSTCFG` field to the
  STE; the CIX `ARM_SMMU_OPT_PCIE_ATS_OVERRIDE` moves to bit 7 and joins the new STE layout. `0116` then uses its
  `arm_smmu_ats_override()` helper in the same place. **`0018` DMA-350:** the patch's IRQ setup with 7.4's
  `vchan_chan_name()` for the IRQ name.
- **`0019` virtio-rpmsg.** 7.4 split the shared buffer pool into separate RX and TX pools (`rx_bufs`/`tx_bufs`,
  `num_rx_buf`/`num_tx_buf`, `rx_buf_size`/`tx_buf_size`). The CIX DSP code (premapped buffers with
  device-address translation, TX-ring responses) now uses the new fields.
- **`0042` hdmi-codec.** 7.4 already skips parsing an empty ELD. I kept that and added only the CIX part: a
  `-ENODEV` from `get_eld` (no sink) opens the stream without ELD constraints. `snd_parse_eld()` stays in the
  valid-ELD branch, which is what `0130` restored on 7.3, so `0130` is folded in.
- **`0085` ACPI thermal.** 7.4 now binds a cooling device to a trip by its parent device's ACPI handle and skips
  cooling devices without a parent. Devfreq cooling devices (the GPU) are registered without a parent, so they
  would never bind; the port falls back to the devfreq device's parent. That also covers `0131` (no NULL == NULL
  match), which no longer applies to 7.4's code.
- `0014` (Realtek `alc269.c` fixup enum) and `0016` (`drivers/misc/Makefile`) only needed both lines kept.

### Build fixes

- **`0017`**: `genpd_power_on()` takes the device in 7.4; the ACPI attach path now passes it, like the DT path.
- **`0135`** (new, mine): the CIX display drivers on the 7.4 DRM API, like `0091` was for 7.3.
  `drm/drm_fb_helper.h` moved to `drm/clients/drm_fbdev_helper.h`; the crtc and plane `.reset` hooks are gone, so
  linlon-dp gets `.atomic_create_state` hooks; `drm_simple_encoder_init()` is gone (plain `drm_encoder_init()`);
  `acpi_get_first_physical_node()` is gone (`acpi_bus_get_primary_device()`, reference dropped as the caller keeps
  only the pointer).

### Configuration

`olddefconfig` on 7.4-rc5 with the kernel 7 config (`config.sky1-next` plus this repo's changes) drops no option
that matters for this board compared with 7.3.7: what disappears are internal symbols 7.4 made unconditional
(`PER_VMA_LOCK`, the `MMU_GATHER_*` and `HAVE_KVM_*` helpers), the Google coreboot drivers and one camera serializer.

## What the board test should look at first

1. Boot in ACPI mode on the one-shot entry with serial: SCMI (clocks, power and perf domains, sensors) is the
   riskiest merge (`0006`). `dmesg | grep -i scmi` should list the same protocols as on 7.3.7.
2. NVMe and both NICs (pci-sky1 is unchanged), the GPU (`setup.sh check`, Panthor) and HDMI (`0135`).
3. Thermal zones bind the GPU devfreq cooling device (`0085`): `/sys/class/thermal/thermal_zone*/cdev*`.
4. HDMI audio and the DSP (`0019`, `0042`) once someone is at the board.

## Next rc or final 7.4

To move to a newer rc: apply `patches/7.4-rc7` with `git apply` to the new tag first; if every file applies exactly
(as rc5 to rc6 did), rename the folder and move `KV`/`KERNEL_RC_TAG`. Otherwise commit the series on its parent tag, cherry-pick onto the new tag, and export
again; or, for 7.4 final, start from `patches/7.4-rc7` the same way. The patches I carry from upstream discussions
(the AER and NVMe fixes, the rest of the SCMI sensors series) should be checked against each new rc for an upstream form.
