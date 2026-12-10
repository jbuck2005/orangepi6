#!/bin/bash
# Pre-build check: run before every kernel build. scripts/03-build.sh runs it (without --both-tracks) right before
# make, and stops when it fails. Each check prints PASS, FAIL, WARN or INFO the moment it is done; any FAIL exits 1.
#
#   KERNEL_TRACK=7 scripts/preflight-build.sh                 the build about to run (track named, as for a build)
#   scripts/preflight-build.sh --both-tracks                  apply both tracks' patch series to scratch copies of
#                                                             kernel.org's source (a few minutes); with KERNEL_TRACK
#                                                             (and WORK) also the checks of that track's build
#
# --both-tracks needs each track's kernel.org tarball (linux-<KSRC>.tar.xz, kernel.conf) and a linux-sky1 checkout at the pinned
# commit, as 02-fetch-patch.sh leaves them in a build folder. Each track's folder is the first of: WORK7 / WORK618
# (WORK for that track), $WORK, $WORK-<track>, ~/sky1-build-<track>, ~/sky1-build that has the tarball. So one
# folder per track (~/sky1-build-7, ~/sky1-build-6.18) and one shared folder both work.
#
# What it checks and why is in docs/BOOT-PREFLIGHT.md. The kernel config is only checked when the tree exists
# (02-fetch-patch.sh configures it, and checks the same rules itself).
set -uo pipefail
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
WORK_GIVEN=${WORK:-}
WORK=${WORK:-$HOME/sky1-build}
# shellcheck disable=SC1091
. "$REPO/kernel.conf"; . "$REPO/scripts/lib-guard.sh"; . "$REPO/scripts/lib-patch.sh"; . "$REPO/scripts/lib-preflight.sh"
BOTH=0
case "${1:-}" in --both-tracks) BOTH=1 ;; "") ;; *) echo "usage: KERNEL_TRACK=7|6.18 $0 [--both-tracks]" >&2; exit 2 ;; esac
TREE=$WORK/linux-$KV
# --both-tracks without KERNEL_TRACK: no single build is about to run, so its tree and track checks are left out
SINGLE=1; [ "$BOTH" = 1 ] && [ "${KERNEL_TRACK_FROM:-}" != env ] && SINGLE=0
if [ "$SINGLE" = 1 ]; then echo "== build preflight, $(date '+%Y-%m-%d %H:%M:%S %Z'), track ${KERNEL_TRACK} (Linux $KV) in $WORK"
else echo "== build preflight, $(date '+%Y-%m-%d %H:%M:%S %Z'), both tracks"; fi

pf_section "what is being built"
if [ "$SINGLE" = 0 ]; then pf INFO "both tracks: each is set from kernel.conf below (KERNEL_TRACK not needed)"
elif ( guard_track_explicit "a kernel build" ) 2>/dev/null; then pf PASS "track $KERNEL_TRACK named (KERNEL_TRACK, from ${KERNEL_TRACK_FROM:-?})"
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

