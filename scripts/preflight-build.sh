#!/bin/bash
# Pre-build check: run before every kernel build. scripts/03-build.sh runs it (without --both-tracks) right before
# make, and stops when it fails. Each check prints PASS, FAIL, WARN or INFO the moment it is done; any FAIL exits 1.
#
#   KERNEL_TRACK=7 scripts/preflight-build.sh                 the build about to run (track named, as for a build)
#   KERNEL_TRACK=7 scripts/preflight-build.sh --both-tracks   also apply both tracks' patch series to scratch copies
#                                                             of kernel.org's source (needs both tarballs in $WORK,
#                                                             which 02-fetch-patch.sh leaves there; a few minutes)
#
# What it checks and why is in docs/BOOT-PREFLIGHT.md. The kernel config is only checked when the tree exists
# (02-fetch-patch.sh configures it, and checks the same rules itself).
set -uo pipefail
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
WORK=${WORK:-$HOME/sky1-build}
# shellcheck disable=SC1091
. "$REPO/kernel.conf"; . "$REPO/scripts/lib-guard.sh"; . "$REPO/scripts/lib-patch.sh"; . "$REPO/scripts/lib-preflight.sh"
BOTH=0
case "${1:-}" in --both-tracks) BOTH=1 ;; "") ;; *) echo "usage: KERNEL_TRACK=7|6.18 $0 [--both-tracks]" >&2; exit 2 ;; esac
TREE=$WORK/linux-$KV
echo "== build preflight, $(date '+%Y-%m-%d %H:%M:%S %Z'), track ${KERNEL_TRACK} (Linux $KV) in $WORK"

pf_section "what is being built"
if ( guard_track_explicit "a kernel build" ) 2>/dev/null; then pf PASS "track $KERNEL_TRACK named (KERNEL_TRACK, from ${KERNEL_TRACK_FROM:-?})"
else pf FAIL "the track is not named: run with KERNEL_TRACK=7 or KERNEL_TRACK=6.18 (a remembered track once built the wrong kernel)"; fi
[[ "$SKY1_COMMIT" =~ ^[0-9a-f]{40}$ ]] && pf PASS "Sky1 commit pinned in full (${SKY1_COMMIT:0:12})" || pf FAIL "kernel.conf SKY1_COMMIT is not a full commit"
d=$(guard_repo_dirty)
[ "$d" = no ] && pf PASS "repository clean at $(guard_repo_commit | cut -c1-12)" || pf WARN "repository has local changes (git status): fine for a test build, never for a release"
[ "${ALLOW_FUZZ:-0}" = 1 ] && pf FAIL "ALLOW_FUZZ=1: fuzzy patching once put an arm_scmi hunk in the wrong place (6.18.64)" || pf PASS "strict patching (no fuzz)"

pf_section "patches"
pf_check_keep_patches "$REPO"
for t in 7 6.18; do
  n=0; for d in $(pf_patch_dirs "$REPO" "$t"); do n=$((n + $(find "$d" -maxdepth 1 -name '*.patch' 2>/dev/null | wc -l))); done
  pf INFO "track $t: $n patch files in this repository"
done

pf_section "the kernel tree"
if [ -d "$TREE" ]; then
  if err=$( ( guard_check_tree "$TREE" source ) 2>&1 ); then pf PASS "$TREE was made for track $KERNEL_TRACK from this checkout's patches"
  else pf FAIL "$(sed 's/^GUARD: //' <<<"$err" | head -1)"; fi
  pf_check_config "$TREE/.config" "$KERNEL_TRACK" "${NIC_DRIVER:-r8169}"
else pf INFO "no tree $TREE yet (scripts/02-fetch-patch.sh makes it and checks its config)"; fi

