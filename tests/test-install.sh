#!/bin/bash
# scripts/install.sh: the parts that can run without a board, with the functions sourced (nothing is installed).
. "$(dirname "$0")/lib.sh"
I="$SRC_REPO/scripts/install.sh"
# run <shell code>: in a shell that has install.sh's functions (WORK and the track are only needed by kernel.conf)
run() { KERNEL_TRACK=7 WORK=/nonexistent bash -c ". '$I'; $1"; }

echo "-- modules from a prebuilt tree become root's"
if [ "$(id -u)" != 0 ]; then echo "  skip: needs root (chown)"; else
  M=$T/modinst/lib/modules/9.9.9-sky1; mkdir -p "$M/kernel/drivers" "$T/lib/modules"
  echo ko > "$M/kernel/drivers/x.ko"; echo dep > "$M/modules.order"; ln -s /etc/passwd "$M/link"
  chown -R 12345:12345 "$T/modinst"; chown -h 12345:12345 "$M/link"; chmod 666 "$M/kernel/drivers/x.ko"; chmod 4777 "$M/modules.order"; chmod 777 "$M/kernel"
  before=$(stat -c '%u %a' /etc/passwd)
  expect_ok "copy_modules" run "copy_modules '$M' '$T/lib/modules/9.9.9-sky1'"
  D=$T/lib/modules/9.9.9-sky1
  [ -d "$D" ] && [ -z "$(find "$D" ! -uid 0 -o ! -gid 0)" ] && pass "every file, directory and symlink is root:root" || fail "not all root-owned: $(find "$D" ! -uid 0 | head -3)"
  [ -d "$D" ] && [ -z "$(find "$D" ! -type l -perm /6022)" ] && pass "nothing is group/other-writable or setuid" || fail "writable or setuid: $(find "$D" ! -type l -perm /6022 | head -3)"
  [ "$(cat "$D/kernel/drivers/x.ko")" = ko ] && [ -L "$D/link" ] && pass "contents and symlinks are copied as they are" || fail "copy differs"
  [ "$(stat -c '%u %a' /etc/passwd)" = "$before" ] && pass "a symlink's target is not touched" || fail "symlink target changed"
  [ "$(stat -c %u "$M/kernel/drivers/x.ko")" = 12345 ] && pass "the source tree is left as it was" || fail "source tree changed"
fi
grep -q 'cp -a "\$SRC/modinst' "$I" && fail "stage still copies modules with the user's ownership" || pass "stage no longer uses plain cp -a for the modules"
done_testing
