# NPU (Arm China Zhouyi X2) on the Orange Pi 6

Status: **working** (2026-11-22) on 6.18.64 and 7.3.5 (full builds from `main`, the driver loads at boot), and on
7.3.7 and 6.18.66 (2026-12-02). Released in **v2026.12.28** (7.3.11 and 6.18.71), **v2026.12.11** (7.3.8, display after a deep suspend, PCIe PHY and RTC suspend fixes), **v2026.12.08** (7.3.8, USB and resume fixes), **v2026.12.07** (hardened kernels, deep suspend) and **v2026.12.02** (7.3.7 and 6.18.66; `/dev/aipu` limited to the `render`
group), **v2026.12.01**, **v2026.11.29** and **v2026.11.25** (both tracks), **v2026.11.24** (7.3.5) and **v2026.11.22.1** and **v2026.11.23** (6.18.64). The 7.3.5
pre-release v2026.11.22 and earlier releases have the old driver.

## What the NPU is

- Arm China Zhouyi X2, architecture v3, in the CIX Sky1: 1 partition, 1 cluster, 3 cores.
- ACPI device `CIXH4000` (`\_SB_.NPU0`, one power resource per core), behind the SMMU; DVFS through an SCMI perf
  domain (`/sys/class/devfreq/CIXH4000:00`).
- **No firmware.** No version of the driver loads a firmware file. The code the NPU runs comes in the compiled model
  graph.

## Stack (all open except the model compiler)