pf_section "the machine"
J=${JOBS:-6}
[ "$J" -le 6 ] 2>/dev/null && pf PASS "make -j$J (6 or fewer)" || pf FAIL "JOBS=$J: builds run with -j6 at most (a full 12-core build hard-crashed the board)"
others=$(pgrep -a -x 'make|cc1|cc1plus' 2>/dev/null | grep -v "^$$ " | head -3 | paste -sd';' -)
[ -z "$others" ] && pf PASS "no other build running" || pf FAIL "another build is running (one build at a time): $others"
free=$(df -P -BG "$WORK" 2>/dev/null | awk 'NR==2 {print $4+0}')
[ "${free:-0}" -ge 20 ] && pf PASS "${free} GB free in $WORK (20 needed)" || pf FAIL "only ${free:-?} GB free in $WORK (a tree and build need about 20)"
if [ -n "${TMUX:-}${STY:-}${INVOCATION_ID:-}" ] || ! [ -t 0 ]; then pf PASS "not tied to an interactive terminal (tmux, screen, systemd or a script)"
else pf WARN "running in an interactive terminal: a dropped ssh session kills the build mid-run; use tmux or systemd-run"; fi
if why=$(board_problem); then
  # building on the board itself: the SSD is the part that overheats under a long build
  n=""; for h in /sys/class/hwmon/hwmon*; do [ "$(cat "$h/name" 2>/dev/null)" = nvme ] && n=$(( $(cat "$h/temp1_input") / 1000 )); done
  if [ -z "$n" ]; then pf WARN "on the board, but no NVMe temperature sensor"
  elif [ "$n" -ge 70 ]; then pf FAIL "on the board with the SSD at ${n} C: cool it first (warning 75 C, critical 80 C)"
  else pf PASS "on the board, SSD at ${n} C"; fi
  pf INFO "on the board: the SSD needs its fan for a whole build (82 C in a closed case)"
else pf INFO "not on the board ($why)"; fi
sy=$(timedatectl show -p NTPSynchronized --value 2>/dev/null)
[ "$sy" = yes ] && pf PASS "clock synced" || pf WARN "clock not NTP-synced: make compares file times"

if [ "$BOTH" = 1 ]; then
  pf_section "both tracks' patch series apply exactly"
  [ -d "$WORK/linux-sky1" ] && [ "$(git -C "$WORK/linux-sky1" rev-parse HEAD 2>/dev/null)" = "$SKY1_COMMIT" ] \
    && pf PASS "linux-sky1 at ${SKY1_COMMIT:0:12}" || pf FAIL "$WORK/linux-sky1 is missing or not at $SKY1_COMMIT (run 02-fetch-patch.sh once)"
  for t in 7 6.18; do
    ( # each track in its own shell: kernel.conf sets the track's variables
      KERNEL_TRACK=$t; . "$REPO/kernel.conf"
      tb=$WORK/linux-$KV.tar.xz; s=$(mktemp -d "$WORK/preflight-apply.XXXXXX")
      trap 'rm -rf "$s"' EXIT
      [ -f "$tb" ] || { echo "FAIL track $t: $tb missing (KERNEL_TRACK=$t scripts/02-fetch-patch.sh downloads and checks it)"; exit 1; }
      echo "   track $t: unpacking $tb ..."
      tar xf "$tb" -C "$s" || { echo "FAIL track $t: cannot unpack $tb"; exit 1; }
      cd "$s/linux-$KV" || exit 1
      echo "   track $t: applying patches ..."
      if out=$(ALLOW_FUZZ=0 apply_sky1_patches "$WORK/linux-sky1" "$s/patch.log" 2>&1); then echo "PASS track $t: $out"
      else echo "FAIL track $t: $(tail -3 <<<"$out" | paste -sd' ' -)"; exit 1; fi
    ) > "$WORK/preflight-apply-$t.out" 2>&1 &
    pid=$!
    while kill -0 "$pid" 2>/dev/null; do sleep 15; [ -s "$WORK/preflight-apply-$t.out" ] && tail -1 "$WORK/preflight-apply-$t.out"; done
    wait "$pid"
    r=$(grep -E '^(PASS|FAIL) ' "$WORK/preflight-apply-$t.out" | tail -1)
    [ -n "$r" ] || r="FAIL track $t: no result (see $WORK/preflight-apply-$t.out)"
    pf "${r%% *}" "${r#* }"
  done
fi

pf_result build
