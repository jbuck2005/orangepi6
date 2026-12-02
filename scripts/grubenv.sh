#!/bin/bash
# Reliable grubenv edits for the sky1 boot fallback. Installed as /usr/local/sbin/sky1-grubenv.
#
#   sky1-grubenv get <name>              print a variable (empty if unset)
#   sky1-grubenv set <name>=<value>...   set variables, in place, then flush
#   sky1-grubenv unset <name>...         remove variables, in place, then flush
#   sky1-grubenv confirm                 on a sky1test=default boot: sky1_pending=0, flush, and check it the way GRUB
#                                        will read it (retries if something else rewrote grubenv meanwhile)
#   sky1-grubenv flush                   write grubenv and the filesystem journal to their final place on disk
#   sky1-grubenv rawget <name>           a variable as GRUB will see it: read from the raw disk with debugfs -D,
#                                        no page cache, no journal replay ("?" if that can't be done here)
#
# Why not plain `grub-editenv - set`: GRUB reads /boot/grub/grubenv with its own ext4 driver, which does not replay
# the journal, and its save_env writes straight into the file's existing blocks. grub-editenv writes a new file and
# renames it over the old one, so the new inode and directory entry exist only in the page cache and the journal
# until the journal is committed (root is mounted commit=120 on Armbian) and checkpointed. A reboot inside that
# window let GRUB see the old file, with GRUB's own sky1_pending=1 still in it, and fall back to Armbian although
# the boot had been confirmed (2026-11-24 and 2026-11-29, about 30 s and 90 s after boot).
# So: write the same 1024-byte block in place (same inode, same blocks GRUB writes), fsync it, and then force a
# journal checkpoint (EXT4_IOC_CHECKPOINT), which puts every pending metadata change, including any earlier
# grub-editenv rename, where GRUB reads it.
# Other writers: Ubuntu's grub-common.service and grub-initrd-fallback.service run grub-editenv (read, modify,
# rename) at every boot, without this lock. If one reads grubenv before this confirm and renames after it, the 0 is
# replaced by its stale copy (2026-11-29, kernel 7: "sky1_pending is still not 0"). The confirm unit is ordered after
# them, and confirm re-checks and retries.
set -uo pipefail
ENVF=${SKY1_GRUBENV:-/boot/grub/grubenv}
CMDLINE=${SKY1_CMDLINE:-/proc/cmdline}
LOCK=${SKY1_GRUBENV_LOCK:-/run/sky1-grubenv.lock}   # on tmpfs: no lock file next to grubenv
CONFIRM_LOG=${SKY1_CONFIRM_LOG:-/var/log/sky1-boot-report.txt.confirm}
HEADER='# GRUB Environment Block'
SIZE_DEFAULT=1024
die() { echo "sky1-grubenv: $*" >&2; exit 1; }
note() { echo "sky1-grubenv: $*" >&2; }

# Variable lines of the block (the part between the header and the '#' padding), one per line, as stored.
env_lines() {
  local line first=1
  [ -f "$ENVF" ] || return 0
  while IFS= read -r line || [ -n "$line" ]; do
    if [ $first = 1 ]; then first=0; [ "$line" = "$HEADER" ] || die "$ENVF is not a GRUB environment block"; continue; fi
    case "$line" in '#'*|'') break ;; *=*) printf '%s\n' "$line" ;; esac
  done < "$ENVF"
}

get() {
  local n=${1:?usage: get <name>}
  valid_name "$n" || die "bad variable name: $n"
  env_lines | sed -n "s/^$n=//p" | tail -1
}

valid_name() { [[ $1 =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]]; }

# write_block <lines>: replace the whole block in place, keeping its size, then check what is on disk.
write_block() {
  local lines=$1 size body pad tmp
  if [ -f "$ENVF" ]; then size=$(stat -c %s "$ENVF"); else size=$SIZE_DEFAULT; fi
  [ "$size" -ge 512 ] || die "$ENVF is only $size bytes"
  body="$HEADER"$'\n'"$lines"
  pad=$(( size - $(LC_ALL=C; printf '%s' "$body" | wc -c) ))
  [ "$pad" -ge 0 ] || die "variables do not fit in the $size-byte block; nothing written"
  tmp=$(mktemp) || die "mktemp failed"
  { printf '%s' "$body"; head -c "$pad" /dev/zero | tr '\0' '#'; } > "$tmp"
  if [ -f "$ENVF" ]; then
    # notrunc: no truncation, so the file keeps its inode and its blocks (the ones GRUB's save_env writes)
    dd if="$tmp" of="$ENVF" bs="$size" count=1 conv=notrunc,fsync status=none || { rm -f "$tmp"; die "write to $ENVF failed"; }
  else
    install -m644 "$tmp" "$ENVF" || { rm -f "$tmp"; die "cannot create $ENVF"; }
  fi
  # read back from the disk itself (O_DIRECT, past the page cache) where the filesystem allows it
  local back; back=$(mktemp) || die "mktemp failed"
  dd if="$ENVF" of="$back" bs=4096 iflag=direct status=none 2>/dev/null || cp "$ENVF" "$back"
  cmp -s "$back" "$tmp" || { rm -f "$tmp" "$back"; die "read-back of $ENVF does not match what was written"; }
  rm -f "$tmp" "$back"
}

# with_lock <cmd...>: one writer at a time (the confirm unit, boot report, nic-power, install.sh)
with_lock() {
  [ -d "$(dirname "$ENVF")" ] || die "no directory $(dirname "$ENVF")"
  if command -v flock >/dev/null && { exec 9>>"$LOCK"; } 2>/dev/null; then
    ( flock -w 30 9 || die "grubenv lock busy"; "$@" )
  else "$@"; fi
}

