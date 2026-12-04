#!/bin/bash
# SKY1_TEST=1: a test kernel (<KV>-sky1t) with its own modules and boot folder, never the default, never released.
. "$(dirname "$0")/lib.sh"
conf() { env SKY1_TEST="$1" KERNEL_TRACK=7 WORK=/nonexistent bash -c ". '$SRC_REPO/kernel.conf' && echo \$LOCALVER" 2>&1; }
[ "$(conf 0)" = -sky1 ] && pass "release kernels are -sky1" || fail "SKY1_TEST=0 gives $(conf 0)"
[ "$(conf 1)" = -sky1t ] && pass "test kernels are -sky1t" || fail "SKY1_TEST=1 gives $(conf 1)"
expect_fail "SKY1_TEST must be 0 or 1" "SKY1_TEST must be 0 or 1" env SKY1_TEST=yes KERNEL_TRACK=7 WORK=/nonexistent bash -c ". '$SRC_REPO/kernel.conf'"

echo "-- install.sh"
bd() { env SKY1_TEST="$1" KERNEL_TRACK=7 WORK=/nonexistent bash -c ". '$SRC_REPO/scripts/install.sh'; echo \$BOOTDIR"; }
[ "$(bd 1)" = /boot/sky1-test ] && pass "a test kernel stages to /boot/sky1-test" || fail "test BOOTDIR is $(bd 1)"
[ "$(bd 0)" = /boot/sky1 ] && pass "a release kernel stages to /boot/sky1" || fail "release BOOTDIR is $(bd 0)"
expect_fail "install.sh default refuses a test kernel" "never released or made the default" \
  env SKY1_TEST=1 KERNEL_TRACK=7 WORK=/nonexistent bash "$SRC_REPO/scripts/install.sh" default
expect_fail "setup.sh stage refuses a test kernel" "never released or made the default" \
  env SKY1_TEST=1 KERNEL_TRACK=7 WORK="$T/w" bash "$SRC_REPO/scripts/setup.sh" stage
expect_fail "setup.sh check runs on a test kernel (its one armed boot), checking for -sky1t" "not $(kv_of 7)-sky1t" \
  env SKY1_TEST=1 KERNEL_TRACK=7 WORK="$T/w" bash "$SRC_REPO/scripts/setup.sh" check
grep -q 'preflight|packages|source|build|check|npu) ;;' "$SRC_REPO/scripts/setup.sh" && pass "setup.sh check and npu are allowed under SKY1_TEST=1" || fail "check not allowed"
expect_fail "package-release.sh refuses a test kernel" "never released or made the default" \
  env SKY1_TEST=1 KERNEL_TRACK=7 WORK="$T/w" bash "$SRC_REPO/scripts/package-release.sh" v2026.12.03

echo "-- trees"
make_repo
W=$T/work; mkdir -p "$W"; make_tree "$W" 7
KV=$(kv_of 7); S=$W/linux-$KV
chk() { ( REPO=$R WORK=$W KERNEL_TRACK=7 SKY1_TEST=$1; . "$R/kernel.conf"; . "$R/scripts/lib-guard.sh"; guard_check_tree "$S" "$2" ); }
expect_ok "the release tree passes as a release tree" chk 0 built
expect_fail "a release tree is not taken for a test kernel" "kernel.release is $KV-sky1, expected $KV-sky1t" chk 1 built
# the same tree made as a test kernel
echo "$KV-sky1t" > "$S/include/config/kernel.release"
printf 'MZ\0\0Linux version %s (%s) #1 SMP\0pad\n' "$KV-sky1t" "$(builder)" > "$S/arch/arm64/boot/Image"
( REPO=$R WORK=$W KERNEL_TRACK=7 SKY1_TEST=1; . "$R/kernel.conf"; . "$R/scripts/lib-guard.sh"
  guard_write_source_stamp "$S" "$W/linux-sky1"; guard_record_build "$S" )
expect_ok "a test tree passes as a test tree" chk 1 built
expect_fail "a test tree is not taken for a release tree" "kernel.release is $KV-sky1t, expected $KV-sky1" chk 0 built
h() { ( REPO=$R KERNEL_TRACK=7 WORK=$W SKY1_TEST=$1; . "$R/kernel.conf"; . "$R/scripts/lib-guard.sh"; guard_inputs_hash ); }
[ "$(h 0)" != "$(h 1)" ] && pass "test and release trees have different input stamps" || fail "same input stamp"
echo "-- the initramfs hook takes a staged test kernel too"
if [ -f /usr/share/initramfs-tools/hook-functions ]; then
  hk() {  # hk <version>: run the hook for that kernel against a stand-in root; prints what landed in the initrd
    rm -rf "$T/d"; mkdir -p "$T/d"
    env SKY1_ROOT="$T/r" version="$1" DESTDIR="$T/d" verbose=n sh "$SRC_REPO/initramfs/hook-sky1-bootlog" >/dev/null 2>&1
    ( cd "$T/d" && find . -type f | sort | tr '\n' ' ' )
  }
  mkdir -p "$T/r/boot/sky1" "$T/r/boot/sky1-test" "$T/r/etc" "$T/r/usr/sbin"
  echo "7.3.7-sky1" > "$T/r/boot/sky1/kernel.release"; echo "7.3.7-sky1t" > "$T/r/boot/sky1-test/kernel.release"
  echo "DEV=x" > "$T/r/etc/sky1-bootlog.conf"; printf '#!/bin/sh\n' > "$T/r/usr/sbin/sky1-bootlog"; printf '#!/bin/sh\n' > "$T/r/usr/sbin/sky1-nvme-retry"
  chmod +x "$T/r/usr/sbin/"*
  for v in 7.3.7-sky1 7.3.7-sky1t; do
    o=$(hk $v)
    case "$o" in *etc/sky1-bootlog.conf*bin/sky1-bootlog*|*bin/sky1-bootlog*etc/sky1-bootlog.conf*) ;; *) o="missing: $o" ;; esac
    case "$o" in missing*) fail "$v: boot logger not added ($o)" ;; *bin/sky1-nvme-retry*) pass "$v: boot logger, its conf and the NVMe retry go into the initrd" ;; *) fail "$v: no NVMe retry ($o)" ;; esac
  done
  [ -z "$(hk 6.18.45-current-arm64)" ] && pass "another kernel (Armbian's) gets nothing" || fail "the hook ran for Armbian's kernel"
else echo "  skip: initramfs-tools not installed"; fi
done_testing
