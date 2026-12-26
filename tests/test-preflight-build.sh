#!/bin/bash
# The pre-build checks: the kernel config rules (scripts/lib-preflight.sh), the patches that must stay on both
# tracks, and scripts/preflight-build.sh on a stub tree. No kernel is built.
. "$(dirname "$0")/lib.sh"
L="$SRC_REPO/scripts/lib-preflight.sh"
cfg() {  # cfg <file> <track>: a .config that meets every rule for that track
  KERNEL_TRACK=$2 bash -c ". '$L'; pf_config_rules $2 r8169" | while read -r w s; do
    [ -n "$s" ] || continue
    case "$w" in y) echo "CONFIG_$s=y" ;; my) echo "CONFIG_$s=m" ;; n) echo "# CONFIG_$s is not set" ;; esac
  done > "$1"
}
chk() { bash -c ". '$L'; pf_check_config '$1' $2 r8169"; }

echo "-- kernel config rules"
for t in 7 6.18; do
  cfg "$T/c$t" "$t"
  expect_ok "track $t: a config with every symbol passes" chk "$T/c$t" "$t"
done
sed -i 's/^CONFIG_BLK_DEV_NVME=y/CONFIG_BLK_DEV_NVME=m/' "$T/c7"
expect_fail "NVMe as a module is refused (the root disk must not depend on the initramfs)" "BLK_DEV_NVME=m\(want y\)" chk "$T/c7" 7
cfg "$T/c7" 7; echo 'CONFIG_EFI_VARS_PSTORE=y' >> "$T/c7"
expect_fail "EFI_VARS_PSTORE on is refused (SPI flash writes)" "EFI_VARS_PSTORE=y\(want off\)" chk "$T/c7" 7
cfg "$T/c6" 6.18; sed -i '/CONFIG_CLK_SKY1_ACPI/d' "$T/c6"
expect_fail "a symbol olddefconfig dropped is refused" "CLK_SKY1_ACPI=n\(want y\)" chk "$T/c6" 6.18
cfg "$T/c6" 6.18; sed -i '/DRM_CIX/d' "$T/c6"
expect_ok "6.18 keeps the display drivers as modules (DRM_CIX only required built in on 7)" chk "$T/c6" 6.18
grep -q 'pf_check_config .config "$KERNEL_TRACK"' "$SRC_REPO/scripts/02-fetch-patch.sh" && pass "02-fetch-patch.sh checks the config it made" || fail "02-fetch-patch.sh does not check the config"
grep -q 'preflight-build.sh" || guard_die' "$SRC_REPO/scripts/03-build.sh" && pass "03-build.sh stops when the build preflight fails" || fail "03-build.sh does not run the build preflight"
grep -q 'preflight-boot.sh" --entry' "$SRC_REPO/scripts/install.sh" && pass "install.sh arm runs the boot preflight on the armed entry" || fail "install.sh arm does not run the boot preflight"

expect_fail "install.sh arm asks for SERIAL_CAPTURE before changing anything" "SERIAL_CAPTURE is not set" \
  env -u SERIAL_CAPTURE KERNEL_TRACK=7 WORK=/nonexistent bash "$SRC_REPO/scripts/install.sh" arm acpi
grep -q 'SERIAL_CAPTURE=$SERIAL_CAPTURE NETCONSOLE=${NETCONSOLE:-} bash "$REPO/scripts/preflight-boot.sh"' "$SRC_REPO/scripts/install.sh" \
  && pass "install.sh arm passes SERIAL_CAPTURE and NETCONSOLE to the boot check" || fail "not passed through"

