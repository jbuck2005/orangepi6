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
sudo orangepi6-install default                           # kernel from the .deb package
sudo WORK=$HOME/sky1-build scripts/install.sh default    # or: kernel built from this repository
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

### Kernel 7 (7.3.7): verdict

**Accepted (2026-12-03).** The full set costs **+2.81% overall** with the NPU number, about **+1.9% without it**
(the NPU-only sessions show no NPU cost). Only loopback TCP is over 5%. With zeroing on allocation switched off
(`init_on_alloc=0`) it is about +1.3% and every test is at or under 5%; `HARDENING=speed` also switches off the
user-copy checks and page shuffling, so it costs that or less. Both are within the cost accepted on 2026-12-03 (about 3.5%, with a
documented way back).

Sessions (`bench/harden-ab.sh` at `aa5d75b`, each in its own boot): 3 base sessions on the v2026.12.02 kernel, 3
hard sessions on the same source with the options (test slot, `7.3.7-sky1t`), 2 `diag-noinit` sessions (the hardened
kernel with `init_on_alloc=0`), and 20-run NPU-only sessions on each kernel. Change = how much slower than base;
the interval is the 95% interval of the change.

| Test | Full set | 95% interval | With `init_on_alloc=0` | 95% interval |
|---|---|---|---|---|
| `kbuild` (kernel build) | +0.44% | noise | | |
| `hb-proc` (hackbench, sockets) | +4.06% | +2.39 .. +5.73 | +3.43% | |
| `hb-pipe` (hackbench, pipes) | -1.18% | noise | | |
| `hb-thr` (hackbench, threads) | +4.03% | +2.58 .. +5.48 | +3.99% | |
| `fault` (page faults) | +3.00% | +1.44 .. +4.56 | +2.28% | |
| `fork` | +3.51% | +2.57 .. +4.44 | +2.54% | |
| `sock` (TCP over loopback) | **+6.58%** | +6.07 .. +7.09 | +1.89% | +1.15 .. +2.64 |
| `mem-rd` (memory read bandwidth) | -4.76% | noise (hard cv 6.2%, base 0.8%) | -5.15% | |
| `mem-wr` (memory write bandwidth) | +1.73% | | +1.43% | |
| `gpu` (glmark2) | +1.90% | noise | +2.13% | noise |
| `npu` (in the full sessions) | +12.52% | noise (base cv 14.8%) | +6.06% | noise |
| `npu`, NPU-only sessions (20 runs each) | **-3.48%** | -11.10 .. +4.15: no cost | | |
| **overall** (geometric mean) | **+2.81%** (about +1.9% without `npu`) | | **+1.68%** (about +1.3% without `npu`) | |

Empty cells: not reported for that set. Spread between runs: cv 0.4-3.5% for the CPU and memory tests, about
2.8% for the GPU, 11-15% for the NPU (why the NPU number in the full sessions says nothing; the NPU-only sessions
settle it).

What it means:

- **Zeroing on allocation (`INIT_ON_ALLOC_DEFAULT_ON`) is the TCP cost**: switched off, loopback TCP goes from
  +6.6% to +1.9%. Its share of fork and page faults is about one percentage point each.
- **The rest (about 2-4% on hackbench, fork and page faults)** comes from the options that stay on with
  `init_on_alloc=0`: user-copy checks, slab free-list checks and randomisation, page shuffling.
- **Memory read bandwidth** is not slower: the hard sessions are faster on average but much less even (cv 6.2%
  against 0.8%), most likely because page shuffling changes which physical pages each run gets.
- **GPU and NPU**: no cost beyond the noise; both work on the hardened kernel.
- **Real workloads**: the kernel build, the closest test to everyday use, is +0.4% (noise). The costs show up in
  system-call-heavy loops (messaging, process creation, loopback networking).

### Kernel 7: the first sessions (2026-12-03, for the record)

The first A/B (2 base and 2 hard sessions) gave +3.46% overall, `sock` +7.0%, `hb-proc` +4.75%, `fork` +3.6%,
`fault` +2.9%, `npu` +17.8% (noise). One early `diag-noinit` session gave +1.92% overall, with `hb-thr` +7.3% and
`gpu` +4.7%: single sessions differ by up to about 5% on their own, which is why the verdict above uses three
sessions per kernel, each in its own boot.

### 6.18 (6.18.66): verdict

**Accepted (2026-12-03), same picture as kernel 7: +2.54% overall**, loopback TCP the only test over 5%. One base
session on the v2026.12.02 6.18.66 kernel and one hard session (test slot, page shuffling on), 5 runs each; no
`init_on_alloc=0` session on this track. No kernel message appeared on the hardened kernel that the base kernel did
not also show.

| Test | Full set | 95% interval |
|---|---|---|
| `kbuild` (kernel build) | +0.94% | +0.60 .. +1.27 |
| `hb-proc` (hackbench, sockets) | +3.51% | noise |
| `hb-pipe` (hackbench, pipes) | -2.88% | noise |
| `hb-thr` (hackbench, threads) | +2.86% | noise |
| `fault` (page faults) | +3.12% | +1.11 .. +5.12 |
| `fork` | +2.57% | +1.04 .. +4.10 |
| `sock` (TCP over loopback) | **+6.30%** | +5.58 .. +7.02 |
| `mem-rd` | -0.92% | noise |
| `mem-wr` | +0.69% | noise |
| `gpu` (glmark2) | +3.13% | noise |
| `npu` | +9.12% | noise (cv 10-12%) |
| **overall** (geometric mean) | **+2.54%** | |

With one session per kernel the intervals are wider than on kernel 7, so the hackbench results read as noise here;
the costs that are clear (TCP, page faults, fork, a 1% slower kernel build) match kernel 7's. The NPU number is
inside its spread, as on kernel 7, where the NPU-only sessions showed no cost.

### 6.18 (6.18.66): board boot from main (2026-12-04)

The hardened 6.18.66 kernel built from main (after PR #151 and the `install.sh` fix in #154) booted cleanly on the
board as a test kernel. All 8 options were in effect, `init_on_alloc` included. NPU 567 runs/s (inside its usual
530-700), vkmark 3591, all 3 devfreq devices up, peak 50 C; the kernel log showed only the usual ACPI and TPM boot
messages.
