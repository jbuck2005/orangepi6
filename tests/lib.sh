# shellcheck shell=bash
# Test helpers (sourced by tests/test-*.sh through tests/run.sh). No board, no network, no kernel build: every test
# runs on stub build folders and a throw-away copy of this repository.
set -uo pipefail
SRC_REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
FAILS=0 PASSES=0
pass() { PASSES=$((PASSES + 1)); echo "  pass: $*"; }
fail() { FAILS=$((FAILS + 1)); echo "  FAIL: $*"; }
# expect_ok <name> <cmd...> / expect_fail <name> <pattern> <cmd...>: run cmd, output in $T/out
expect_ok() {
  local n=$1; shift
  if "$@" > "$T/out" 2>&1; then pass "$n"; else fail "$n (exit $?)"; sed 's/^/      | /' "$T/out" | tail -15; fi
}
expect_fail() {
  local n=$1 pat=$2; shift 2
  if "$@" > "$T/out" 2>&1; then fail "$n (succeeded, should have failed)"; sed 's/^/      | /' "$T/out" | tail -15
  elif grep -qE -- "$pat" "$T/out"; then pass "$n"
  else fail "$n (failed, but without /$pat/)"; sed 's/^/      | /' "$T/out" | tail -15; fi
}
done_testing() { echo "  $PASSES passed, $FAILS failed"; [ "$FAILS" = 0 ]; }

# A clean git copy of this repository (with uncommitted changes, so tests see the code under test) at $T/repo.
make_repo() {
  R=$T/repo; rm -rf "$R"; mkdir -p "$R"
  ( cd "$SRC_REPO" && { git ls-files -z; git ls-files -z --others --exclude-standard; } | xargs -0 -I{} cp --parents -p {} "$R/" ) 2>/dev/null
  git -C "$R" init -q && git -C "$R" add -A && git -C "$R" -c user.name=t -c user.email=t@t commit -qm base
}
commit_repo() { git -C "$R" add -A && git -C "$R" -c user.name=t -c user.email=t@t commit -qm "${1:-change}"; }

# KV for a track, from the real kernel.conf
kv_of() { KERNEL_TRACK=$1 WORK=/nonexistent bash -c ". '$SRC_REPO/kernel.conf' && echo \$KV"; }
# the version in that track's kernel.org tarball name (KSRC: X.Y for a mainline X.Y.0 release, else KV)
ks_of() { KERNEL_TRACK=$1 WORK=/nonexistent bash -c ". '$SRC_REPO/kernel.conf' && echo \$KSRC"; }

# the neutral builder identity a release Image must carry (kernel.conf)
builder() { KERNEL_TRACK=7 WORK=/nonexistent bash -c ". '$SRC_REPO/kernel.conf' && echo \$BUILD_USER@\$BUILD_HOST"; }

# make_linux_sky1 <work>: a stub linux-sky1 git checkout (HEAD stands in for SKY1_COMMIT)
make_linux_sky1() {
  local w=$1/linux-sky1; mkdir -p "$w/patches" "$w/config"
  echo "CONFIG_X=y" > "$w/config/config.sky1"; echo "CONFIG_X=y" > "$w/config/config.sky1-next"
  git -C "$w" init -q && git -C "$w" add -A && git -C "$w" -c user.name=t -c user.email=t@t commit -qm sky1
}

# make_tree <work> <track> [image release]: a stub built kernel tree, stamped by the real lib-guard.sh as
# 02-fetch-patch.sh + 03-build.sh would stamp it, from the repository at $R.
make_tree() {
  local w=$1 t=$2 kv; kv=$(kv_of "$t"); local rel=${3:-$kv-sky1} s=$1/linux-$kv
  mkdir -p "$s/include/config" "$s/arch/arm64/boot/dts/cix"
  echo "$kv-sky1" > "$s/include/config/kernel.release"
  printf 'MZ\0\0Linux version %s (%s) #1 SMP\0pad\n' "$rel" "$(builder)" > "$s/arch/arm64/boot/Image"
  echo "dtb $t" > "$s/arch/arm64/boot/dts/cix/sky1-orangepi-6.dtb"
  echo "CONFIG_LOCALVERSION=\"-sky1\"" > "$s/.config"
  [ -d "$w/linux-sky1" ] || make_linux_sky1 "$w"
  printf '# system toolchain\nexport CC=gcc\nexport HOSTCC=gcc\n' > "$w/env.sh"
  ( REPO=$R WORK=$w KERNEL_TRACK=$t
    # shellcheck disable=SC1091
    . "$R/kernel.conf"; . "$R/scripts/lib-guard.sh"
    guard_write_source_stamp "$s" "$w/linux-sky1"; guard_record_build "$s" )
}
