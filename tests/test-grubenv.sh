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
# $T is tmpfs on most machines ('?': no raw disk to read) but ext4 on CI runners (run as root there: the real value)
r=$(ge rawget sky1_pending)
check "rawget gives the flushed value, or '?' where it cannot read a raw disk (was '$r')" bash -c "[ '$r' = '?' ] || [ '$r' = 0 ]"

echo "-- confirm racing another grubenv writer (what grub-common/grub-initrd-fallback do: read, modify, rename)"
block $'sky1_pending=1\nrecordfail=1\n' > "$T/stale"
cat > "$T/rewrite-once" <<'HOOK'
#!/bin/bash
# on the first attempt only: a stale copy (read before this write) renamed over grubenv
[ "$1" = 1 ] || exit 0
cp "$STALE" "$ENVF.new" && mv "$ENVF.new" "$ENVF"
HOOK
cp "$T/rewrite-once" "$T/rewrite-always"; sed -i '/^\[ "\$1" = 1 \]/d' "$T/rewrite-always"; chmod +x "$T"/rewrite-*
block $'sky1_pending=1\n' > "$ENVF"
STALE=$T/stale ENVF=$ENVF SKY1_TEST_AFTER_WRITE=$T/rewrite-once SKY1_CONFIRM_RETRY_DELAY=0 ge confirm > "$T/out" 2>&1; rc=$?
check "a stale copy renamed over this write is caught and rewritten (confirm succeeds)" [ "$rc" = 0 ]
check "  sky1_pending=0 in the end" [ "$(ge get sky1_pending)" = 0 ]
check "  the other program's change is kept" [ "$(ge get recordfail)" = 1 ]
check "  and the retry says why" grep -q 'another program replaced grubenv' "$T/out"
check "  confirmed on attempt 2" grep -q 'confirmed on attempt 2' "$T/out"
block $'sky1_pending=1\n' > "$ENVF"
STALE=$T/stale ENVF=$ENVF SKY1_TEST_AFTER_WRITE=$T/rewrite-always SKY1_CONFIRM_TRIES=3 SKY1_CONFIRM_RETRY_DELAY=0 ge confirm > "$T/out" 2>&1; rc=$?
check "a writer that always wins makes confirm fail, after the set number of tries" \
  bash -c "[ $rc != 0 ] && grep -q 'still not 0 after 3 attempts' '$T/out'"
check "  and the failure is logged" grep -q 'boot confirm FAILED after 3 attempts' "$T/confirm.log"

echo "-- reboot-cycle (board test helper), with systemctl and uname stubbed"
C=$SRC_REPO/tools/reboot-cycle.sh; mkdir -p "$T/bin"
printf '#!/bin/bash\ncase "$1" in is-active) echo active;; reboot) echo "$1 $*" >> "%s";; stop|disable) echo "$1 $*" >> "%s";; esac\nexit 0\n' "$T/sysctl.calls" "$T/sysctl.other" > "$T/bin/systemctl"
printf '#!/bin/bash\necho "${FAKE_UNAME:-7.3.5-sky1}"\n' > "$T/bin/uname"; chmod +x "$T/bin/"*
cyc() { PATH=$T/bin:$PATH SKY1_CYCLE_STATE=$T/cycle.conf SKY1_CYCLE_LOG=$T/cycle.log SKY1_CYCLE_LOCK=$T/cycle.lock bash "$C" "$@"; }
cstate() { printf 'TOTAL=%s\nLEFT=%s\nDELAY=5\nHOW=%s\nWAIT_CONFIRM=1\n' "$1" "$2" "${3:-clean}" > "$T/cycle.conf"; }
rm -f "$T/cycle.log" "$T/sysctl.calls"; cstate 3 2
cyc run >/dev/null 2>&1
check "a sky1 boot is logged as ok" grep -q 'BOOT 1/3 ok: 7.3.5-sky1' "$T/cycle.log"
check "  then it reboots (clean) and counts down" bash -c "grep -q 'reboot reboot' '$T/sysctl.calls' && grep -q '^LEFT=1' '$T/cycle.conf' && grep -q 'REBOOT 2/3 (clean) at uptime' '$T/cycle.log'"
rm -f "$T/sysctl.calls"; cstate 3 1 force; cyc run >/dev/null 2>&1
check "force uses reboot --force" grep -q 'reboot reboot --force$' "$T/sysctl.calls"
rm -f "$T/sysctl.calls"; cstate 3 1 hard; cyc run >/dev/null 2>&1
check "hard uses reboot --force --force" grep -q 'reboot reboot --force --force' "$T/sysctl.calls"
rm -f "$T/sysctl.calls"; cstate 3 1; FAKE_UNAME=6.18.45-current-arm64 cyc run >/dev/null 2>&1
check "a fallback to Armbian is logged and stops the cycle" \
  bash -c "grep -q 'FALLBACK after reboot 2/3: running 6.18.45-current-arm64' '$T/cycle.log' && [ ! -f '$T/cycle.conf' ] && [ ! -f '$T/sysctl.calls' ]"
