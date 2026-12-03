# Kernel hardening

Both kernel tracks (7.3 and 6.18) are built with a small set of hardening options on top of the Sky1 configs. The
set was picked to cost little speed; the cost is measured on the board, before and after, with
[`bench/harden-ab.sh`](../bench/harden-ab.sh), and the numbers go in the results table below.

## What changes

All of these are off in both Sky1 configs. They are listed once, in `kernel.conf` (`HARDEN_Y`, `HARDEN_N`), and
`scripts/02-fetch-patch.sh` applies them and checks the final `.config`: the build stops if `olddefconfig` dropped
one.

| Option | What it does | Turn it off for one boot |
|---|---|---|
| `SLAB_FREELIST_HARDENED` | Free-list pointers in the slab allocator are obfuscated and checked: a double free or an overwritten free pointer is caught instead of being exploitable | (build option) |
| `SLAB_FREELIST_RANDOM` | Slab objects are handed out in random order, so heap layouts are not predictable | (build option) |
| `SHUFFLE_PAGE_ALLOCATOR` | The page allocator's free lists are shuffled; active only with `page_alloc.shuffle=1`, which `scripts/install.sh` adds to every sky1 GRUB entry | `page_alloc.shuffle=0` |
| `INIT_ON_ALLOC_DEFAULT_ON` | Heap and page memory is zeroed when it is allocated, so stale data never leaks into a new allocation (the usual way kernel memory reaches user space) | `init_on_alloc=0` |
| `HARDENED_USERCOPY` | Copies to and from user space are checked against the bounds of the kernel object they touch | `hardened_usercopy=off` |
| `LIST_HARDENED` | Cheap checks on linked-list operations; a corrupted list is reported instead of followed | (build option) |
| `SECURITY_YAMA` | A process can only ptrace its own descendants (`kernel.yama.ptrace_scope=1`). `gdb -p <pid>` on another process needs sudo; `gdb ./prog` and `strace ./prog` work as before. Yama was already in the Sky1 `CONFIG_LSM` list, just not built | `sysctl kernel.yama.ptrace_scope=0` |
| `LEGACY_TIOCSTI` off | No faking keyboard input into a terminal with the `TIOCSTI` ioctl (a classic way out of a sandbox) | `sysctl dev.tty.legacy_tiocsti=1` |

## What stays as it is, on purpose

Checked by `02-fetch-patch.sh` after `olddefconfig` (`HARDEN_KEEP_Y`, `HARDEN_KEEP_N` in `kernel.conf`):

- `DEBUG_FS` on: the benchmarks and the NVMe link diagnostics read it.
- `PANIC_ON_OOPS` on: a kernel oops reboots, so GRUB's fallback can act.
- `MODULE_SIG` and `SECURITY_LOCKDOWN_LSM` off: kept off for the NPU module (decision of 2026-12-02). Lockdown
  would also close `/dev/mem`, which `scripts/nic-power.sh` uses.
- `FORTIFY_SOURCE` off (decision of 2026-12-02).
- `INIT_ON_FREE_DEFAULT_ON` off: zeroing on free as well costs noticeably more for little gain once memory is
  zeroed on allocation.

## Getting the speed back

The three options that cost speed can be switched off at boot, with no rebuild. Set this once, then let the
installer write the GRUB entries again:

```
echo HARDENING=speed | sudo tee /etc/sky1-hardening.conf
sudo orangepi6-install default            # kernel from the .deb package
sudo scripts/install.sh default           # or: kernel built from this repository
```

`HARDENING=speed` boots with `init_on_alloc=0 hardened_usercopy=off page_alloc.shuffle=0`: no zeroing on
allocation, no user-copy checks, no page shuffling. The rest (slab free-list checks, linked-list checks, Yama, no
TIOCSTI) stays: it cannot be switched off at boot and costs well under 1%. `HARDENING=on`, or no file, is the
default. The file is read, never run, and any other value stops the installer. `cat /proc/cmdline` shows what the
running kernel got. To try it for one boot first, add the same three words to `EXTRA_CMDLINE` for a one-shot test
entry (`install.sh arm`).

