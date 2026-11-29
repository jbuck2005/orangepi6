#!/bin/bash
# scripts/grubenv.sh (installed as sky1-grubenv): the GRUB fallback mark must be written so GRUB sees it even
# after a reboot right after the boot was confirmed. Standalone (bash tests/test-grubenv.sh); tests/run.sh runs it
# too. The ext4 part needs root, a loop device, mkfs.ext4 and debugfs, and is skipped without them: it reads the
# file the way GRUB does, from the raw disk without replaying the journal (debugfs -D, O_DIRECT).
set -uo pipefail
HERE=$(cd "$(dirname "$0")" && pwd); SRC_REPO=$(cd "$HERE/.." && pwd)
GE=$SRC_REPO/scripts/grubenv.sh
T=$(mktemp -d); MNT=""
cleanup() { [ -n "$MNT" ] && { umount "$MNT" 2>/dev/null; }; rm -rf "$T"; }
trap cleanup EXIT
FAILS=0 PASSES=0
pass() { PASSES=$((PASSES + 1)); echo "  pass: $*"; }
fail() { FAILS=$((FAILS + 1)); echo "  FAIL: $*"; }
skip() { echo "  skip: $*"; }
check() { local n=$1; shift; if "$@"; then pass "$n"; else fail "$n"; fi; }

