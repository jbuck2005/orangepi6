#!/bin/bash
# Raw boot-log area: a zero-filled, single-extent file on the root fs whose physical disk
# location is proven by reading the raw disk, so the initramfs can write to it with dd
# before any filesystem is mounted (initramfs/sky1-bootlog).
#
#   bootlog-area.sh setup <file> <conf>  make (or keep) the area, prove its location, write conf
#   bootlog-area.sh prove <conf> <file>  re-prove that conf still points at the file (changes nothing)
#   bootlog-area.sh read  <conf>         print the log from the raw disk
#
# Layout: block 0 (4 KiB) is a header, "SKY1BOOTLOG-AREA <32 hex id>", with an id drawn at random
# whenever the header is written; the log starts in block 1. The conf carries the id, the disk's
# stable id (DISKID: WWID or card id from sysfs, never the kernel name) and the byte offset. At boot
# the logger finds the disk by DISKID and reads the header back before every write; without the
# conf's id at that place it writes nothing.
#
# An initrd built earlier keeps the conf it was built with, and it may be booted at any time, so
# setup must never leave an initrd pointing at blocks the filesystem is free to give to another file:
#   1. A file that is still a whole single-extent area is KEPT where it is (same blocks). If its
#      header and the conf agree nothing changes at all; if not (first run of this layout, header
#      lost) only a new header with a new id is written in place. Old initrds then either still
#      match, or find another id and do not write; one from before the header existed writes its
#      log into blocks that are still this file's.
#   2. Only a file that cannot be used (missing, wrong size, fragmented) is replaced, and its header
#      block is zeroed through the file and flushed BEFORE the file is removed. From that moment no
#      initrd finds its id at the old place, whether setup then finishes or is interrupted anywhere.
#   3. The conf is replaced (rename) only after the new header is on disk and proven by a raw read,
#      so the conf never names an id that is not there.
# The file is also made immutable (chattr +i, where the filesystem has it), which stops rm,
# truncation and e4defrag. What remains: a tool that moves the blocks under the file anyway (an
# offline resize2fs) leaves a copy of the header at the old place until those blocks are reused.
# `install.sh verify` finds that (prove fails); run `install.sh stage` after resizing the filesystem.
set -euo pipefail
SIZE=$((8 * 1024 * 1024))
MAGIC=SKY1BOOTLOG-AREA
BL=${SKY1_BOOTLOG:-$(dirname "${BASH_SOURCE[0]}")/../initramfs/sky1-bootlog}   # one implementation of disk ids and the boot-time check
die() { echo "FAIL: $*" >&2; exit 1; }
# The log is the full early dmesg with the kernel command line (root UUID, netconsole addresses, MAC addresses,
# serial numbers) and the conf names the disk's WWID: root and the adm group only, 0600 where there is no adm.
private() { chmod 640 "$1"; chgrp adm "$1" 2>/dev/null || chmod 600 "$1"; }
conf_get() { [ -f "$1" ] || return 0; sed -n "s/^$2=//p" "$1" | tail -1; }   # the conf is data, never sourced

locate() {  # $1 file -> prints "DISK OFFSET"
  local f=$1 part pk disk pstart=0 bs ext phys n
  part=$(findmnt -no SOURCE --target "$f")                 # e.g. /dev/nvme0n1p2
  [ -b "$part" ] || die "no block device for $f"
  pk=$(lsblk -no PKNAME "$part" | head -1)
  if [ -n "$pk" ]; then
    disk=/dev/$pk
    pstart=$(cat "/sys/class/block/$(basename "$part")/start") # 512-byte sectors
  else
    disk=$part                                             # a filesystem on the whole disk
  fi
  [ -b "$disk" ] || die "no parent disk for $part"
  bs=$(stat -f -c %S "$f")
  ext=$(filefrag -v "$f")
  n=$(grep -cE '^ +[0-9]+:' <<<"$ext") || true
  [ "$n" -eq 1 ] || die "$f has $n extents; need exactly 1"
  ! grep -qE 'unwritten' <<<"$ext" || die "$f has unwritten extents"
  phys=$(awk '/^ +0:/{gsub(/\.\./," "); print $4}' <<<"$ext")
  [ -n "$phys" ] || die "cannot parse filefrag output"
  echo "$disk $((pstart * 512 + phys * bs))"
}

disk_id() { sh "$BL" diskid "${1#/dev/}"; }   # $1 = /dev/<disk>
header_fs()  { dd if="$1" bs=4096 count=1 status=none | head -n1 | tr -d '\000'; }   # $1 = file
header_raw() { dd if="$1" bs=4096 count=1 skip=$(($2 / 4096)) iflag=direct status=none | head -n1 | tr -d '\000'; }   # $1 disk $2 offset
# the boot-time check itself (resolve the disk by id, read the header), against conf $1 for disk $2. It reads
# the disk through the block device's cache, which can still hold what was there before a write through the
# filesystem: drop it first (at boot nothing is mounted, so there the cache is the disk).
boot_check() {
  local s rc=0; s=$(mktemp -u)
  blockdev --flushbufs "$2" 2>/dev/null || true
  SKY1_BOOTLOG_CONF=$1 SKY1_BOOTLOG_STOP=$s SKY1_KMSG=/dev/null sh "$BL" check || rc=$?
  rm -f "$s"; return $rc
}