cstate 3 0; cyc run >/dev/null 2>&1
check "the last boot ends the cycle (DONE, no reboot)" bash -c "grep -q 'DONE: 3 of 3' '$T/cycle.log' && [ ! -f '$T/cycle.conf' ] && [ ! -f '$T/sysctl.calls' ]"
check "no cycle: run does nothing" bash -c "PATH=$T/bin:\$PATH SKY1_CYCLE_STATE=$T/none bash $C run && [ ! -f '$T/sysctl.calls' ]"
# stop while the unit's script is in its wait (the stub systemctl does not kill it: its own re-read must win)
waitrun() {  # start `run` at uptime 1 s of a 5 s delay, in the background
  rm -f "$T/sysctl.calls" "$T/cycle.log"; echo "1.00 0.00" > "$T/uptime"
  SKY1_CYCLE_UPTIME=$T/uptime cyc run >/dev/null 2>&1 & RUNPID=$!; sleep 0.5
}
if [ "$(id -u)" != 0 ]; then skip "stop needs root"; else
  cstate 10 8; waitrun; cyc stop >/dev/null 2>&1
  check "stop removes the state, disables the unit and stops the running one" \
    bash -c "[ ! -f '$T/cycle.conf' ] && grep -q '^disable ' '$T/sysctl.other' && grep -q '^stop stop sky1-reboot-cycle.service' '$T/sysctl.other' && grep -q 'STOPPED with 8 of 10' '$T/cycle.log'"
  echo "100.00 0.00" > "$T/uptime"; wait "$RUNPID"
  check "a script that was waiting does not reboot after the stop" [ ! -f "$T/sysctl.calls" ]
  check "  does not write the state back" [ ! -f "$T/cycle.conf" ]
  check "  and logs that it saw the stop" grep -q 'cycle stopped during the wait' "$T/cycle.log"
  # stop, then a new cycle started while the old script still waits: the old one must not count the new one down
  cstate 10 8; echo "ID=old" >> "$T/cycle.conf"; waitrun; cyc stop >/dev/null 2>&1
  cstate 3 3; echo "ID=new" >> "$T/cycle.conf"; rm -f "$T/sysctl.calls"
  echo "100.00 0.00" > "$T/uptime"; wait "$RUNPID"
  check "a waiting script leaves a cycle started after the stop alone" \
    bash -c "[ ! -f '$T/sysctl.calls' ] && grep -q '^LEFT=3' '$T/cycle.conf' && grep -q '^ID=new' '$T/cycle.conf'"
  rm -f "$T/cycle.conf"
fi
cstate 3 2; echo "ID=a" >> "$T/cycle.conf"; rm -f "$T/sysctl.calls"; cyc run >/dev/null 2>&1
check "an undisturbed cycle keeps its id and still reboots" bash -c "grep -q '^reboot' '$T/sysctl.calls' && grep -q '^ID=a' '$T/cycle.conf' && grep -q '^LEFT=1' '$T/cycle.conf'"
check "stop with no cycle and no active unit succeeds" bash -c "rm -f '$T/cycle.conf'; [ \"\$(id -u)\" != 0 ] || PATH=$T/bin:\$PATH SKY1_CYCLE_STATE=$T/cycle.conf SKY1_CYCLE_LOG=$T/cycle.log SKY1_CYCLE_LOCK=$T/cycle.lock bash $C stop"
check "the deb ships the helper, disabled" bash -c "grep -q 'tools/reboot-cycle.sh' '$SRC_REPO/scripts/package-deb.sh' && grep -q 'ConditionPathExists=/var/lib/sky1/reboot-cycle.conf' '$SRC_REPO/systemd/sky1-reboot-cycle.service'"

echo "-- wiring (boot report, units, installer, package)"
check "nothing writes the fallback mark with plain grub-editenv any more" \
  bash -c "! grep -rn 'grub-editenv - set sky1_pending' '$SRC_REPO/scripts' --include=*.sh | grep -v 'scripts/nic-power.sh:.*else'"
check "boot report confirms through sky1-grubenv" grep -q '/usr/local/sbin/sky1-grubenv confirm' "$SRC_REPO/scripts/boot-report.sh"
U=$SRC_REPO/systemd/sky1-boot-confirm.service
check "confirm unit: default boots only" grep -qx 'ConditionKernelCommandLine=sky1test=default' "$U"
check "confirm unit: after local-fs (so stopped before / is remounted read-only)" grep -qE '^After=.*local-fs.target' "$U"
check "confirm unit: before the boot report and shutdown" grep -qE '^Before=.*sky1-boot-report.service.*shutdown.target' "$U"
check "confirm unit: ExecStart confirm, ExecStop confirm again, RemainAfterExit" \
  bash -c "grep -qx 'ExecStart=/usr/local/sbin/sky1-grubenv confirm' '$U' && grep -qx 'ExecStop=/usr/local/sbin/sky1-grubenv confirm' '$U' && grep -qx 'RemainAfterExit=yes' '$U'"
check "confirm unit: after Ubuntu's boot-time grubenv writers" grep -qx 'After=grub-common.service grub-initrd-fallback.service' "$U"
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
    check "rawget reads the raw disk the way GRUB does" [ "$(ge rawget sky1_pending)" = "$(grubview)" ]
    # a stale rename right after this write: confirm must catch it and end with 0 where GRUB reads
    block $'sky1_pending=1\n' > "$T/stale"
    STALE=$T/stale ENVF=$ENVF SKY1_TEST_AFTER_WRITE=$T/rewrite-once SKY1_CONFIRM_RETRY_DELAY=0 ge confirm >/dev/null 2>&1
    check "confirm racing a stale rename: GRUB sees 0" [ "$(grubview)" = 0 ]
    # GRUB marks the next boot pending in place; the confirm after it must again land where GRUB reads
    printf '1' | dd of="$ENVF" bs=1 seek=$((25 + 13)) conv=notrunc status=none; sync
    echo 3 > /proc/sys/vm/drop_caches 2>/dev/null || true
    ge confirm >/dev/null 2>&1
    check "confirm after GRUB's own in-place write: GRUB sees 0" [ "$(grubview)" = 0 ]
  fi
fi

echo "  $PASSES passed, $FAILS failed"
[ "$FAILS" = 0 ]
