#!/bin/bash
# The kernel tree stamp (scripts/lib-guard.sh): a tree is only built, staged or packaged when it was made for the
# requested track from the checkout's current kernel inputs, and is unchanged since its build.
. "$(dirname "$0")/lib.sh"
make_repo
check() {  # $1 = track, $2 = WORK, $3 = phase
  KERNEL_TRACK=$1 WORK=$2 REPO=$R bash -c ". '$R/kernel.conf'; . '$R/scripts/lib-guard.sh'; guard_check_tree \"\$WORK/linux-\$KV\" $3"
}
for t in 7 6.18; do
  kv=$(kv_of "$t"); W=$T/w-$t; mkdir -p "$W"; make_tree "$W" "$t"
  expect_ok "$t: fresh tree passes the built check" check "$t" "$W" built
  expect_ok "$t: fresh tree passes the install check" check "$t" "$W" install
  o=7; [ "$t" = 7 ] && o=6.18
  expect_fail "$t: the other track finds no tree of its own" "no kernel tree" check "$o" "$W" built
  # a tree stamped for the other track but sitting at this track's path (copied or renamed by hand)
  W3=$T/w3-$t; mkdir -p "$W3"; make_tree "$W3" "$o"; mv "$W3/linux-$(kv_of "$o")" "$W3/linux-$kv"
  expect_fail "$t: a tree made for $o is refused" "was made for track '$o'" check "$t" "$W3" built
  # Image built for another release
  W4=$T/w4-$t; mkdir -p "$W4"; make_tree "$W4" "$t" "$(kv_of "$o")-sky1"
  expect_fail "$t: an Image with another version string is refused" "Image says 'Linux version" check "$t" "$W4" built
  # Image replaced after the recorded build
  cp -p "$W/linux-$kv/arch/arm64/boot/Image" "$T/img"; echo x >> "$W/linux-$kv/arch/arm64/boot/Image"
  expect_fail "$t: an Image changed after the build is refused" "Image changed after" check "$t" "$W" built
  cp -p "$T/img" "$W/linux-$kv/arch/arm64/boot/Image"
  echo "CONFIG_Y=y" >> "$W/linux-$kv/.config"
  expect_fail "$t: a .config changed after the build is refused" ".config changed after the build" check "$t" "$W" built
  sed -i '$d' "$W/linux-$kv/.config"
  expect_ok "$t: restored tree passes again" check "$t" "$W" built
  echo "$kv-sky1+" > "$W/linux-$kv/include/config/kernel.release"
  expect_fail "$t: a wrong kernel.release is refused" "kernel.release is $kv-sky1\+" check "$t" "$W" install
  echo "$kv-sky1" > "$W/linux-$kv/include/config/kernel.release"
  rm "$W/linux-$kv/.orangepi6-stamp"
  expect_fail "$t: a tree without a stamp is refused" "has no .orangepi6-stamp" check "$t" "$W" install
  make_tree "$W" "$t"
done

# track 7's own patch folder, as kernel.conf names it (patches/7.3 today)
P7=$(KERNEL_TRACK=7 WORK=/nonexistent bash -c ". '$R/kernel.conf' && echo \$LOCAL_PATCHES")
# kernel inputs changed after the tree was made: only that track's tree goes stale
W=$T/inputs; mkdir -p "$W"; make_tree "$W" 7; make_tree "$W" 6.18
p=$(find "$R/$P7" -name '*.patch' | sort | head -1)
echo "# changed" >> "$p"; commit_repo "change a track 7 patch"
expect_fail "7: a changed track 7 patch makes the 7 tree stale" "other kernel inputs" check 7 "$W" built
expect_ok "6.18: a track 7 patch change leaves the 6.18 tree current" check 6.18 "$W" built
p=$(find "$R/patches/6.18.66" -name '*.patch' | sort | head -1)
echo "# changed" >> "$p"
expect_fail "6.18: an uncommitted 6.18 patch edit makes it stale" "other kernel inputs" check 6.18 "$W" built
git -C "$R" checkout -q -- patches/6.18.66
touch "$R/$P7/9999-stray.patch"
W5=$T/stray; mkdir -p "$W5"; make_tree "$W5" 7; rm "$R/$P7/9999-stray.patch"
expect_fail "7: a stray untracked patch counts as an input" "other kernel inputs" check 7 "$W5" built
echo "# docs" >> "$R/README.md"; commit_repo "docs only"
W6=$T/docs; mkdir -p "$W6"; make_tree "$W6" 7; echo "# more docs" >> "$R/README.md"; commit_repo "docs again"
expect_ok "7: a docs-only commit does not make the tree stale" check 7 "$W6" built

