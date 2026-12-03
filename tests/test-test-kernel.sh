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
done_testing
