#!/bin/bash
# patches/6.18-untested/ (frozen 6.18 track): no build, setup, packaging or release script may apply it.
. "$(dirname "$0")/lib.sh"
D=patches/6.18-untested
[ -f "$SRC_REPO/$D/README.md" ] && pass "$D has its README" || fail "$D/README.md missing"
hits=$(grep -rln "6.18-untested" "$SRC_REPO/scripts" "$SRC_REPO/packaging" "$SRC_REPO/kernel.conf" "$SRC_REPO/initramfs" 2>/dev/null)
[ -z "$hits" ] && pass "no script names $D" || fail "scripts name $D: $hits"
# shellcheck disable=SC2016
for t in 7 6.18; do
  dirs=$(KERNEL_TRACK=$t WORK=/nonexistent bash -c ". '$SRC_REPO/kernel.conf' && echo \"\${LOCAL_PATCHES:-} \${SKY1_REFRESHED:-}\"")
  case " $dirs " in *untested*) fail "$t: patch folders include $D ($dirs)";; *) pass "$t: patch folders are '$(echo $dirs)'";; esac
done
done_testing
