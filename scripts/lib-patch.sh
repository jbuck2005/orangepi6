# shellcheck shell=bash
# apply_sky1_patches <linux-sky1 dir> <log>: run inside the kernel tree. Needs REPO and kernel.conf.
#   6.18 track: <linux-sky1>/$SKY1_PATCHES, where a file in $REPO/$SKY1_REFRESHED replaces the upstream patch of
#               the same name, then $REPO/$SKY1_REFRESHED/post/*.patch.
#   7 track:    $REPO/$LOCAL_PATCHES (this repo's forward port) instead of the linux-sky1 series.
apply_sky1_patches() {
  local s=$1 log=$2 dir p up out n=0 r=0 f=0
  dir=$s/$SKY1_PATCHES
  [ -z "${LOCAL_PATCHES:-}" ] || dir=${REPO:?REPO not set}/$LOCAL_PATCHES
  ls "$dir"/*.patch >/dev/null 2>&1 || { echo "no patches in $dir"; return 1; }
  # A refreshed patch replaces the upstream patch of the same name. One whose name matches none (upstream renamed or
  # dropped it) would be skipped without a word, and the build would go on without it: stop instead.
  local nref=0 bad=0
  if [ -z "${LOCAL_PATCHES:-}" ] && [ -n "${SKY1_REFRESHED:-}" ]; then
    for p in "$REPO/$SKY1_REFRESHED"/*.patch; do
      [ -f "$p" ] || continue
      nref=$((nref+1))
      [ -f "$dir/${p##*/}" ] || { echo "refreshed patch $SKY1_REFRESHED/${p##*/} matches no patch in $dir (renamed or dropped upstream?)"; bad=1; }
    done
    [ "$bad" = 0 ] || return 1
  fi
  # $SKY1_REFRESHED/upstream.txt: Sky1 patches the kernel.org release already contains (a stable backport), one
  # file name per line. Each is skipped, but only if it reverses cleanly at its place in the series, which shows
  # the change is really in the tree; otherwise stop.
  local upl="" u nup=0
  if [ -z "${LOCAL_PATCHES:-}" ] && [ -n "${SKY1_REFRESHED:-}" ] && [ -f "$REPO/$SKY1_REFRESHED/upstream.txt" ]; then
    upl=$(grep -v '^[[:space:]]*\(#\|$\)' "$REPO/$SKY1_REFRESHED/upstream.txt" || true)
    for u in $upl; do
      [ -f "$dir/$u" ] || { echo "upstream.txt names $u, which is not in $dir"; return 1; }
    done
  fi
  : > "$log"
  for up in "$dir"/*.patch; do
    p=$up
    if [ -n "$upl" ] && grep -qxF "${up##*/}" <<<"$upl"; then
      git apply -R --check --whitespace=nowarn "$up" 2>/dev/null \
        || { echo "${up##*/} is listed in upstream.txt but is not in the tree"; return 1; }
      nup=$((nup+1)); echo "== UPSTREAM ${up##*/}" >> "$log"; continue
    fi
    if [ -z "${LOCAL_PATCHES:-}" ] && [ -n "${SKY1_REFRESHED:-}" ] && [ -f "$REPO/$SKY1_REFRESHED/${up##*/}" ]; then
      p=$REPO/$SKY1_REFRESHED/${up##*/}; r=$((r+1)); echo "== REFRESHED ${up##*/}" >> "$log"
    fi
    if git apply --whitespace=nowarn "$p" 2>/dev/null; then n=$((n+1)); continue; fi
    [ "${ALLOW_FUZZ:-0}" = 1 ] || { echo "patch failed: $p"; git apply --check --whitespace=nowarn "$p" 2>&1 | head -5; return 1; }
    if out=$(patch -p1 -F3 --no-backup-if-mismatch -r - < "$p" 2>&1) && ! grep -q FAILED <<<"$out"; then
      f=$((f+1)); { echo "== FUZZ ${p##*/}"; echo "$out"; } >> "$log"
    else
      { echo "== REJECT ${p##*/}"; echo "$out"; } >> "$log"; echo "patch rejected: $p (see $log)"; return 1
    fi
  done
  [ "$r" = "$nref" ] || { echo "$r of the $nref refreshed patches in $SKY1_REFRESHED were used"; return 1; }
  # patches this repo adds after the series, for API changes in $KV (none fuzzed)
  if [ -z "${LOCAL_PATCHES:-}" ] && [ -n "${SKY1_REFRESHED:-}" ]; then
    for p in "$REPO/$SKY1_REFRESHED"/post/*.patch; do
      [ -f "$p" ] || continue
      git apply --whitespace=nowarn "$p" || { echo "patch failed: $p"; return 1; }
      n=$((n+1)); echo "== ADDED ${p##*/}" >> "$log"
    done
  fi
  echo "patches: $n applied exactly from $dir ($r of them refreshed in this repo), $f with fuzz$([ "$nup" = 0 ] || echo ", $nup already in $KV (upstream.txt)") (see $log)"
}
