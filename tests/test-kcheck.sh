#!/bin/bash
# scripts/kcheck.py on a stand-in system: a fake /proc and /sys, the kernel log as a file in /dev/kmsg's format, and
# a serial capture made from that log. Each case is a way a real report was, or could be, missed: a wrapped kernel
# log (the report only on serial), a category nobody counted (Bad page state), a case run after an earlier report
# on the same boot, firmware changed between cases, a reset in the middle of a case.
. "$(dirname "$0")/lib.sh"
command -v python3 >/dev/null || { echo "  skip: python3 not installed"; done_testing; exit; }
K="$SRC_REPO/scripts/kcheck.py"
REL=7.3.11-sky1
export KCHECK_FAST=1
kc() { python3 -I "$K" "$@"; }

# fresh <name>: a new fake system with a clean boot; sets KCHECK_ROOT/KCHECK_KMSG/KCHECK_STATE
fresh() {
  F=$T/$1; rm -rf "$F"; mkdir -p "$F"
  export KCHECK_ROOT=$F/root KCHECK_KMSG=$F/kmsg KCHECK_STATE=$F/state
  local r=$KCHECK_ROOT
  mkdir -p "$r/proc/sys/kernel/random" "$r/sys/kernel" "$r/sys/module/printk/parameters" "$r/sys/module/drvx" \
    "$r/sys/class/dmi/id" "$r/boot" "$r/lib/firmware/vendor" "$r/lib/modules/$REL" "$r/sys/kernel/debug"
  echo "BOOT_IMAGE=/vmlinuz root=UUID=x console=tty1 console=ttyAMA2,115200 loglevel=7 log_buf_len=16M kasan_multi_shot" > "$r/proc/cmdline"
  echo 11111111-2222-3333-4444-555555555555 > "$r/proc/sys/kernel/random/boot_id"
  echo 0 > "$r/proc/sys/kernel/tainted"; echo "7 4 1 7" > "$r/proc/sys/kernel/printk"
  echo ratelimit > "$r/proc/sys/kernel/printk_devkmsg"; echo 0 > "$r/proc/sys/kernel/panic_on_warn"
  echo 1 > "$r/proc/sys/kernel/panic_on_oops"; echo $REL > "$r/proc/sys/kernel/osrelease"
  echo "#1 SMP PREEMPT" > "$r/proc/sys/kernel/version"; echo 0 > "$r/proc/sys/kernel/hung_task_detect_count"
  echo 120 > "$r/proc/sys/kernel/hung_task_timeout_secs"; echo 1 > "$r/proc/sys/kernel/soft_watchdog"
  echo 0 > "$r/sys/kernel/warn_count"; echo 0 > "$r/sys/kernel/oops_count"; echo Y > "$r/sys/module/printk/parameters/time"
  echo 11/18/2026 > "$r/sys/class/dmi/id/bios_date"; echo ABCDEF0123456789 > "$r/sys/module/drvx/srcversion"
  printf 'CONFIG_KASAN=y\nCONFIG_DETECT_HUNG_TASK=y\nCONFIG_SOFTLOCKUP_DETECTOR=y\nCONFIG_UBSAN=y\n' > "$r/boot/config-$REL"
  echo fw-2.0 > "$r/lib/firmware/vendor/device.fwb"; echo dep > "$r/lib/modules/$REL/modules.dep"
  : > "$KCHECK_KMSG"
  klog "Booting Linux on physical CPU 0x0000000000 [0x410fd810]"
  klog "Linux version $REL (builder@host) #1 SMP PREEMPT"
  klog "Kernel command line: console=ttyAMA2,115200"
}
# klog <text>: the kernel prints a line
klog() {
  local n; n=$(wc -l < "$KCHECK_KMSG")
  printf '3,%d,%d,-;%s\n' "$n" "$((n * 1000))" "$1" >> "$KCHECK_KMSG"
}
# serial [kmsg file]: the serial capture of that log, as bench/serial-log.ps1 writes it
serial() {
  python3 -I -c '
import sys
for line in open(sys.argv[1]):
    head, _, msg = line.rstrip("\n").partition(";")
    us = int(head.split(",")[2])
    print("12:00:00.000 [%5d.%06d] %s" % (us // 10**6, us % 10**6, msg))' "${1:-$KCHECK_KMSG}"
}
# a ready boot: boot-check and self-test passed
ready() { fresh "$1"; kc boot-check --fw 'vendor/*.fwb' > "$F/bc.out" 2>&1 && kc selftest --real no > "$F/st.out" 2>&1; }

# 1. every synthetic sample is classified as its own category (the signature list is consistent)
expect_ok "every report category recognises its sample line" python3 -I -c "
import importlib.util, sys
s = importlib.util.spec_from_file_location('k', '$K'); k = importlib.util.module_from_spec(s); s.loader.exec_module(k)
bad = [(c, k.classify(t)[0]) for c, t in k.SAMPLES.items() if k.classify(t)[0] != c]
assert set(k.SAMPLES) == set(k.REPORT_CATS), 'a report category without a sample'
assert not bad, bad"
# real kernel lines, including the two WARNING formats and an mm report
expect_ok "real report lines are recognised" python3 -I -c "
import importlib.util
s = importlib.util.spec_from_file_location('k', '$K'); k = importlib.util.module_from_spec(s); s.loader.exec_module(k)
for line, cat in [('WARNING: CPU: 3 PID: 812 at drivers/gpu/drm/x.c:12 f+0x1/0x2', 'WARNING'),
                  ('WARNING: drivers/gpu/drm/x.c:12 at f+0x1/0x2, CPU#3: x/812', 'WARNING'),
                  ('BUG: Bad page map in process x  pte:00 pmd:00', 'bad-page'),
                  ('BUG: KASAN: slab-use-after-free in take_buffer+0x40/0x1a0', 'KASAN'),
                  ('INFO: task kworker/2:1:90 blocked for more than 122 seconds.', 'hung-task'),
                  ('rcu: INFO: rcu_preempt self-detected stall on CPU', 'rcu-stall'),
                  ('watchdog: BUG: soft lockup - CPU#3 stuck for 23s! [x:1]', 'soft-lockup'),
                  ('list_add corruption. next->prev should be prev', 'list-corruption'),
                  ('refcount_t: addition on 0; use-after-free.', 'refcount'),
                  ('Unable to handle kernel paging request at virtual address dead000000000108', 'oops'),
                  ('nvme nvme0: 16/0/0 default/read/poll queues', None),
                  ('bench-t: cpu=52C nvme=58C', None)]:
    assert k.classify(line)[0] == cat, (line, k.classify(line))"

# 2. boot-check
fresh good
expect_ok "boot-check passes on a prepared boot" kc boot-check --fw 'vendor/*.fwb'
fresh loglevel; echo "4 4 1 7" > "$KCHECK_ROOT/proc/sys/kernel/printk"
expect_fail "boot-check: console level 4 drops warnings from serial" 'level 4.*never reach serial' kc boot-check
fresh logbuf; sed -i 's/ log_buf_len=16M//' "$KCHECK_ROOT/proc/cmdline"
expect_fail "boot-check: small kernel log buffer" 'log_buf_len=16M' kc boot-check
fresh oneshot; sed -i 's/ kasan_multi_shot//' "$KCHECK_ROOT/proc/cmdline"
expect_fail "boot-check: KASAN single-shot" 'only the first report' kc boot-check
fresh noserial; sed -i 's/ console=ttyAMA2,115200//' "$KCHECK_ROOT/proc/cmdline"
expect_fail "boot-check: no serial console" 'no console=ttyAMA2' kc boot-check
fresh bootsplat; klog "BUG: Bad page state in process swapper  pfn:12345"; echo 32 > "$KCHECK_ROOT/proc/sys/kernel/tainted"
expect_fail "boot-check: a report already this boot" 'report already this boot \[bad-page\]' kc boot-check
fresh knownsplat; klog "WARNING: CPU: 0 PID: 1 at drivers/gpio/gpio-x.c:99 x_probe+0x1/0x2"; echo 512 > "$KCHECK_ROOT/proc/sys/kernel/tainted"
echo 'boot WARNING gpio-x\.c:99' > "$F/known"
expect_ok "boot-check: a listed boot splat is accepted (taint W reported blind)" kc boot-check --known "$F/known"
grep >/dev/null 'blind' "$T/out" && pass "the blind taint flag is reported" || fail "no blind taint warning"
fresh taint; echo 128 > "$KCHECK_ROOT/proc/sys/kernel/tainted"
expect_fail "boot-check: unexplained taint D" 'not allowed or explained: D' kc boot-check
fresh pow; echo 1 > "$KCHECK_ROOT/proc/sys/kernel/panic_on_warn"
expect_fail "boot-check: panic_on_warn against the policy" 'panic_on_warn=1, policy 0' kc boot-check

# 3. gates
fresh gate1
expect_fail "start refused before boot-check" 'boot-check has not passed' kc start c1
kc boot-check > /dev/null 2>&1
expect_fail "start refused before the self-test" 'self-test has not passed' kc start c1
expect_ok "self-test (synthetic) passes" kc selftest --real no
grep >/dev/null 'all 19 synthetic' "$T/out" && pass "self-test covers every category" || fail "self-test category count"
mkdir -p "$KCHECK_ROOT/sys/kernel/debug/provoke-crash"; : > "$KCHECK_ROOT/sys/kernel/debug/provoke-crash/DIRECT"
expect_fail "self-test --real yes fails when lkdtm produces no report" 'lkdtm WARNING: no WARNING report' kc selftest --real yes

# 4. a clean case, end to end
ready clean
expect_ok "clean case: start" kc start c1
klog "drvx: session opened"
expect_ok "clean case: board-side PASS" kc end c1
serial > "$F/serial.log"
expect_ok "clean case: serial scan PASS" kc scan "$F/serial.log"
grep >/dev/null '^PASS  *c1' "$T/out" && pass "scan lists c1 as PASS" || fail "scan does not list c1 PASS"
expect_fail "a case name cannot be reused on a boot" 'already ran on this boot' kc start c1

# 5. the bug D miss: the report is only on serial, the kernel log wrapped past it
wrap() {   # the buffer wraps: everything but the newest 20 records is gone
  python3 -I -c 'import sys
p = sys.argv[1]; lines = open(p).read().splitlines(True)
open(p, "w").writelines(lines[-20:])' "$KCHECK_KMSG"
}
for v in notaint taint; do
  ready "wrapped-$v"
  kc start c1 > /dev/null; klog "BUG: KASAN: slab-use-after-free in take_buffer+0x40/0x1a0"
  klog "Read of size 8 at addr ffff000012345678 by task user/1234"; klog "Call trace:"
  for i in $(seq 1 40); do klog "drvx: frame $i"; done
  [ $v = taint ] && echo 32 > "$KCHECK_ROOT/proc/sys/kernel/tainted"
  cp "$KCHECK_KMSG" "$F/kmsg.full"; wrap
  if [ $v = notaint ]; then
    expect_fail "wrapped kernel log: board side does not call it clean" 'INCONCLUSIVE \(kmsg-lost' kc end c1
  else
    expect_fail "wrapped kernel log + taint B: board side FAILs on the counter" 'new taint B.*' kc end c1
    grep >/dev/null 'report was lost or not printed' "$T/out" && pass "board side says the report was lost" || fail "no lost-report note"
  fi
  cat "$KCHECK_KMSG" >> "$F/kmsg.full"; sort -t, -k2,2n -u "$F/kmsg.full" > "$F/kmsg.merged"
  serial "$F/kmsg.merged" > "$F/serial.log"
  expect_fail "wrapped kernel log ($v): serial scan FAILs the case" 'REPORT \[KASAN\] BUG: KASAN: slab-use-after-free in take_buffer' kc scan "$F/serial.log"
done

# 6. Bad page state counts; the next case on the same boot is dirty
ready badpage
kc start case-9 > /dev/null
for i in 1 2 3; do klog "BUG: Bad page state in process drvtest  pfn:1000$i"; klog "page dumped because: nonzero mapcount"; done
klog "BUG: Bad page map in process drvtest  pte:00000 pmd:00000"; echo 32 > "$KCHECK_ROOT/proc/sys/kernel/tainted"
expect_fail "Bad page state: board-side FAIL" 'REPORT \[bad-page\]' kc end case-9
expect_ok "dirty boot: the next case still starts" kc start case-10
grep >/dev/null 'DIRTY BOOT' "$T/out" && pass "start warns the boot is dirty" || fail "no dirty-boot warning"
expect_fail "dirty boot: next case INCONCLUSIVE on the board" 'INCONCLUSIVE \(.*dirty' kc end case-10
serial > "$F/serial.log"
expect_fail "scan: Bad page case FAILs" 'FAIL  *case-9' kc scan "$F/serial.log"
grep >/dev/null 'INCONCLUSIVE case-10' "$T/out" && pass "scan: next case INCONCLUSIVE (dirty boot)" || fail "scan: case-10 not INCONCLUSIVE"

# 7. a counter moves but no report reached the log
ready counter
kc start c1 > /dev/null; echo 1 > "$KCHECK_ROOT/sys/kernel/warn_count"
expect_fail "warn_count rose without a log line: FAIL" 'warn_count \+1' kc end c1

# 8. known noise is listed, not hidden, and does not fail the case
ready known
echo 'any UBSAN drv_mmu\.c:443' > "$F/known"
kc boot-check --known "$F/known" > /dev/null 2>&1; kc selftest --real no > /dev/null 2>&1
kc start c1 > /dev/null; klog "UBSAN: array-index-out-of-bounds in drivers/misc/drv_mmu.c:443:9"
echo 1 > "$KCHECK_ROOT/sys/kernel/warn_count"
expect_ok "known UBSAN noise: board-side PASS" kc end c1
grep >/dev/null 'known  \[UBSAN\]' "$T/out" && pass "known line still printed" || fail "known line hidden"
serial > "$F/serial.log"
expect_ok "known UBSAN noise: scan PASS" kc scan "$F/serial.log" --known "$F/known"

# 9. environment drift: firmware replaced between cases
ready drift
kc start c1 > /dev/null; kc end c1 > /dev/null
echo fw-1.9 > "$KCHECK_ROOT/lib/firmware/vendor/device.fwb"
expect_fail "firmware changed since boot-check: start refused" 'identity mismatch.*device.fwb' kc start c2
kc identity --fw 'vendor/*.fwb' --save "$F/expect.json" > /dev/null
echo fw-2.0 > "$KCHECK_ROOT/lib/firmware/vendor/device.fwb"
expect_fail "identity differs from the set's expected identity" 'identity mismatch.*expected' kc start c3 --expect-identity "$F/expect.json"
echo ZZZ > "$KCHECK_ROOT/sys/module/drvx/srcversion"
expect_fail "a rebuilt module (new srcversion) is drift" 'modules\[drvx\]' kc start c4

# 10. serial-only failure modes
ready reset
kc start c1 > /dev/null; klog "drvx: decoding"
serial > "$F/serial.log"; echo "12:01:00.000 [    0.000000] Booting Linux on physical CPU 0x0000000000" >> "$F/serial.log"
expect_fail "reset during a case: FAIL" 'board reset or rebooted during the case' kc scan "$F/serial.log"
ready gap
kc start c1 > /dev/null; serial > "$F/serial.log"; echo "=== 2026-12-13T12:05:00 NO SERIAL DATA for 3 min" >> "$F/serial.log"
kc end c1 > /dev/null; serial > "$F/s2"; tail -n 3 "$F/s2" >> "$F/serial.log"
expect_fail "serial gap during a case: INCONCLUSIVE" 'serial capture gap' kc scan "$F/serial.log"
ready noselftest
kc start c1 > /dev/null; kc end c1 > /dev/null
serial | grep -v 'kcheck-selftest' > "$F/serial.log"
expect_fail "self-test lines missing from serial: INCONCLUSIVE" 'no passing self-test on serial' kc scan "$F/serial.log"
ready late
kc start c1 > /dev/null; kc end c1 > /dev/null; klog "BUG: KASAN: slab-use-after-free in late_work+0x1/0x2"
serial > "$F/serial.log"
expect_fail "a report after the case ended goes to that case" 'report\(s\) after the case ended' kc scan "$F/serial.log"
ready orphan
klog "WARNING: CPU: 1 PID: 9 at mm/x.c:1 f+0x0/0x0"; serial > "$F/serial.log"
expect_fail "a report outside every case fails the set" 'REPORT outside any case \[WARNING\]' kc scan "$F/serial.log"

# 11. different identities in one set
ready ident1; kc start c1 > /dev/null; kc end c1 > /dev/null; serial > "$T/set.log"
ready ident2; echo fw-1.9 > "$KCHECK_ROOT/lib/firmware/vendor/device.fwb"
echo 99999999-2222-3333-4444-555555555555 > "$KCHECK_ROOT/proc/sys/kernel/random/boot_id"
kc boot-check --fw 'vendor/*.fwb' > /dev/null 2>&1; kc selftest --real no > /dev/null 2>&1
kc start c2 > /dev/null; kc end c2 > /dev/null; serial >> "$T/set.log"
expect_fail "a set over two identities is INCONCLUSIVE" 'different identities' kc scan "$T/set.log"

# 12. run wraps a command
ready run
expect_ok "run: start, command, end" kc run c1 -- true
grep >/dev/null 'command exit status 0' "$T/out" && pass "run reports the command status" || fail "run status"

done_testing
