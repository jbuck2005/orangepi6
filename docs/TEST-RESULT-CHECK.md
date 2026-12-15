# Test result checks (`scripts/kcheck.py`)

A board test only says something when its checker would have seen a failure. I missed real kernel reports more
than once by reading the wrong thing:

- A KASAN use-after-free report was in the serial capture but not in `dmesg`: the kernel log had wrapped by the
  time I read it, and an empty `dmesg | grep` looked like a clean run. KASAN also prints only the first report of a
  boot unless `kasan_multi_shot` is set, so every later run on that boot "passed" without proving anything.
- About a hundred `BUG: Bad page state` reports and a few `Bad page map` reports went uncounted, because my check
  only looked for KASAN and Oops lines.
- A firmware file from an earlier experiment stayed installed, and later runs tested the wrong firmware.

`scripts/kcheck.py` turns those lessons into rules a script applies every time. It needs only Python 3 (no packages),
runs as root on the board, and its `scan` step runs anywhere the serial capture is (on Windows too).

## The rules

1. **Serial is the primary source.** The serial capture survives a reset, never wraps and is written by another
   machine. A case can only PASS when the serial capture covers it from its start marker to its end marker with no
   capture gap.
2. **The kernel log is read with sequence numbers.** `/dev/kmsg` numbers every record. If the oldest record left is
   newer than the case's start marker, or numbers are missing, the log lost records and the board side says so
   (`kmsg-lost`) instead of reporting "nothing found". Plain `dmesg` output has no numbers and is never used for a
   verdict.
3. **The kernel's counters are a third source that cannot wrap.** Taint flags (B: bad page, KASAN, KFENCE; D: oops;
   W: warning; L: soft lockup), `/sys/kernel/warn_count`, `/sys/kernel/oops_count`,
   `/proc/sys/kernel/hung_task_detect_count` and lockdep's `debug_locks` are read at the start and end of each case.
   If one moved, the case FAILs even when no log line shows the report.
4. **A broad signature list.** KASAN, KFENCE, UBSAN, `Bad page state`/`Bad page map`/`Bad rss-counter`, SLUB
   debug, Oops, `Unable to handle kernel`, `kernel BUG at`, SError, panic, soft and hard lockup, hung task, RCU
   stall, lockdep reports, list corruption, `refcount_t:`, stack corruption, any other `BUG:`, any `WARNING:` (both
   the old `WARNING: CPU: n PID: n at` form and the newer `WARNING: file:line at` form), kmemleak. A stack dump with
   no report next to it, an oom kill, an SMMU or PCIe error and a filesystem I/O error are "review" lines: the case
   cannot PASS until a person has looked.
5. **Every case is bracketed by markers** written into the kernel log at level 3, so they reach the serial console
   and netconsole too: `kcheck: case-start case=<name> run=<id> boot=<id> ident=<hash>`, `kcheck: case-end ...` and
   the board's own `kcheck: case-result ... verdict=...`. A report between two markers belongs to that case. A
   report after a case ended and before the next started is charged to the case that just ended (late reports from
   work queues and RCU callbacks are common), and `end` waits 5 s (`--settle`) for them first.
6. **Dirty boot.** A case that starts after any report on the same boot (or after the counters moved, or after an
   earlier case failed) is INCONCLUSIVE, never PASS. Earlier reports can switch detectors off: KASAN without
   multi-shot, lockdep after its first report, UBSAN and `WARN_ONCE` once per site. Reboot for a clean result.
7. **Per-boot preconditions** (`boot-check`) must pass before any case starts:
   - `console=ttyAMA2` (the serial capture) on the command line;
   - a console log level of 5 or more (`loglevel=5` or higher): `WARNING:` and lockdep reports print at level 4,
     and the default console level 4 keeps them off the serial console;
   - a kernel log buffer of at least 16 MB (`log_buf_len=16M`);
   - `kasan_multi_shot` on a KASAN kernel;
   - `panic_on_warn` matches the policy (default 0: keep running and count every warning; `--panic-on-warn 1` to
     stop at the first);
   - no report already on this boot and no unexplained taint (known boot-time splats can be listed, see below);
   - the hung-task, soft-lockup and RCU-stall detectors armed where they are built.
   It also prints which detectors this kernel has (KASAN, KFENCE, UBSAN, lockdep, list debugging, SLUB debug,
   hung task, lockups, RCU stalls, kmemleak), so a negative result says what it covered.
8. **Self-test on every boot** (`selftest`) before any case: it writes one synthetic line per report category
   (tagged `kcheck-selftest <id>:` so nothing mistakes it for a real report) and checks that each is recognised.
   With `lkdtm` (`CONFIG_LKDTM`) it also makes the kernel produce a real `WARNING` and, on a KASAN kernel with
   multi-shot, a real KASAN read-after-free, and checks that the report, `warn_count` and the taint flag all move.
   The serial scan then checks that every synthetic line reached the serial capture. **A negative result counts
   only on a boot whose self-test passed on the board and on serial.**
