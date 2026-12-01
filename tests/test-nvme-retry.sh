#!/bin/bash
# The initramfs NVMe probe retry (initramfs/sky1-nvme-retry) on a stub sysfs: it binds the driver again only after
# a failed probe, at most twice, turns the host memory buffer off and resets the function on the second attempt,
# and always puts the admin timeout back.
. "$(dirname "$0")/lib.sh"
S=$SRC_REPO/initramfs/sky1-nvme-retry
B=0000:c1:00.0
setup() {  # $1 = kernel log line (empty: none)
  rm -rf "$T/sys"; mkdir -p "$T/sys/pci/$B" "$T/sys/pci/0000:00:00.0" "$T/sys/drv" "$T/sys/param"
  echo 0x010802 > "$T/sys/pci/$B/class"; echo 0x060400 > "$T/sys/pci/0000:00:00.0/class"
  echo "flr bus" > "$T/sys/pci/$B/reset_method"; : > "$T/sys/pci/$B/reset"
  : > "$T/sys/drv/bind"; echo 60 > "$T/sys/param/at"; echo 128 > "$T/sys/param/hmb"; : > "$T/kmsg"
  printf '%s\n' "${1:-}" > "$T/dmesg"
}
run() {
  SKY1_NVME_DRV=$T/sys/drv SKY1_NVME_ADMIN_TIMEOUT=$T/sys/param/at SKY1_NVME_HMB=$T/sys/param/hmb \
  SKY1_KMSG=$T/kmsg SKY1_CMDLINE=$T/cmdline SKY1_NVME_RETRY_STATE=$T/sys/state SKY1_PCI_DEVICES=$T/sys/pci \
  SKY1_DMESG="cat $T/dmesg" SKY1_SYS_BLOCK=$T/sys/block SKY1_NVME_WATCH_LIMIT=5 SKY1_NVME_WATCH_SLEEP=0 \
  sh "$S" "$@"
}
FAILED="[85.93] nvme $B: probe with driver nvme failed with error -4"
has() { grep -q -- "$2" "$1"; }

setup "$FAILED"; mkdir "$T/sys/pci/$B/driver"
run block
if [ ! -s "$T/sys/drv/bind" ] && [ ! -s "$T/kmsg" ]; then pass "a bound NVMe is left alone"; else fail "touched a bound NVMe"; fi

setup ""
run block
if [ ! -s "$T/sys/drv/bind" ]; then pass "no retry without a failed probe in the kernel log"; else fail "retried without a failed probe"; fi

setup "$FAILED"
run block
if has "$T/sys/drv/bind" "$B" && has "$T/kmsg" "attempt 1 of 2" && has "$T/kmsg" "recovered"; then pass "attempt 1 binds the failed function"
else fail "attempt 1 did not bind"; cat "$T/kmsg"; fi
if [ "$(cat "$T/sys/param/at")" = 60 ] && [ "$(cat "$T/sys/param/hmb")" = 128 ]; then pass "attempt 1 restores the admin timeout, keeps the HMB"
else fail "attempt 1 left at=$(cat "$T/sys/param/at") hmb=$(cat "$T/sys/param/hmb")"; fi

setup "$FAILED"; rm "$T/sys/drv/bind"; mkdir "$T/sys/drv/bind"   # every bind fails
run block; run block; run block
if [ "$(grep -c 'binding' "$T/kmsg")" = 2 ] && has "$T/kmsg" "giving up"; then pass "at most 2 attempts, then gives up"
else fail "wrong number of attempts"; cat "$T/kmsg"; fi
if [ "$(cat "$T/sys/param/hmb")" = 0 ] && has "$T/kmsg" "host memory buffer off"; then pass "attempt 2 turns the host memory buffer off"
else fail "attempt 2 left hmb=$(cat "$T/sys/param/hmb")"; fi
if [ "$(cat "$T/sys/pci/$B/reset")" = 1 ] && [ "$(cat "$T/sys/pci/$B/reset_method")" = flr ]; then pass "attempt 2 does a function-level reset"
else fail "no function-level reset"; fi
if [ "$(cat "$T/sys/param/at")" = 60 ]; then pass "admin timeout restored after failed attempts"; else fail "admin timeout left at $(cat "$T/sys/param/at")"; fi

setup "$FAILED"; rm "$T/sys/drv/bind"; mkdir "$T/sys/drv/bind"; echo "bus" > "$T/sys/pci/$B/reset_method"
rm "$T/sys/param/hmb"; mkdir "$T/sys/param/hmb"                  # read-only parameter (kernel without the patch)
run block; run block
if has "$T/kmsg" "cannot turn the host memory buffer off" && [ ! -s "$T/sys/pci/$B/reset" ]; then
  pass "no HMB switch without the patch, no bus reset without FLR"
else fail "HMB/reset handling without the patch"; cat "$T/kmsg"; fi

setup ""; echo "root=UUID=x ro" > "$T/cmdline"; mkdir "$T/sys/pci/$B/driver"
run test
if [ ! -s "$T/sys/drv/bind" ] && [ ! -e "$T/sys/state/test-$B" ]; then pass "test mode does nothing without sky1_nvme_retry=test"
else fail "test mode ran without the option"; fi

setup "$FAILED"; mkdir -p "$T/sys/block/nvme0n1"
run watch
if [ ! -s "$T/sys/drv/bind" ]; then pass "watch ends at once when an NVMe disk exists"; else fail "watch retried with a disk present"; fi

setup "$FAILED"; rm "$T/sys/drv/bind"; mkdir "$T/sys/drv/bind"   # every bind fails, no disk
run watch
if [ "$(grep -c 'binding' "$T/kmsg")" = 2 ] && has "$T/kmsg" "giving up"; then pass "watch retries a failed probe at most twice, then stops"
else fail "watch attempts wrong"; cat "$T/kmsg"; fi

setup "$FAILED"; mkdir -p "$T/sys/state/lock"
run block
if [ ! -s "$T/sys/drv/bind" ]; then pass "no retry while another one holds the lock"; else fail "retried while locked"; fi

expect_fail "unknown mode is refused" "usage" run bogus
done_testing