case "${1:-}" in
  setup)
    f=${2:?file} conf=${3:?conf}
    id="" disk="" off=""
    if [ -f "$f" ] && [ "$(stat -c %s "$f")" = "$SIZE" ] && loc=$(locate "$f" 2>/dev/null) \
       && read -r disk off <<<"$loc" && [ $((off % 4096)) -eq 0 ]; then
      # rule 1: keep the blocks. Keep the id too when conf, file and location all agree.
      id=$(conf_get "$conf" ID)
      if ! [[ "$id" =~ ^[0-9a-f]{32}$ ]] || [ "$(header_fs "$f")" != "$MAGIC $id" ] || [ "$(conf_get "$conf" OFFSET)" != "$off" ] \
         || [ "$(conf_get "$conf" DISKID)" != "$(disk_id "$disk")" ] || [ "$(conf_get "$conf" SIZE)" != "$SIZE" ]; then id=""; fi
    else
      if [ -e "$f" ]; then
        # rule 2: take the id off the disk first, then free the blocks
        chattr -i "$f" 2>/dev/null || true
        dd if=/dev/zero of="$f" bs=4096 count=1 conv=notrunc,fsync status=none
        sync; rm -f "$f"
      fi
      ( umask 077; head -c "$SIZE" /dev/zero > "$f" ); sync "$f"
      read -r disk off < <(locate "$f")
      [ -n "$off" ] || die "cannot locate $f on its disk"
      [ $((off % 4096)) -eq 0 ] || die "offset $off not 4 KiB aligned"
    fi
    diskid=$(disk_id "$disk") || true
    [ -n "$diskid" ] || die "$disk has no stable id in sysfs (wwid, cid, serial, model); the boot logger cannot find it safely"
    if [ -z "$id" ]; then
      id=$(head -c 16 /dev/urandom | od -An -tx1 | tr -d ' \n')
      chattr -i "$f" 2>/dev/null || true
      { printf '%s\n' "$MAGIC $id"; head -c 4096 /dev/zero; } | dd of="$f" bs=4096 count=1 conv=notrunc,fsync iflag=fullblock status=none
    fi
    # the proof: what was written through the filesystem is what the raw disk has at disk+offset
    [ "$(header_raw "$disk" "$off")" = "$MAGIC $id" ] || die "raw read at $disk+$off does not show the header of $f"
    chattr -i "$f" 2>/dev/null || true; private "$f"
    chattr +i "$f" 2>/dev/null || true
    # rule 3: only now the conf (DEV is the kernel name today: for messages, never used to pick the disk)
    printf 'DEV=%s\nDISKID=%s\nOFFSET=%s\nSIZE=%s\nID=%s\nFILE=%s\n' "$disk" "$diskid" "$off" "$SIZE" "$id" "$f" > "$conf.new"
    private "$conf.new"
    if cmp -s "$conf.new" "$conf"; then rm -f "$conf.new"; private "$conf"; else mv -f "$conf.new" "$conf"; fi
    boot_check "$conf" "$disk" || die "the boot-time check does not find the area at $disk+$off (disk id $diskid)"
    echo "  ok: boot-log area $f = $disk+$off ($SIZE bytes, id ${id:0:8}), proven by raw read" ;;
  prove)
    conf=${2:?conf}; f=${3:?file}
    id=$(conf_get "$conf" ID); OFFSET=$(conf_get "$conf" OFFSET)
    [ -n "$id" ] || die "$conf has no area id (made by an older install); run install.sh stage"
    [ -f "$f" ] || die "$f missing; run install.sh stage"
    [ "$(stat -c %s "$f")" = "$(conf_get "$conf" SIZE)" ] || die "$f is not the size in $conf; run install.sh stage"
    read -r disk off < <(locate "$f")
    [ "$off" = "$OFFSET" ] || die "conf no longer matches $f (moved from $OFFSET to $off); run install.sh stage"
    [ "$(disk_id "$disk")" = "$(conf_get "$conf" DISKID)" ] || die "conf no longer matches $f (another disk); run install.sh stage"
    [ "$(header_fs "$f")" = "$MAGIC $id" ] || die "$f has lost its header; run install.sh stage"
    [ "$(header_raw "$disk" "$off")" = "$MAGIC $id" ] || die "raw read at $disk+$off does not show the header of $f"
    boot_check "$conf" "$disk" || die "the boot-time check does not find the area"
    echo "  ok: boot-log area still at $disk+$OFFSET (header id ${id:0:8} on the raw disk)" ;;
  read)
    conf=${2:?conf}
    OFFSET=$(conf_get "$conf" OFFSET); SIZE=$(conf_get "$conf" SIZE); id=$(conf_get "$conf" ID)
    [ -n "$id" ] || die "$conf has no area id (made by an older install); run install.sh stage"
    dev=$(SKY1_BOOTLOG_CONF=$conf sh "$BL" resolve) || die "the disk in $conf ($(conf_get "$conf" DISKID)) is not here"
    [ "$(header_raw "$dev" "$OFFSET")" = "$MAGIC $id" ] || die "no boot-log area at $dev+$OFFSET any more; run install.sh stage"
    dd if="$dev" bs=4096 count=$((SIZE / 4096 - 1)) skip=$((OFFSET / 4096 + 1)) iflag=direct status=none | tr -d '\000' ;;
  *) echo "usage: $0 setup <file> <conf> | prove <conf> <file> | read <conf>"; exit 2 ;;
esac