Yama on its own: `sudo sysctl kernel.yama.ptrace_scope=0` (or a file in `/etc/sysctl.d/`) gives back attaching a
debugger to any of your own processes.

## Building without them

`KERNEL_HARDENING=0` (with the usual `KERNEL_TRACK=...`) builds the kernel without the options, for a benchmark
baseline only. The setting is part of the tree's input hash (`scripts/lib-guard.sh`), so a tree configured one way
is never built, staged or packaged as the other.

## Measuring the cost

**Decision of 2026-12-03:** with the first results at about 3.5% overall, the set is accepted on both tracks as
it is, if the remaining runs (the variants below and NPU-only sessions) confirm a cost of that size; the cost is
documented in the results below, and `HARDENING=speed` (above) gives the speed back. The rule below was the
original bar, kept for the record.

The original acceptance rule, set before the numbers were in: **the hardened kernel is at most 3% slower overall (geometric
mean of all tests) and no single test is more than 5% slower**, with no kernel error or warning that the release
kernel does not also show, and the GPU and NPU working. A result where a test's 95% interval includes zero counts as
no change.

`bench/harden-ab.sh` runs, per session, one warm-up and then 5 runs of each test:

| Test | What it stresses | Why it is here |
|---|---|---|
| `kbuild` | Time to build a kernel (`tinyconfig` `vmlinux`, `make -j6`) from a fixed tree | A real workload: thousands of compiler processes, page faults, file I/O |
| `hb-proc`, `hb-pipe`, `hb-thr` | hackbench (rt-tests): groups of tasks passing messages over sockets or pipes | Scheduler plus slab allocation and user copies on every message |
| `fault` | stress-ng page faults | The page allocator and `init_on_alloc` zeroing, the most likely place for a cost |
| `fork` | stress-ng process creation | Allocation-heavy kernel path |
| `sock` | stress-ng TCP over loopback | Socket buffers and `HARDENED_USERCOPY` |
| `mem-rd`, `mem-wr` | stress-ng memrate read64/write64 | Memory bandwidth; a control that should not move |
| `gpu` | glmark2 off-screen score | GPU sanity (panthor) and throughput |
| `npu` | `npu-run bench` runs per second | NPU sanity (the driver allocates and copies job descriptors) and throughput |

Plan on the board, one session per boot so boot-to-boot differences (KASLR, shuffled memory) are part of the spread.
The hardened kernel goes in the test slot (`SKY1_TEST=1`, release `<KV>-sky1t` in `/boot/sky1-test`,
[BOOT-PREFLIGHT.md](BOOT-PREFLIGHT.md)), so the release kernel stays the default and the way back:

1. `bench/harden-ab.sh setup` (once): checks the tools (and prints the `apt install` line for any missing) and unpacks
   a kernel.org tarball from the build folders for the build test.
2. On the current release kernel (v2026.12.02, the same source without the options): session `base-b1`, reboot,
   `base-b2`.
3. Build the hardened kernel from this branch as a test kernel and boot it one-shot:
   `SKY1_TEST=1 KERNEL_TRACK=7 WORK=~/sky1-build-test-7 scripts/setup.sh source`, `... build`,
   `sudo ... scripts/install.sh stage`, `sudo ... SERIAL_CAPTURE=on scripts/install.sh arm acpi`, reboot:
   session `hard-b1` (`EXPECT_KERNEL=7.3.7-sky1t`). Arm it again and reboot for `hard-b2` (a one-shot boot returns
   to the release kernel after the next reboot).
4. `bench/harden-ab.sh compare 'base-*' 'hard-*'` prints each test's mean, spread (cv%), change and its 95%
   interval, the overall cost and the verdict.
5. If a test fails the rule, one more hardened session with `init_on_alloc=0` (`EXTRA_CMDLINE`, one-shot entry)
   shows how much of the cost is the zeroing, the only option with a real price in published measurements.