# setup.sh skips a step only when it is done for the current inputs
W=$T/setup; mkdir -p "$W"; make_tree "$W" 7
expect_ok "setup.sh source: current tree is already done" env KERNEL_TRACK=7 WORK="$W" bash "$R/scripts/setup.sh" source
grep -q "already done for track 7" "$T/out" && pass "  ... and says so with the track" || fail "no 'already done' line"
expect_ok "setup.sh build: current build is already done" env KERNEL_TRACK=7 WORK="$W" bash "$R/scripts/setup.sh" build
p=$(find "$R/$P7" -name '*.patch' | sort | head -1); echo "# again" >> "$p"; commit_repo "patch again"
# stale now: setup.sh must run source again (it fails here on the stub linux-sky1, which is the point: it ran)
env KERNEL_TRACK=7 WORK="$W" bash "$R/scripts/setup.sh" source > "$T/out" 2>&1
grep -q "^== source" "$T/out" && ! grep -q "already done" "$T/out" && pass "setup.sh source: changed patches redo the source" \
  || { fail "stale source was skipped"; cat "$T/out"; }
expect_fail "setup.sh build: changed patches refuse the old tree" "other kernel inputs" \
  env KERNEL_TRACK=7 WORK="$W" bash "$R/scripts/setup.sh" build
# stage markers hold the installed Image; a legacy (empty) marker or a new Image means "not done"
W=$T/stage; mkdir -p "$W"; make_tree "$W" 7; kv=$(kv_of 7); touch "$W/.setup-$kv-stage"
is_done_stage() { KERNEL_TRACK=7 WORK=$W REPO=$R bash -c "
  set -- check; . <(sed -n '/^set -euo/,/^preflight()/p' '$R/scripts/setup.sh' | sed '\$d; s|^REPO=.*|REPO=$R|'); is_done stage"; }
is_done_stage && fail "an empty stage marker counts as done" || pass "an empty (old) stage marker is not done"
sha256sum < "$W/linux-$kv/arch/arm64/boot/Image" | cut -d' ' -f1 > "$W/.setup-$kv-stage"
is_done_stage && pass "a stage marker with the current Image is done" || fail "current stage marker not done"
make_tree "$W" 7 "$kv-sky1"; printf 'Linux version %s-sky1 (%s) #2\n' "$kv" "$(builder)" > "$W/linux-$kv/arch/arm64/boot/Image"
is_done_stage && fail "a new Image still counts as staged" || pass "a new Image means stage runs again"
# switching the installed track needs FORCE=1
W=$T/switch; mkdir -p "$W"; make_tree "$W" 6.18; echo 7 > "$W/.kernel-track"
expect_fail "stage of 6.18 over an installed 7 needs FORCE=1" "switching to 6.18 needs FORCE=1" \
  env KERNEL_TRACK=6.18 WORK="$W" bash -c "uname() { echo other; }; export -f uname; bash '$R/scripts/setup.sh' stage"
# an r8125 build (NIC_DRIVER=r8125) is a different kernel: its tree is not taken for an r8169 one, and back
W=$T/nic; mkdir -p "$W"; make_tree "$W" 7
nic() { NIC_DRIVER=$1 check 7 "$W" built; }
expect_fail "7: an r8169 tree is stale for NIC_DRIVER=r8125" "other kernel inputs" nic r8125
expect_ok "7: and current again for the default r8169" nic r8169
# a stamp completed by 03-build.sh keeps the tree's file mode and is made in the tree, not in /tmp
( umask 022; W=$T/mode; mkdir -p "$W"; make_tree "$W" 7 )
[ "$(stat -c %a "$T/mode/linux-$(kv_of 7)/.orangepi6-stamp")" = 644 ] && pass "the stamp is 644 after guard_record_build (was 600 from mktemp)" \
  || fail "stamp mode $(stat -c %a "$T/mode/linux-$(kv_of 7)/.orangepi6-stamp")"
! grep -q 'mktemp' <(sed -n '/^stamp_set() {/,/^}/p' "$R/scripts/lib-guard.sh") && pass "  stamp_set writes beside the stamp" || fail "stamp_set uses mktemp"
done_testing