# a block exactly as grub-editenv writes it: header, "name=value\n" lines, '#' padding to 1024 bytes
block() { local b; b="# GRUB Environment Block"$'\n'"$1"; printf '%s' "$b"; head -c $((1024 - ${#b})) /dev/zero | tr '\0' '#'; }
ge() { SKY1_GRUBENV=$ENVF SKY1_CMDLINE=$T/cmdline SKY1_CONFIRM_LOG=$T/confirm.log SKY1_GRUBENV_LOCK=$T/lock SKY1_GRUBENV_QUIET=1 bash "$GE" "$@"; }
ino() { stat -c %i "$ENVF"; }

echo "-- format and in-place edits (tmpfs)"
ENVF=$T/grubenv
block $'saved_entry=0\nsky1_pending=1\n' > "$ENVF"; i0=$(ino)
check "get reads a value" [ "$(ge get sky1_pending)" = 1 ]
check "get of an unset variable is empty" [ -z "$(ge get nope)" ]
ge set sky1_pending=0 >/dev/null 2>&1
check "set replaces the value, keeps other variables and their order" cmp -s "$ENVF" <(block $'saved_entry=0\nsky1_pending=0\n')
check "set keeps the inode (writes in place, like GRUB's save_env)" [ "$(ino)" = "$i0" ]
check "set keeps the 1024-byte size" [ "$(stat -c %s "$ENVF")" = 1024 ]
ge set "next_entry=Sky1 test (acpi)" sky1_stage=picked >/dev/null 2>&1
check "set adds variables (spaces and parentheses allowed), like grub-reboot" \
  cmp -s "$ENVF" <(block $'saved_entry=0\nsky1_pending=0\nnext_entry=Sky1 test (acpi)\nsky1_stage=picked\n')
ge unset next_entry sky1_stage >/dev/null 2>&1
check "unset removes variables in place" cmp -s "$ENVF" <(block $'saved_entry=0\nsky1_pending=0\n')
check "unset keeps the inode" [ "$(ino)" = "$i0" ]
cp "$ENVF" "$T/before"
! ge set "x=$(printf 'a%.0s' $(seq 1 1100))" >/dev/null 2>&1; check "a value that does not fit is refused" [ $? = 0 ]
check "  and the file is untouched" cmp -s "$ENVF" "$T/before"
! ge set $'x=a\nb' >/dev/null 2>&1; check "a value with a newline is refused" [ $? = 0 ]
! ge set 'x=a\b' >/dev/null 2>&1; check "a value with a backslash is refused" [ $? = 0 ]
! ge set 'bad-name=1' >/dev/null 2>&1; check "a bad variable name is refused" [ $? = 0 ]
check "  and the file is untouched" cmp -s "$ENVF" "$T/before"
echo "not a grubenv" > "$T/junk"; ! SKY1_GRUBENV=$T/junk SKY1_GRUBENV_LOCK=$T/lock bash "$GE" set a=1 >/dev/null 2>&1
check "a file that is not a GRUB environment block is refused" [ $? = 0 ]
check "  and left as it was" [ "$(cat "$T/junk")" = "not a grubenv" ]
rm -f "$T/new"; ENVF=$T/new ge set sky1_pending=0 >/dev/null 2>&1
check "a missing grubenv is created as a 1024-byte block" cmp -s "$T/new" <(block $'sky1_pending=0\n')

echo "-- confirm"
ENVF=$T/grubenv; block $'sky1_pending=1\n' > "$ENVF"; i0=$(ino)
echo "root=UUID=x ro sky1test=acpi panic=0" > "$T/cmdline"; ge confirm >/dev/null 2>&1
check "a one-shot test boot (sky1test=acpi) is not confirmed" [ "$(ge get sky1_pending)" = 1 ]
echo "root=UUID=x ro panic=10" > "$T/cmdline"; ge confirm >/dev/null 2>&1
check "an Armbian boot (no sky1test) is not confirmed" [ "$(ge get sky1_pending)" = 1 ]
echo "root=UUID=x ro panic=10 sky1test=default clk_ignore_unused" > "$T/cmdline"; ge confirm >/dev/null 2>&1
check "a default boot is confirmed (sky1_pending=0)" [ "$(ge get sky1_pending)" = 0 ]
check "  in place" [ "$(ino)" = "$i0" ]
check "  and logged" grep -q 'boot confirmed' "$T/confirm.log"
check "confirm again is a no-op that succeeds" ge confirm

echo "-- wiring (boot report, units, installer, package)"
check "nothing writes the fallback mark with plain grub-editenv any more" \
  bash -c "! grep -rn 'grub-editenv - set sky1_pending' '$SRC_REPO/scripts' --include=*.sh | grep -v 'scripts/nic-power.sh:.*else'"
check "boot report confirms through sky1-grubenv" grep -q '/usr/local/sbin/sky1-grubenv confirm' "$SRC_REPO/scripts/boot-report.sh"
U=$SRC_REPO/systemd/sky1-boot-confirm.service
check "confirm unit: default boots only" grep -qx 'ConditionKernelCommandLine=sky1test=default' "$U"
check "confirm unit: after local-fs (so stopped before / is remounted read-only)" grep -qE '^After=.*local-fs.target' "$U"
check "confirm unit: before the boot report and shutdown" grep -qE '^Before=.*sky1-boot-report.service.*shutdown.target' "$U"
check "confirm unit: ExecStart confirm, ExecStop flush, RemainAfterExit" \
  bash -c "grep -qx 'ExecStart=/usr/local/sbin/sky1-grubenv confirm' '$U' && grep -qx 'ExecStop=/usr/local/sbin/sky1-grubenv flush' '$U' && grep -qx 'RemainAfterExit=yes' '$U'"
I=$SRC_REPO/scripts/install.sh
check "stage installs sky1-grubenv and the confirm unit" \
  bash -c "grep -q 'scripts/grubenv.sh\" /usr/local/sbin/sky1-grubenv' '$I' && grep -q 'enable -q sky1-boot-report.service sky1-boot-confirm.service' '$I'"
check "default refuses without the confirm unit" grep -q 'is-enabled -q sky1-boot-confirm.service' "$I"
check "installer edits grubenv only through genv (no grub-editenv set/unset, no grub-reboot)" \
  bash -c "! grep -nE '^[^#]*(grub-editenv - (set|unset)|grub-reboot )' '$I'"
P=$SRC_REPO/scripts/package-deb.sh
check "the .deb carries grubenv.sh and the confirm unit" \
  bash -c "grep -q 'boot-report.sh grubenv.sh' '$P' && grep -q 'systemd/sky1-boot-confirm.service' '$P'"
check "purge removes them" bash -c "grep -q 'sky1-boot-confirm.service' '$SRC_REPO/packaging/kernel/postrm' && grep -q '/usr/local/sbin/sky1-grubenv' '$SRC_REPO/packaging/kernel/postrm'"
check "GRUB snippet still marks the default boot pending and falls back" \
  bash -c "grep -q 'set sky1_pending=1' '$I' && grep -q 'set sky1_failed=1' '$I'"

echo "-- ext4 with commit=120, read the way GRUB reads it"
if [ "$(id -u)" != 0 ] || ! command -v mkfs.ext4 >/dev/null || ! command -v debugfs >/dev/null; then
  skip "needs root, mkfs.ext4 and debugfs"
else
  truncate -s 64M "$T/fs.img"; mkfs.ext4 -q -F "$T/fs.img"; MNT=$T/mnt; mkdir -p "$MNT"
  if ! mount -o loop,commit=120 "$T/fs.img" "$MNT" 2>/dev/null; then MNT=""; skip "cannot loop-mount"; else
    DEV=$(findmnt -no SOURCE "$MNT"); mkdir -p "$MNT/boot/grub"; ENVF=$MNT/boot/grub/grubenv
    grubview() { debugfs -D -R "cat /boot/grub/grubenv" "$DEV" 2>/dev/null | sed -n 's/^sky1_pending=//p'; }
    replace() { block "$1" > "$ENVF.new" && mv "$ENVF.new" "$ENVF"; }   # what grub-editenv does
    # GRUB has just marked the boot pending (on disk)
    replace $'sky1_pending=1\n'; sync; ge flush
    check "baseline: GRUB sees sky1_pending=1" [ "$(grubview)" = 1 ]
    # the old confirm: grub-editenv (new file, rename), no flush
    replace $'sky1_pending=0\n'
    if [ "$(grubview)" = 1 ]; then pass "old confirm reproduced: Linux reads 0, GRUB still sees 1 (the bug)"
    else skip "old confirm reached the disk at once here (timing); the bug was not reproduced"; fi
    # an earlier rename still in the journal is made visible by flush (the checkpoint)
    ge flush
    check "flush (journal checkpoint) makes a pending rename visible to GRUB" [ "$(grubview)" = 0 ]
    # the new confirm, with GRUB's pending=1 on disk and nothing else
    replace $'sky1_pending=1\n'; sync; ge flush; i0=$(ino)
    echo "ro sky1test=default" > "$T/cmdline"; ge confirm >/dev/null 2>&1
    check "new confirm: GRUB sees sky1_pending=0 immediately" [ "$(grubview)" = 0 ]
    check "  same inode GRUB writes into" [ "$(ino)" = "$i0" ]
    # GRUB marks the next boot pending in place; the confirm after it must again land where GRUB reads
    printf '1' | dd of="$ENVF" bs=1 seek=$((25 + 13)) conv=notrunc status=none; sync
    echo 3 > /proc/sys/vm/drop_caches 2>/dev/null || true
    ge confirm >/dev/null 2>&1
    check "confirm after GRUB's own in-place write: GRUB sees 0" [ "$(grubview)" = 0 ]
  fi
fi

echo "  $PASSES passed, $FAILS failed"
[ "$FAILS" = 0 ]