echo "-- patches that must stay on both tracks"
make_repo
expect_ok "this repository keeps them on both tracks" bash -c ". '$R/scripts/lib-preflight.sh'; pf_check_keep_patches '$R'; [ \$PF_FAILS = 0 ]"
rm "$R"/patches/6.18.*/post/*-PCI-sky1-poll-the-firmware-s-link-state-from-the-ACPI-scan-to-the-probe.patch
expect_fail "dropping the 6.18 link-poll diagnostic is refused" "track 6.18 is missing .*link-state" \
  bash -c ". '$R/scripts/lib-preflight.sh'; pf_check_keep_patches '$R'; [ \$PF_FAILS = 0 ]"
make_repo
P7=$(KERNEL_TRACK=7 WORK=/nonexistent bash -c ". '$R/kernel.conf' && echo \$LOCAL_PATCHES")
rm "$R/$P7"/*-PCI-sky1-poll-the-firmware-s-link-state-from-the-ACPI-scan-to-the-probe.patch
expect_fail "dropping the kernel 7 link-poll diagnostic is refused" "track 7 is missing .*link-state" \
  bash -c ". '$R/scripts/lib-preflight.sh'; pf_check_keep_patches '$R'; [ \$PF_FAILS = 0 ]"
make_repo
# track 7's folder comes from kernel.conf (LOCAL_PATCHES), not a fixed patches/7.3: moving the track to a new kernel
# is then a kernel.conf change and a folder rename
make_repo
git -C "$R" mv "$P7" patches/7.9; sed -i "s#^    LOCAL_PATCHES=$P7\$#    LOCAL_PATCHES=patches/7.9#" "$R/kernel.conf"
[ "$(bash -c ". '$R/scripts/lib-preflight.sh'; pf_patch_dirs '$R' 7")" = "$R/patches/7.9" ] \
  && pass "track 7's patch folder follows kernel.conf" || fail "pf_patch_dirs 7: $(bash -c ". '$R/scripts/lib-preflight.sh'; pf_patch_dirs '$R' 7")"
expect_ok "a renamed track 7 folder still passes the keep check" \
  bash -c ". '$R/scripts/lib-preflight.sh'; pf_check_keep_patches '$R'; [ \$PF_FAILS = 0 ]"

echo "-- scripts/preflight-build.sh"
make_repo
W=$T/work; mkdir -p "$W"; make_tree "$W" 7
cfg "$W/linux-$(kv_of 7)/.config" 7
( cd "$W/linux-$(kv_of 7)" && REPO=$R WORK=$W KERNEL_TRACK=7 bash -c ". '$R/kernel.conf'; . '$R/scripts/lib-guard.sh'; guard_write_source_stamp . '$W/linux-sky1'" )
run_pb() { env WORK="$W" "$@" bash "$R/scripts/preflight-build.sh"; }
echo 7 > "$W/.kernel-track"
expect_fail "a track remembered in the build folder is refused" "track is not named" run_pb env -u KERNEL_TRACK
rm "$W/.kernel-track"
expect_fail "JOBS above 6 is refused" "JOBS=12" run_pb KERNEL_TRACK=7 JOBS=12
expect_fail "ALLOW_FUZZ is refused" "ALLOW_FUZZ=1" run_pb KERNEL_TRACK=7 ALLOW_FUZZ=1
run_pb KERNEL_TRACK=7 > "$T/out" 2>&1
grep -q 'PASS kernel config: all' "$T/out" && pass "the tree's config is checked" || { fail "config not checked"; sed 's/^/      | /' "$T/out"; }
grep -q 'PASS track 6.18 keeps all' "$T/out" && pass "both tracks' patches are checked" || fail "patch check missing"
grep -q '^== build PREFLIGHT' "$T/out" && pass "verdict line" || fail "no verdict line"
grep -qE 'PASS [0-9]+ GB free for ' "$T/out" && pass "free space is read" || fail "free space: $(grep 'GB free' "$T/out")"
env WORK="$W/not-made-yet/sub" KERNEL_TRACK=7 bash "$R/scripts/preflight-build.sh" > "$T/out" 2>&1
grep -qE "PASS [0-9]+ GB free for $W/not-made-yet/sub" "$T/out" && pass "a build folder not made yet: its nearest existing parent is measured"   || fail "missing WORK: $(grep -E 'free' "$T/out")"
echo "-- --both-tracks: no KERNEL_TRACK needed, one build folder per track"
H=$T/home; mkdir -p "$H"
run_both() { env -u KERNEL_TRACK -u WORK HOME="$H" "$@" bash "$R/scripts/preflight-build.sh" --both-tracks; }
run_both > "$T/out" 2>&1
grep -q 'INFO both tracks: each is set from kernel.conf' "$T/out" && ! grep -q 'track is not named' "$T/out" && pass "the track is not asked for" || fail "track still required"
grep -q "FAIL track 7: $H/sky1-build-7/linux-$(ks_of 7).tar.xz missing" "$T/out" && grep -q "FAIL track 6.18: $H/sky1-build-6.18/linux-$(ks_of 6.18).tar.xz missing" "$T/out" \
  && pass "a missing tarball is reported in that track's own folder" || { fail "tarball paths"; sed 's/^/      | /' "$T/out" | tail -8; }
# stub kernel.org tarballs in ~/sky1-build-7 and ~/sky1-build-6.18, and a linux-sky1 checkout the copy is pinned to
for t in 7 6.18; do
  ks=$(ks_of $t); d=$H/sky1-build-$t; mkdir -p "$d/x/linux-$ks"; echo "VERSION = stub" > "$d/x/linux-$ks/Makefile"
  tar cJf "$d/linux-$ks.tar.xz" -C "$d/x" "linux-$ks"; rm -rf "$d/x"
done
make_linux_sky1 "$H/sky1-build-7"
sed -i "s/^SKY1_COMMIT=.*/SKY1_COMMIT=$(git -C "$H/sky1-build-7/linux-sky1" rev-parse HEAD)/" "$R/kernel.conf"
run_both > "$T/out" 2>&1
grep -q "PASS track 7: kernel.org source $H/sky1-build-7/" "$T/out" && grep -q "PASS track 6.18: kernel.org source $H/sky1-build-6.18/" "$T/out" \
  && pass "each track's tarball found in its own folder" || { fail "tarballs not found"; sed 's/^/      | /' "$T/out" | tail -12; }
