#!/bin/bash
# Kernel track resolution (kernel.conf) and the explicit-track guard on every build, stage and package step.
# Regression for the v2026.11.29 incident: a "kernel 7" build in a folder last installed with 6.18 built 6.18.64.
. "$(dirname "$0")/lib.sh"
make_repo
resolve() {  # $1 = WORK; env KERNEL_TRACK optional; prints "track from kv"
  WORK=$1 bash -c ". '$R/kernel.conf' && echo \"\$KERNEL_TRACK \$KERNEL_TRACK_FROM \$KV\""
}
W=$T/w; mkdir -p "$W"
[ "$(resolve "$W")" = "7 default $(kv_of 7)" ] && pass "empty folder: default track 7" || fail "default: $(resolve "$W")"
[ "$(KERNEL_TRACK=6.18 resolve "$W")" = "6.18 env $(kv_of 6.18)" ] && pass "KERNEL_TRACK=6.18 from env" || fail "env 6.18"
[ "$(KERNEL_TRACK=lts resolve "$W")" = "6.18 env $(kv_of 6.18)" ] && pass "alias lts -> 6.18" || fail "alias"
echo 6.18 > "$W/.kernel-track"
[ "$(resolve "$W")" = "6.18 remembered $(kv_of 6.18)" ] && pass "remembered track is reported as remembered" || fail "remembered"
[ "$(KERNEL_TRACK=7 resolve "$W")" = "7 env $(kv_of 7)" ] && pass "env beats remembered" || fail "env vs remembered"
W2=$T/w2; mkdir -p "$W2"; touch "$W2/.setup-stage"
[ "$(resolve "$W2")" = "6.18 legacy $(kv_of 6.18)" ] && pass "legacy 6.18 marker" || fail "legacy"
[ "$(KERNEL_TRACK=7.4rc resolve "$W")" = "7.4rc env 7.4.0-rc6" ] && pass "exploratory 7.4rc track resolves" || fail "7.4rc: $(KERNEL_TRACK=7.4rc resolve "$W")"
[ "$(KERNEL_TRACK=7.4rc WORK="$W" bash -c ". '$R/kernel.conf' && echo \$KERNEL_RC_TAG \$LOCAL_PATCHES")" = "v7.4-rc6 patches/7.4-rc6" ] && pass "7.4rc takes the signed rc tag and its own patches" || fail "7.4rc tag/patches"
[ -z "$(KERNEL_TRACK=7 WORK="$W" bash -c ". '$R/kernel.conf' && echo \$KERNEL_RC_TAG")" ] && pass "release track 7 has no rc tag" || fail "track 7 rc tag"
case " $(WORK="$W" bash -c ". '$R/kernel.conf' && echo \$KERNEL_TRACKS") " in *" 7.4rc "*) fail "7.4rc is in KERNEL_TRACKS" ;; *) pass "7.4rc is not a release track" ;; esac
expect_fail "unknown track is an error" "unknown KERNEL_TRACK" env KERNEL_TRACK=8 WORK="$W" bash -c ". '$R/kernel.conf'"

# The incident: no KERNEL_TRACK, $WORK remembers 6.18. Every step that makes a kernel must refuse.
for step in source build fetch stage default all; do
  expect_fail "setup.sh $step refuses a remembered track" "GUARD: .*needs the kernel track named" \
    env -u KERNEL_TRACK WORK="$W" bash "$R/scripts/setup.sh" "$step"
done
expect_fail "setup.sh --prebuilt refuses a remembered track" "needs the kernel track named" \
  env -u KERNEL_TRACK WORK="$W" bash "$R/scripts/setup.sh" --prebuilt
expect_fail "02-fetch-patch.sh refuses a remembered track" "needs the kernel track named" \
  env -u KERNEL_TRACK WORK="$W" bash "$R/scripts/02-fetch-patch.sh"
expect_fail "03-build.sh refuses a remembered track" "needs the kernel track named" \
  env -u KERNEL_TRACK WORK="$W" bash "$R/scripts/03-build.sh"
expect_fail "03-build.sh refuses the legacy marker" "needs the kernel track named" \
  env -u KERNEL_TRACK WORK="$W2" bash "$R/scripts/03-build.sh"
[ ! -e "$W/linux-$(kv_of 6.18)" ] && [ ! -e "$W/linux-$(kv_of 7)" ] && pass "nothing was made by the refused steps" || fail "a refused step made a tree"
# package-release never takes a default either
expect_fail "package-release.sh refuses a remembered track" "packaging a release needs the kernel track" \
  env -u KERNEL_TRACK WORK="$W" bash "$R/scripts/package-release.sh" v2026.11.29
expect_fail "package-release.sh refuses the default track" "packaging a release needs the kernel track" \
  env -u KERNEL_TRACK WORK="$T/empty" bash "$R/scripts/package-release.sh" v2026.11.29
expect_fail "package-release.sh refuses the exploratory 7.4rc track" "not a release track" \
  env KERNEL_TRACK=7.4rc WORK="$W" bash "$R/scripts/package-release.sh" v2026.11.29
expect_fail "package-release.sh refuses a malformed tag" "is not vYYYY" \
  env KERNEL_TRACK=7 WORK="$W" bash "$R/scripts/package-release.sh" 2026.11.29
# an explicit track with no tree for it: refused by the tree check, before any make
expect_fail "03-build.sh: KERNEL_TRACK=7 with only a 6.18 tree" "no kernel tree" \
  env KERNEL_TRACK=7 WORK="$W" bash "$R/scripts/03-build.sh"
done_testing
