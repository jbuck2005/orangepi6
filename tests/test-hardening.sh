#!/bin/bash
# Kernel hardening options (kernel.conf HARDEN_*, docs/HARDENING.md): the same on both tracks, applied and checked by
# 02-fetch-patch.sh, the options that must stay as they are never turned around, and shuffling on the command line.
. "$(dirname "$0")/lib.sh"
F="$SRC_REPO/scripts/02-fetch-patch.sh"
# shellcheck disable=SC2016
for t in 7 6.18; do
  out=$(KERNEL_TRACK=$t WORK=/nonexistent bash -c ". '$SRC_REPO/kernel.conf' && echo \"\$HARDEN_Y|\$HARDEN_N|\$HARDEN_KEEP_Y|\$HARDEN_KEEP_N|\$HARDEN_ON\"")
  IFS='|' read -r y n ky kn on <<<"$out"
  [ "$t" = 7 ] && { Y7=$y; N7=$n; } || { [ "$y|$n" = "$Y7|$N7" ] && pass "6.18 has the same hardening options as 7" || fail "tracks differ: '$y|$n' vs '$Y7|$N7'"; }
  for o in SLAB_FREELIST_HARDENED SLAB_FREELIST_RANDOM SHUFFLE_PAGE_ALLOCATOR INIT_ON_ALLOC_DEFAULT_ON SECURITY_YAMA; do
    grep -qw -- "--enable $o" <<<"$on" && pass "$t: enables $o" || fail "$t: does not enable $o"
  done
  grep -qw -- "--disable LEGACY_TIOCSTI" <<<"$on" && pass "$t: disables LEGACY_TIOCSTI" || fail "$t: LEGACY_TIOCSTI not disabled"
  for o in DEBUG_FS PANIC_ON_OOPS; do grep -qw "$o" <<<"$ky" && ! grep -qw -- "--disable $o" <<<"$on" && pass "$t: keeps $o on" || fail "$t: $o"; done
  for o in MODULE_SIG SECURITY_LOCKDOWN_LSM FORTIFY_SOURCE; do grep -qw "$o" <<<"$kn" && ! grep -qw -- "--enable $o" <<<"$on" && pass "$t: keeps $o off" || fail "$t: $o"; done
