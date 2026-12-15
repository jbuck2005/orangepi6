#!/bin/bash
# The NPU user space: scripts/npu-umd.sh builds Arm China's libaipudrv from one pinned commit, scripts/package-deb.sh
# names that commit in the package's copyright file, and the orangepi6-npu postinst only prints hints.
. "$(dirname "$0")/lib.sh"
U=$SRC_REPO/scripts/npu-umd.sh
c=$(sed -n 's/^UMD_COMMIT=\([0-9a-f]*\).*/\1/p' "$U")
[[ "$c" =~ ^[0-9a-f]{40}$ ]] && pass "npu-umd.sh pins libaipudrv to a full 40-hex commit" || fail "UMD_COMMIT is '$c'"
grep -q '\[ "$(git -C "$D/src" rev-parse HEAD)" = "$UMD_COMMIT" \]' "$U" && pass "  and checks the checkout is exactly that commit" || fail "no exact commit check"
grep -q "UMD_COMMIT=\$(sed -n 's/^UMD_COMMIT=" "$SRC_REPO/scripts/package-deb.sh" && pass "package-deb.sh takes the commit from npu-umd.sh" || fail "package-deb.sh has its own UMD_COMMIT"
grep -q '@UMD_COMMIT@' "$SRC_REPO/packaging/npu/copyright" && pass "  for the package's copyright file" || fail "copyright does not name the commit"
P=$SRC_REPO/packaging/npu/postinst
out=$(bash "$P" configure 2>&1); rc=$?
[ "$rc" = 0 ] && grep -q 'sudo usermod -aG render <user>' <<<"$out" && pass "postinst configure succeeds and says how to use /dev/aipu" || fail "postinst configure: rc $rc, $out"
! grep -nE '^[^#]*(usermod|gpasswd|adduser) ' "$P" | grep -v 'echo ' && pass "  without changing any group itself" || fail "postinst changes a group"
for a in abort-upgrade abort-remove; do
  out=$(bash "$P" $a 2>&1); rc=$?
  [ "$rc" = 0 ] && [ -z "$out" ] && pass "postinst $a does nothing" || fail "postinst $a: rc $rc, $out"
done
done_testing