# track_work <track> <KV> [<KSRC>]: the build folder that holds that track's tarball or tree (see the top of this file)
track_work() {
  local t=$1 kv=$2 ks=${3:-$2} v d
  v=WORK${t//./}; v=${!v:-}
  if [ -n "$v" ]; then echo "$v"; return; fi
  for d in ${WORK_GIVEN:+"$WORK_GIVEN" "$WORK_GIVEN-$t"} "$HOME/sky1-build-$t" "$HOME/sky1-build"; do
    { [ -f "$d/linux-$ks.tar.xz" ] || [ -d "$d/linux-$kv" ]; } && { echo "$d"; return; }
  done
  echo "${WORK_GIVEN:-$HOME/sky1-build-$t}"
}
# sky1_checkout <dir...>: the first linux-sky1 at the pinned commit in those folders
sky1_checkout() {
  local d
  for d in "$@"; do
    [ "$(git -C "$d/linux-sky1" rev-parse HEAD 2>/dev/null)" = "$SKY1_COMMIT" ] && { echo "$d/linux-sky1"; return 0; }
  done
  return 1
}

# check_tree <track> <work>: the tree checks of one track's build folder, in a shell of its own (kernel.conf sets the
# track's variables); prints pf-style "STATUS text" lines
check_tree() {
  ( KERNEL_TRACK=$1 WORK=$2; . "$REPO/kernel.conf"; . "$REPO/scripts/lib-guard.sh"; . "$REPO/scripts/lib-preflight.sh"
    t=$WORK/linux-$KV
    if [ ! -d "$t" ]; then echo "INFO track $1: no tree $t (02-fetch-patch.sh makes it)"; exit 0; fi
    if err=$( ( guard_check_tree "$t" source ) 2>&1 ); then echo "PASS track $1: $t was made for this track from this checkout's patches"
    else echo "FAIL track $1: $(sed 's/^GUARD: //' <<<"$err" | head -1)"; fi
    pf() { echo "$1 track $KERNEL_TRACK: ${*:2}"; }
    pf_check_config "$t/.config" "$KERNEL_TRACK" "${NIC_DRIVER:-r8169}" || true
  )
}
pf_section "the kernel tree"
if [ "$SINGLE" = 0 ]; then
  for t in 7 6.18; do
    read -r kv ks < <(KERNEL_TRACK=$t WORK=/nonexistent bash -c ". '$REPO/kernel.conf' && echo \$KV \$KSRC")
    while read -r st rest; do [ -n "$st" ] && pf "$st" "$rest"; done < <(check_tree "$t" "$(track_work "$t" "$kv" "$ks")")
  done
elif [ -d "$TREE" ]; then
  if err=$( ( guard_check_tree "$TREE" source ) 2>&1 ); then pf PASS "$TREE was made for track $KERNEL_TRACK from this checkout's patches"
  else pf FAIL "$(sed 's/^GUARD: //' <<<"$err" | head -1)"; fi
  pf_check_config "$TREE/.config" "$KERNEL_TRACK" "${NIC_DRIVER:-r8169}"
else pf INFO "no tree $TREE yet (scripts/02-fetch-patch.sh makes it and checks its config)"; fi

pf_section "the machine"
J=${JOBS:-6}
[ "$J" -le 6 ] 2>/dev/null && pf PASS "make -j$J (6 or fewer)" || pf FAIL "JOBS=$J: builds run with -j6 at most (a full 12-core build hard-crashed the board)"
others=$(pgrep -a -x 'make|cc1|cc1plus' 2>/dev/null | grep -v "^$$ " | head -3 | paste -sd';' -)
[ -z "$others" ] && pf PASS "no other build running" || pf FAIL "another build is running (one build at a time): $others"
if [ "$SINGLE" = 1 ]; then
  # WORK may not exist yet (the build makes it): measure the nearest folder that does.
  at=$WORK; while [ ! -d "$at" ] && [ "$at" != / ] && [ -n "$at" ]; do at=$(dirname "$at"); done
  free=$(df -P -BG "$at" 2>/dev/null | awk 'NR==2 {print $4+0}')
  if [ -z "$free" ]; then pf FAIL "could not read the free space for $WORK"
  elif [ "$free" -ge 20 ]; then pf PASS "${free} GB free for $WORK (20 needed)"
  else pf FAIL "only ${free} GB free for $WORK (a tree and build need about 20)"; fi
fi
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
  for t in 7 6.18; do
    read -r kv ks < <(KERNEL_TRACK=$t WORK=/nonexistent bash -c ". '$REPO/kernel.conf' && echo \$KV \$KSRC")
    tw=$(track_work "$t" "$kv" "$ks")
    if [ -f "$tw/linux-$ks.tar.xz" ]; then pf PASS "track $t: kernel.org source $tw/linux-$ks.tar.xz"
    else pf FAIL "track $t: $tw/linux-$ks.tar.xz missing (KERNEL_TRACK=$t WORK=$tw scripts/02-fetch-patch.sh downloads and checks it; or set WORK${t//./} to the folder that has it)"; continue; fi
    if sky=$(sky1_checkout "$tw" ${WORK_GIVEN:+"$WORK_GIVEN"} "$HOME/sky1-build-7" "$HOME/sky1-build-6.18" "$HOME/sky1-build"); then pf PASS "track $t: linux-sky1 at ${SKY1_COMMIT:0:12} ($sky)"
    else pf FAIL "track $t: no linux-sky1 at $SKY1_COMMIT in $tw (run 02-fetch-patch.sh once)"; continue; fi
    out=$tw/preflight-apply-$t.out
    ( # each track in its own shell: kernel.conf sets the track's variables
      KERNEL_TRACK=$t; . "$REPO/kernel.conf"
      s=$(mktemp -d "$tw/preflight-apply.XXXXXX") || { echo "FAIL track $t: cannot make a scratch folder in $tw"; exit 1; }
      trap 'rm -rf "$s"' EXIT
      echo "   track $t: unpacking linux-$KSRC.tar.xz ..."
      guard_unpack_kernel "$tw/linux-$KSRC.tar.xz" "$s" || { echo "FAIL track $t: cannot unpack $tw/linux-$KSRC.tar.xz"; exit 1; }
      cd "$s/linux-$KV" || exit 1
      echo "   track $t: applying patches ..."
      if res=$(ALLOW_FUZZ=0 apply_sky1_patches "$sky" "$s/patch.log" 2>&1); then echo "PASS track $t: $res"
      else echo "FAIL track $t: $(head -2 <<<"$res" | paste -sd' ' -)"; exit 1; fi
    ) > "$out" 2>&1 &
    pid=$!
    i=0; while kill -0 "$pid" 2>/dev/null; do sleep 1; i=$((i + 1)); [ $((i % 15)) = 0 ] && [ -s "$out" ] && tail -1 "$out"; done
    wait "$pid"
    r=$(grep -E '^(PASS|FAIL) ' "$out" | tail -1)
    [ -n "$r" ] || r="FAIL track $t: no result (see $out)"
    pf "${r%% *}" "${r#* }"
  done
fi

pf_result build