do_set() {
  local a n v lines; lines=$(env_lines) || exit 1
  for a in "$@"; do
    n=${a%%=*}; v=${a#*=}
    [ "$n" != "$a" ] || die "usage: set <name>=<value>"
    valid_name "$n" || die "bad variable name: $n"
    [[ $v != *$'\n'* && $v != *\\* ]] || die "value of $n has a newline or backslash"
    lines=$(printf '%s\n' "$lines" | grep -v "^$n=" | sed '/^$/d')
    lines+=${lines:+$'\n'}"$n=$v"
  done
  write_block "${lines:+$lines$'\n'}"
}

do_unset() {
  local n lines; lines=$(env_lines) || exit 1
  for n in "$@"; do valid_name "$n" || die "bad variable name: $n"; lines=$(printf '%s\n' "$lines" | grep -v "^$n=" | sed '/^$/d'); done
  write_block "${lines:+$lines$'\n'}"
}

# flush: grubenv's data, then the filesystem journal, to their final place on disk
flush() {
  [ -e "$ENVF" ] || { sync; return 0; }
  sync -f "$ENVF" 2>/dev/null || sync
  # EXT4_IOC_CHECKPOINT = _IOW('f', 43, __u32) = 0x4004662b (Linux 5.13+, needs root). perl-base is always there.
  if perl -e 'open(my $f, "<", $ARGV[0]) or exit 2; my $z = pack("L", 0); ioctl($f, 0x4004662b, $z) or exit 1; exit 0' "$ENVF" 2>/dev/null; then
    return 0
  fi
  # not ext4 (the ESP is vfat, no journal) or not root: the sync above is all there is
  [ "${SKY1_GRUBENV_QUIET:-0}" = 1 ] || note "no journal checkpoint on $(stat -f -c %T "$ENVF" 2>/dev/null || echo '?') (synced only)"
  return 0
}

# rawget <name>: the variable as GRUB will read it, from the raw disk (debugfs -D: O_DIRECT, no journal replay)
rawget() {
  local n=${1:?usage: rawget <name>} path tgt dev rel out
  valid_name "$n" || die "bad variable name: $n"
  [ -f "$ENVF" ] && command -v debugfs >/dev/null && command -v findmnt >/dev/null || { echo '?'; return 0; }
  path=$(readlink -f "$ENVF"); read -r tgt dev < <(findmnt -n -o TARGET,SOURCE --target "$path")
  [ -b "${dev:-}" ] && [ "$(stat -f -c %T "$path")" = ext2/ext3 ] || { echo '?'; return 0; }
  rel=${path#"$tgt"}; [ "$tgt" = / ] && rel=$path
  out=$(debugfs -D -R "cat \"$rel\"" "$dev" 2>/dev/null) && [ "${out%%$'\n'*}" = "$HEADER" ] || { echo '?'; return 0; }
  printf '%s\n' "$out" | sed -n "s/^$n=//p" | tail -1
}

confirm() {
  grep -qw 'sky1test=default' "$CMDLINE" || { note "not a sky1test=default boot; nothing to confirm"; return 0; }
  local try lin raw ino0 ino1 tries=${SKY1_CONFIRM_TRIES:-5}
  for try in $(seq 1 "$tries"); do
    ino0=$(stat -c %i "$ENVF" 2>/dev/null)
    # in a subshell: a failed write (die/exit) must not end the retries
    if [ "$(get sky1_pending)" != 0 ]; then ( do_set sky1_pending=0 ) || note "attempt $try: write failed"; fi
    # tests only: stands in for another program rewriting grubenv right after this write
    [ -z "${SKY1_TEST_AFTER_WRITE:-}" ] || "$SKY1_TEST_AFTER_WRITE" "$try"
    flush
    lin=$(get sky1_pending); raw=$(rawget sky1_pending); ino1=$(stat -c %i "$ENVF" 2>/dev/null)
    if [ "$lin" = 0 ] && { [ "$raw" = 0 ] || [ "$raw" = '?' ]; }; then
      echo "== $(date -Is) boot confirmed (sky1_pending=0 in place and flushed; disk view: $raw; attempt $try)" \
        > "$CONFIRM_LOG" 2>/dev/null || true
      [ "$try" = 1 ] || note "confirmed on attempt $try"
      return 0
    fi
    note "attempt $try: sky1_pending reads '$lin' (disk view '$raw') after the write; inode $ino0 -> $ino1$( [ "$ino0" = "$ino1" ] || echo ' (another program replaced grubenv)')"
    sleep "${SKY1_CONFIRM_RETRY_DELAY:-1}"
  done
  echo "== $(date -Is) boot confirm FAILED after $tries attempts (sky1_pending '$lin', disk view '$raw')" > "$CONFIRM_LOG" 2>/dev/null || true
  die "sky1_pending is still not 0 after $tries attempts"
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] || return 0   # allow sourcing for tests
cmd=${1:-}; shift || true
case "$cmd" in
  get) get "$@" ;;
  rawget) rawget "$@" ;;
  set) [ $# -gt 0 ] || die "usage: set <name>=<value>..."; with_lock do_set "$@" && flush ;;
  unset) [ $# -gt 0 ] || die "usage: unset <name>..."; with_lock do_unset "$@" && flush ;;
  confirm) with_lock confirm ;;
  flush) flush ;;
  *) echo "usage: $0 get <name> | rawget <name> | set <name>=<value>... | unset <name>... | confirm | flush" >&2; exit 2 ;;
esac