9. **Identity per case, abort on drift.** Each case records the kernel release and version, the vmlinux build ID
   (`/sys/kernel/notes`), the command line, the firmware date, every loaded module's `srcversion`, a stamp of the
   whole `/lib/firmware` and `/lib/modules/<release>` trees (path, size and time of every file), and the SHA-256 of
   the firmware files named with `--fw`. A case refuses to start when any of that changed since `boot-check`, or
   differs from the set's expected identity (`--expect-identity`). The scan marks a set INCONCLUSIVE when its
   cases ran on more than one identity.
10. **Known noise is listed, never hidden.** A file of `<boot|any> <category> <regex>` lines names known reports:
    `boot` entries are accepted only before the self-test (a known splat during boot), `any` entries anywhere.
    Matched lines are still printed as `known`, and their warning-count steps and taint flags are allowed for only
    when the kernel log is complete.

Verdicts and exit status: **PASS** (0), **FAIL** (1: a report, a counter or taint change, a reset during the case),
**INCONCLUSIVE** (2: a gap in the evidence, a dirty boot, no self-test, review lines), **REFUSED** (3: a
precondition failed or the identity does not match). Nothing is overwritten: a case name can run once per boot.

## Use

Test boot command line (on top of the full cix-p1 set, see [BOOT-PREFLIGHT.md](BOOT-PREFLIGHT.md)):
`loglevel=7 log_buf_len=16M`, plus `kasan_multi_shot` on a KASAN kernel. Debug kernels should have `CONFIG_LKDTM=m`
for the real-report self-test.

On the board, once per boot (after the 120 s preflight wait):

```bash
sudo scripts/kcheck.py identity --fw '<firmware glob>' --save ~/set-identity.json   # once per set, on the first boot
sudo scripts/kcheck.py boot-check --fw '<firmware glob>' --expect-identity ~/set-identity.json [--known known.txt]
sudo scripts/kcheck.py selftest
```

Each case:

```bash
sudo scripts/kcheck.py run <case> -- <test command...>
# or, around something longer:
sudo scripts/kcheck.py start <case>; <test>; sudo scripts/kcheck.py end <case>
```

`end` prints the board-side verdict with every report line, per category counts, counter changes and the reasons a
case is not clean. The state is kept per boot in `/var/lib/sky1/kcheck/<boot id>/`.

The final verdict comes from the serial capture, on the machine that records it:

```bash
python3 scripts/kcheck.py scan <capture>/serial.log [--known known.txt] [--json result.json]
```

It splits the capture into boots, checks each boot's self-test, gives every case PASS, FAIL or INCONCLUSIVE with its
reasons and report lines (with the capture line numbers), lists any report outside every case, and ends with
`== kcheck scan <verdict>: n case(s), ...`. Post that line with every result.

Example (two cases on one boot, the first produced bad page reports):

```
boot 1 (11111111): self-test run 8a043ad8 seen on serial, board PASS
FAIL         case-9 (boot 1 11111111, ident 038641cb24c5, serial.log:26)
     REPORT count: bad-page 2
     REPORT [bad-page] BUG: Bad page state in process drvtest  pfn:10001  (serial.log:27)
     REPORT [bad-page] BUG: Bad page state in process drvtest  pfn:10002  (serial.log:30)
     - 2 report(s) during the case
     - board-side FAIL (report,counter)
INCONCLUSIVE case-10 (boot 1 11111111, ident 038641cb24c5, serial.log:35)
     - dirty boot: 2 report(s) earlier on this boot, first: BUG: Bad page state in process drvtest  pfn:10001
     - board-side INCONCLUSIVE (dirty)
== kcheck scan FAIL: 2 case(s), 0 PASS, 1 FAIL, 1 INCONCLUSIVE
```

## Limits

- The self-test's synthetic lines prove the path from the kernel log to the parser and the serial capture. Only the
  `lkdtm` part proves that the kernel's own detectors fire; without `CONFIG_LKDTM` the self-test says so.
- The firmware stamp sees files on disk. A driver that loaded its firmware before the file changed keeps running
  the old one; reboot after any firmware change (the stamp change refuses the next case anyway).
- `taint` flags are set once: after a known boot splat sets W, later warnings are seen only through `warn_count` and
  the logs. `boot-check` names the flags that are blind.
- Console output at 115200 baud is slow; a burst of hundreds of reports can delay the board. That is the price of
  having them on serial.

`tests/test-kcheck.sh` runs every rule above against a stand-in system, including a wrapped kernel log where only
the serial capture has the report, uncounted bad page reports, a dirty boot, firmware replaced between cases and a
reset in the middle of a case.
