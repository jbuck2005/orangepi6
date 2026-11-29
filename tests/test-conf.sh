#!/bin/bash
# kernel.conf itself: every track resolves to a version, a patch set that exists, and a well-formed default release.
. "$(dirname "$0")/lib.sh"
tracks=$(KERNEL_TRACK=7 WORK=/nonexistent bash -c ". '$SRC_REPO/kernel.conf' && echo \$KERNEL_TRACKS")
[ -n "$tracks" ] && pass "KERNEL_TRACKS: $tracks" || fail "KERNEL_TRACKS empty"
seen=''
for t in $tracks; do
  # shellcheck disable=SC2016
  out=$(KERNEL_TRACK=$t WORK=/nonexistent bash -c ". '$SRC_REPO/kernel.conf' && echo \"\$KERNEL_TRACK|\$KV|\${LOCAL_PATCHES:-}|\${SKY1_REFRESHED:-}|\$RELEASE_TAG_DEFAULT\"")
  IFS='|' read -r tr kv lp rf tag <<<"$out"
  [ "$tr" = "$t" ] && pass "$t: resolves to itself" || fail "$t resolves to $tr"
  [[ "$kv" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] && pass "$t: KV $kv" || fail "$t: KV '$kv'"
  case " $seen " in *" $kv "*) fail "$t: KV $kv shared with another track (trees and asset names would collide)" ;; *) pass "$t: KV is unique" ;; esac
  seen="$seen $kv"
  for d in $lp $rf; do
    n=$(find "$SRC_REPO/$d" -name '*.patch' 2>/dev/null | wc -l)
    [ "$n" -gt 0 ] && pass "$t: $d has $n patches" || fail "$t: $d has no patches"
  done
  [[ "$tag" =~ ^v[0-9]{4}\.[0-9]{2}\.[0-9]{2}(\.[0-9]+)?$ ]] && pass "$t: RELEASE_TAG_DEFAULT $tag" || fail "$t: RELEASE_TAG_DEFAULT '$tag'"
done
done_testing