done
grep -qE '^[[:space:]]+\./scripts/config \$HARDEN_ON' "$F" && pass "02-fetch-patch.sh applies HARDEN_ON" || fail "02-fetch-patch.sh does not apply HARDEN_ON"
grep -q 'did not stay =y after olddefconfig' "$F" && grep -q 'must stay off' "$F" && pass "02-fetch-patch.sh checks the final .config" || fail "no check of the final .config"
! grep -qE '^[^#]*--enable (MODULE_SIG|SECURITY_LOCKDOWN_LSM|FORTIFY_SOURCE)( |$)' "$F" "$SRC_REPO/kernel.conf" && pass "nothing enables signing, lockdown or FORTIFY_SOURCE" || fail "signing, lockdown or FORTIFY_SOURCE enabled somewhere"
# the switch is part of the tree's input hash, so a baseline tree (KERNEL_HARDENING=0) is never packaged as hardened
grep -q "printf 'hardening=%s" "$SRC_REPO/scripts/lib-guard.sh" && pass "KERNEL_HARDENING is in the input hash" || fail "KERNEL_HARDENING not hashed"
# shellcheck disable=SC2016
h() { ( cd "$SRC_REPO" && KERNEL_TRACK=7 KERNEL_HARDENING=$1 WORK=/nonexistent bash -c '. kernel.conf; REPO=$PWD; . scripts/lib-guard.sh; guard_inputs_hash' ); }
[ "$(h 0)" != "$(h 1)" ] && pass "hash differs with and without hardening" || fail "same hash for KERNEL_HARDENING=0 and 1"
# the command line: shuffling on by default; HARDENING=speed (or /etc/sky1-hardening.conf) switches the costly ones off
I="$SRC_REPO/scripts/install.sh"
FUNCS=$(sed -n '/^die() /p;/^hardening_mode() {/,/^}/p;/^cmdline() {/,/^}/p' "$I")
cmd() {  # $1 = config file, $2 = HARDENING from the environment (or empty)
  # shellcheck disable=SC2016
  # under install.sh's own settings (errexit, nounset, pipefail): without them a failure there went unseen
  HARDENING_CONF=$1 HARDENING=$2 NETCON_CONF=/nonexistent bash -c 'set -euo pipefail; eval "$1"; cmdline acpi 1111' _ "$FUNCS" 2>&1
}
# hardening_mode called directly, as arm and default do: no file must mean "on", not a silent exit (2026-12-04)
hm() {  # $1 = config path; prints the mode and the exit status
  # shellcheck disable=SC2016
  HARDENING_CONF=$1 bash -c 'set -euo pipefail; eval "$1"; hardening_mode; echo "rc=0"' _ "$FUNCS" 2>&1; echo "status=$?"
}
o=$(hm /nonexistent); [ "$o" = $'on\nrc=0\nstatus=0' ] && pass "no config file: on (errexit, pipefail)" || fail "no config file: $o"
mkdir -p "$T/conf-dir"; o=$(hm "$T/conf-dir"); grep -q '^on$' <<<"$o" && grep -q 'status=0' <<<"$o" && pass "config path is a directory: on" || fail "config dir: $o"
: > "$T/empty.conf"; o=$(hm "$T/empty.conf"); grep -q '^on$' <<<"$o" && grep -q 'status=0' <<<"$o" && pass "empty config file: on" || fail "empty config: $o"
echo 'HARDENING=speed' > "$T/s.conf"; o=$(hm "$T/s.conf"); grep -q '^speed$' <<<"$o" && grep -q 'status=0' <<<"$o" && pass "config speed, under errexit: speed" || fail "speed config: $o"
echo 'HARDENING=fast' > "$T/b.conf"; o=$(hm "$T/b.conf"); grep -q 'must be on or speed' <<<"$o" && grep -q 'status=1' <<<"$o" && pass "a bad value still stops with its message" || fail "bad value: $o"
# the whole install.sh sourced (its own set -euo pipefail), the way arm calls it, with no config file
o=$(HARDENING_CONF=/nonexistent KERNEL_TRACK=7 WORK=/nonexistent bash -c ". '$I'; hardening_mode >/dev/null; echo reached" 2>&1)
[ "$o" = reached ] && pass "install.sh sourced: hardening_mode with no config file returns (arm goes on)" || fail "install.sh sourced, no config: $o"
if [ "$(id -u)" != 0 ]; then
  echo 'HARDENING=speed' > "$T/u.conf"; chmod 000 "$T/u.conf"; o=$(hm "$T/u.conf")
  grep -q '^on$' <<<"$o" && pass "unreadable config file: on" || fail "unreadable config: $o"
fi
c=$(cmd /nonexistent ""); grep -qw 'page_alloc.shuffle=1' <<<"$c" && ! grep -q 'init_on_alloc=0' <<<"$c" && pass "default: page_alloc.shuffle=1" || fail "default cmdline: $c"
c=$(cmd /nonexistent speed); grep -qw 'init_on_alloc=0' <<<"$c" && grep -qw 'hardened_usercopy=off' <<<"$c" && grep -qw 'page_alloc.shuffle=0' <<<"$c" && pass "HARDENING=speed switches the three off" || fail "speed cmdline: $c"
echo 'HARDENING=speed' > "$T/h.conf"; c=$(cmd "$T/h.conf" ""); grep -qw 'init_on_alloc=0' <<<"$c" && pass "speed from the config file" || fail "conf speed: $c"
echo 'HARDENING=$(touch /tmp/x)' > "$T/h.conf"; c=$(cmd "$T/h.conf" ""); grep -qw 'page_alloc.shuffle=1' <<<"$c" && pass "a config line that is not a plain word is ignored (never sourced)" || fail "conf injection: $c"
c=$(cmd /nonexistent off); grep -q 'must be on or speed' <<<"$c" && pass "an unknown mode is refused" || fail "unknown mode: $c"
bash -n "$SRC_REPO/bench/harden-ab.sh" && pass "bench/harden-ab.sh parses" || fail "bench/harden-ab.sh syntax"
done_testing