6. 6.18 track: the same options and the same rule; one `base` and one `hard` session (3 runs) to confirm it behaves
   like 7.3.
7. Afterwards: `sudo scripts/install.sh disarm; sudo scripts/install.sh unstage-test`.

The GPU test runs glmark2 on the DRM card that drives the HDMI monitor (on 7.3.7-sky1 that is `card5`; `card0` is a
DP port with nothing on it), found in `/sys/class/drm`; `GLMARK_DEVICE=/dev/dri/cardN` overrides it.

Every session needs the bench loggers and pre-flight (`bench/TEST-PROCESS.md`): `EXPECT_KERNEL`, `EXPECT_CAPS` and
`FAN` as for any test set; the session folder is `/var/log/opi6-bench/harden-ab/<label>-<time>/`, with
`preflight.txt`, `state.txt` (kernel, command line and the state of every option), `results.txt`, one log per run
and the kernel errors seen during the session. `compare` refuses a session whose label does not match its kernel.
It lists every kernel error and warning of every session; only a message that appears on the hardened kernel and in
no base session counts against it (the release kernel has known messages, such as devfreq `CIXH5000:00: Couldn't
update frequency transition information.` while glmark2 runs). The log root is created by `setup` (with sudo) or
`setup` prints the one command to run. Only one session runs at a time (a lock on
`harden-ab/.session.lock`; a second start refuses), and `compare` never reads sessions moved to `harden-ab/invalid/`.
Set `NPU_MODEL=<path to mobilenet_v2.cix>` (see [npu.md](npu.md)) to include the NPU test.

## Results

### 7.3.7, first A/B (2026-12-03)

Two base sessions on the v2026.12.02 kernel and two hard sessions on the same source with the options, 10 runs per
kernel. Change = how much slower the hardened kernel is.

| Test | Change | Note |
|---|---|---|
| overall (geometric mean) | +3.46% | over the original 3% bar |
| `sock` (TCP over loopback) | +7.0% (95%: +6.4 .. +7.7) | the largest real cost: socket buffers zeroed on allocation, user copies checked |
| `hb-proc` (hackbench, sockets) | +4.75% | same causes |
| `fork` | +3.6% | allocation-heavy |
| `fault` (page faults) | +2.9% | zeroing of new page-cache pages, page shuffling |
| `npu` | +17.8% | not conclusive: the base sessions alone spread by 14.8% (cv); NPU-only sessions to follow |

### 7.3.7, hardened with `init_on_alloc=0` (2026-12-03, `diag-noinit-b1`)

One session (5 runs) of the hardened kernel booted with zeroing on allocation switched off, against the same 10
base runs. Overall **+1.92%**.

| Test | Change | Against the full set |
|---|---|---|
| `sock` | +2.80% (95%: +2.30 .. +3.30) | was +7.0%: zeroing is most of the TCP cost |
| `hb-proc` | +0.19% (noise) | was +4.75% |
| `fork` | +0.98% (noise) | was +3.6% |
| `fault` | +2.52% (95%: +0.38 .. +4.66) | was +2.9%: not zeroing; page shuffling is the likely rest |
| `hb-thr` | +7.26% (95%: +5.72 .. +8.80) | not seen with the full set; read as session-to-session spread |
| `gpu` | +4.69% (95%: +1.79 .. +7.59) | none of the options touch the GPU, so this also shows the spread between sessions |
| `npu` | +5.34% (95%: -6.45 .. +17.13) | not conclusive |
| `kbuild`, `hb-pipe`, `mem-rd` | within noise | |

So `INIT_ON_ALLOC_DEFAULT_ON` costs most of the 3.5%, and `HARDENING=speed` takes it away. With only one session,
the `hb-thr` and `gpu` results show that single sessions differ by up to about 5% on their own; the spread runs
below decide the final numbers.

Still to come: a third base and hard session, NPU-only sessions (`base-npu1`, `hard-npu1`), a second
`diag-noinit` session, then the 6.18 track.