| Layer | What | License |
|---|---|---|
| Kernel driver | `drivers/misc/armchina-npu`, CIX 6.2.0 (`patches/6.18.71/post/0012`, `patches/7.3/0056`) | GPL-2.0 |
| User library | Arm China `libaipudrv` 4.1.0 ([Compass_NPU_Driver](https://github.com/Arm-China/Compass_NPU_Driver) `f35bac0`), `scripts/npu-umd.sh` | Apache-2.0 |
| Test tool | `tools/npu-run.cpp` (`info`, `bench`, `classify`) | this repo |
| Models | compiled `.cix` graphs from CIX's model hub on ModelScope (`cix/ai_model_hub_26_Q2`) | per model |
| Compiler (optional) | CixBuilder / Compass, for your own models | closed, x86-64 only |
| `libnoe`, ONNX Runtime provider (optional) | CIX's higher-level APIs, on top of `libaipudrv` | closed |

## Why the driver is replaced

The Sky1 patch series carries an old CIX build of the driver (KMD 1.0.0). Its ioctl ABI has 32 ASID bases in
`struct aipu_cap` and lacks `exec_id` and the DMA-buf bind calls, so no current user library works with it. CIX's
6.2.0 driver is Arm China's 4.1.0 driver plus a Sky1 layer, and Arm China's 4.1.0 library matches it (4.2.0 and later
changed `struct aipu_buf_desc` and `struct aipu_job_desc` again). My `sky1.c` is CIX's 6.2.0 file with the Sky1
series' mainline changes kept: DVFS through the OPP core rather than the SCMI genpd's private struct, and under ACPI
the `perf` domain attached by index.

## Installing

On a board installed from this repo with a kernel that has the new driver, boot the sky1 kernel, then:

    scripts/setup.sh npu

It checks that the driver is 6.2.0, builds and installs `libaipudrv` (`/usr/local/lib`, headers in
`/usr/local/include/aipu`), builds `npu-run` into `/usr/local/bin`, and runs `npu-run info`:

    partitions: 1
    partition 0 cluster 0: 3 cores
    target: X2_1204MP3
    umd 6.0.0, kmd 6.2.0
    device status: idle

### Access to `/dev/aipu`

The NPU's device node is `root:render`, mode `0660` (the driver creates it `root:root 0660`; the udev rule
`60-sky1-npu.rules`, installed by `install.sh stage` and by the kernel packages, gives it to the `render` group, the
same group that has the GPU's render node). To use the NPU as your user, join that group once:

    sudo usermod -aG render "$USER"      # then log out and in again; `id` must list render

Nothing here adds you to a group for you. Without it, `npu-run` and `setup.sh npu` stop with a message that says
so; `sudo npu-run ...` works too. Kernels up to v2026.12.01 created the node world-writable (`0666`); with the rule
installed they are `0660 root:render` as well.

**Why it is restricted.** The NPU driver's ioctls are not memory-safe: they take model graphs and buffer
descriptions from user space and map NPU memory, and the audit of 2026-12-02 found paths where bad input can corrupt
kernel memory. With the old `0666` node any local account, including a service account or a sandboxed process, could
crash or compromise the kernel through `/dev/aipu`. The driver fixes the unsafe paths it found (7.3 `0134`, 6.18
`post/0084`), but the code is not hardened enough to trust with every account, so access stays limited to the
`render` group, the same trust level as the GPU's render node. This is a deliberate trade-off for safety over
convenience.

**What it means.** Only accounts in the `render` group (and root) can use the NPU. On Armbian the user created at
first login is normally already in `render`; check with `id`.

**Possible issues and fixes:**

| Symptom or case | Fix |
|-----------------|-----|
| `Permission denied` opening `/dev/aipu` (from `npu-run`, `setup.sh npu` or your own program) | `sudo usermod -aG render <user>`, then log out and in again (`id` must list `render`) |
| Added to `render` but still denied | Group membership is read at login: log out fully (or reboot); a running shell, `tmux` or `screen` session keeps the old groups |
| A service (systemd unit, inference server) running under its own account | Add that account to `render` (`usermod -aG render <account>`) or set `SupplementaryGroups=render` in the unit, then restart the service |
| A container (Docker, Podman, LXC) | Pass the device in (`--device /dev/aipu`) and give the container the host's `render` GID (`--group-add $(getent group render \| cut -d: -f3)`; the group may have a different number inside the image) |
| A new user account | New users are not added to `render` automatically; add them as above |
| `/dev/aipu` still `root:root` | The udev rule is missing: check `/etc/udev/rules.d/60-sky1-npu.rules` or `/usr/lib/udev/rules.d/60-sky1-npu.rules`, then `sudo udevadm trigger -s misc` or reboot |

Do not work around these by making the node world-writable (`chmod 666 /dev/aipu` or a local udev rule): that
undoes the protection above.

## Running a model

Compiled graphs are on CIX's model hub, `https://modelscope.cn/models/cix/ai_model_hub_26_Q2` (98 `.cix` graphs on
2026-11-22, no login; none of them is a YOLO model). Each model folder has the `.cix` graph, a `test_data/` folder
with sample inputs, and CIX's reference scripts. For example, MobileNetV2:

    HUB=https://modelscope.cn/models/cix/ai_model_hub_26_Q2/resolve/master
    M=models/ComputeVision/Image_Classification/onnx_mobilenet_v2
    curl -fLO $HUB/$M/mobilenet_v2.cix
    npu-run bench mobilenet_v2.cix 200
    tools/npu-prep.py photo.jpg photo.f32              # needs python3-pil and python3-numpy
    npu-run classify mobilenet_v2.cix photo.f32 imagenet_classes.txt

`classify` prints the top 5 ImageNet class indices (with names if you give it a labels file with one class per
line). `bench/npu-bringup.sh` does all of this, plus the driver swap below, in one go.

## Trying the driver without a reboot

On a sky1 boot whose build tree is still in `$WORK`, and whose kernel has `CONFIG_ARMCHINA_NPU=m`:

    bench/npu-bringup.sh                     # kernel 7; KERNEL_TRACK=6.18 for the 6.18 track

It patches the driver into the build tree (keeping a copy of the original), builds and swaps only the module, then
runs the library build and the model tests.

## Results

Memory at 6000 MT/s, CIX's MobileNetV2 graph (s8 input 1x3x224x224, s8 output 1000), 200 runs (input copy + run):

| | 6.18.64-sky1 (full build, boot) | 7.3.5-sky1 (module swap; a later full build from `main`: 1.78 ms, 562/s) |
|---|---|---|
| Graph load and job creation | 3.7 ms | 4.0-4.5 ms |
| Inference mean / p50 | 1.58 / 1.57 ms | 1.84 / 1.89 ms |
| Inference min / max | 1.04 / 2.20 ms | 1.32 / 2.16 ms |
| Throughput | **631 runs/s** | 542 runs/s |
| `classify`, 3 of the 5 sample images | 1.42-1.71 ms | 1.65-1.81 ms |
| Driver/library errors | none | none (after the free fix) |

**v2026.11.29, 7.3.5-sky1** (release .deb, firmware 20261118, schedutil, NPU devfreq at 72 MHz reported): six
alternating 500-run `npu-run bench` runs gave **655-692 runs/s** (1.44-1.53 ms per run), up from 542-562/s on earlier
7.3.5 builds. The `orangepi6-npu` package's `libaipudrv` and one built with `setup.sh npu` are byte-identical (same
sha256) and score the same within run-to-run spread. 200-run benches varied by about 15% (556 and 644/s on the same
setup), so compare with 500 runs or more. On 6.18.64-sky1 the same release gave 555-590 runs/s over 500-run benches
(the 631/s in the table below was a single 200-run bench).

**Tested tree for v2026.12.02 (`bcc798b`), 7.3.7-sky1 and 6.18.66-sky1:** 500-run `npu-run bench` as a member of
`render`: **642 runs/s** on 7.3.7 and **583 runs/s** on 6.18.66. The same command as a user outside `render` was
refused.

`classify` gives the same top 5 on both kernels, each in one family: snakes (61, 62, 54, 60, 66), birds (91, 15,
16, 133, 95), dogs (173, 172, 166, 169, 161).

For comparison, the reference results from the Orange Pi 6 Plus on CIX's own `libnoe` stack (visorcraft) were 13-16 ms
for CLIP and YOLOv8n graphs; MobileNetV2 is a much smaller network.

## Notes

- The first test showed every buffer free failing at teardown ("V3: invalid PA ... for ASID 48"): `libaipudrv`
  4.1.0 does not set `asid` in its free request, and CIX's custom per-ASID IOVA path trusted it. The driver patch now
  takes the ASID from the address (the ASID slots don't overlap).
- The 4.1.0 library builds with only `-Woverloaded-virtual` warnings on newer g++; `npu-umd.sh` drops `-Werror`.
- CIX's `libnoe` and ONNX Runtime provider should also work on this driver (they target the same ABI), but they are
  closed and not used here.