grep -q "PASS track 6.18: linux-sky1 at" "$T/out" && pass "the one linux-sky1 checkout serves both tracks" || fail "linux-sky1 not found for 6.18"
# the stub source is not Linux, so the series cannot apply: the run reaches the apply step and fails it
grep -qE "FAIL track 7: .*patch failed" "$T/out" && grep -qE "FAIL track 6.18: .*(patch failed|no patches)" "$T/out" \
  && pass "both series are applied (and fail on a stub tree)" || { fail "apply step not reached"; sed 's/^/      | /' "$T/out" | tail -12; }
mkdir -p "$T/w618"; mv "$H/sky1-build-6.18/linux-$(ks_of 6.18).tar.xz" "$T/w618/"
run_both WORK618="$T/w618" > "$T/out" 2>&1
grep -q "PASS track 6.18: kernel.org source $T/w618/" "$T/out" && pass "WORK618 names the 6.18 folder" || fail "WORK618 not used"
echo "-- --both-tracks checks each track's own tree"
make_tree "$H/sky1-build-7" 7; cfg "$H/sky1-build-7/linux-$(kv_of 7)/.config" 7
run_both > "$T/out" 2>&1
grep -q "PASS track 7: $H/sky1-build-7/linux-$(kv_of 7) was made for this track" "$T/out" && pass "a current tree passes" || { fail "tree not checked"; sed 's/^/      | /' "$T/out" | sed -n '/kernel tree/,/machine/p'; }
grep -q "PASS track 7: kernel config: all" "$T/out" && pass "its config is checked" || fail "config not checked"
grep -q "INFO track 6.18: no tree" "$T/out" && pass "a track without a tree is noted" || fail "missing 6.18 tree not noted"
echo "# changed after the tree was made" >> "$R/kernel.conf"
run_both > "$T/out" 2>&1
grep -q "FAIL track 7: .*was made from other kernel inputs" "$T/out" && pass "a stale tree fails in --both-tracks mode" || { fail "stale tree not caught"; sed 's/^/      | /' "$T/out" | sed -n '/kernel tree/,/machine/p'; }
done_testing
