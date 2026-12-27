#!/bin/bash
# initramfs/sky1-bootlog: the boot logger must write with a dd that seeks. klibc dd (the initramfs default) reads
# through the disk for seek=, which stalled boots for minutes with the area ~900 GiB into the disk. And it must
# write only where its area is: the disk is found by its id (a stand-in /sys/block here), and the area's header
# must carry the conf's id before every write. Runs the logger under dash (the closest POSIX sh to the initramfs
# one) against sparse files; no root, no block device needed. The last part (scripts/bootlog-area.sh on a real
# ext4) needs root and a loop device, and is skipped without them.
set -uo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
# shellcheck disable=SC1091
. "$HERE/lib.sh"
BL=$SRC_REPO/initramfs/sky1-bootlog
SH=$(command -v dash || command -v sh)
TIB=$((1024 * 1024 * 1024 * 1024))
mkdir -p "$T/bin" "$T/klibc" "$T/none" "$T/gnu"

# a busybox stand-in: "busybox dd ..." and "busybox blockdev ..." run the host tools; with $FAKE_UPTIME set,
# its dd also moves the clock 90 s on, as a slow writer would
cat > "$T/bin/busybox" <<'EOF'
#!/bin/sh
a=$1; shift
case "$*" in *seek=*) ;; *) FAKE_UPTIME= ;; esac
if [ "$a" = dd ] && [ -n "${FAKE_UPTIME:-}" ]; then echo "100.00 0.00" > "$FAKE_UPTIME"; fi
case "$a" in dd|blockdev) exec "$a" "$@" ;; *) echo "$a: applet not found" >&2; exit 127 ;; esac
EOF
# a klibc dd stand-in: no --version, and it would read through the disk (here it just records that it ran)
cat > "$T/klibc/dd" <<'EOF'
#!/bin/sh
case "$1" in --version) echo "Usage: dd [operand]..." >&2; exit 1 ;; esac
echo ran >> "${KLIBC_LOG:?}"; exit 0
EOF
chmod +x "$T/bin/busybox" "$T/klibc/dd"
for c in cat cut grep printf sync sleep head; do ln -sf "$(command -v $c)" "$T/klibc/$c"; ln -sf "$(command -v $c)" "$T/none/$c"; done
# GNU dd and the basics, without any busybox the host may have (CI runners do)
for c in cat cut grep printf sync sleep head dd; do ln -sf "$(command -v $c)" "$T/gnu/$c"; done

# area <offset> [header id]: a sparse disk "d0" (found through $FS/sys, as /sys/block is at boot) with a 64 KiB
# area at <offset> whose header carries the id (default: the conf's), and its conf
ID=00112233445566778899aabbccddeeff
FS=${T:?}/fake   # stand-ins for /sys/block and /dev
area() {
  rm -rf "$FS" "${T:?}/stop"; mkdir -p "$FS/sys/d0" "$FS/dev"; echo "eui.0011223344556677" > "$FS/sys/d0/wwid"
  DISK=$FS/dev/d0; truncate -s $(($1 + 65536)) "$DISK"
  printf 'SKY1BOOTLOG-AREA %s\n' "${2:-$ID}" | dd of="$DISK" bs=4096 seek=$(($1 / 4096)) conv=notrunc status=none
  printf 'DEV=/dev/nvme0n1\nDISKID=wwid:eui.0011223344556677\nOFFSET=%s\nSIZE=16384\nID=%s\n' "$1" "$ID" > "$T/conf"; : > "$T/kmsg"
}
# bl <tag> [VAR=value...] <cmd...>: run with a clean environment (PATH from $BPATH, else the host's)
bl() { env -i PATH="${BPATH:-$PATH}" SKY1_BOOTLOG_CONF="$T/conf" SKY1_TMP="$T/tmp" SKY1_KMSG="$T/kmsg" \
  SKY1_SYSBLOCK="$FS/sys" SKY1_DEVDIR="$FS/dev" SKY1_BOOTLOG_STOP="$T/stop" SKY1_BOOTLOG_PID="$T/pid" \
  SKY1_DMESG="echo bootlog-test-$1" "${@:2}"; }
check() { local n=$1; shift; if "$@"; then pass "$n"; else fail "$n"; fi; }
not() { ! "$@" >/dev/null 2>&1; }
at_area() { tail -c $((65536 - 4096)) "$DISK" | tr -d '\000' | grep >/dev/null "$1"; }   # the log: after the header block
header_kept() { [ "$(tail -c 65536 "$DISK" | head -c 4096 | tr -d '\000')" = "SKY1BOOTLOG-AREA ${1:-$ID}" ]; }
# the disk's first 64 KiB and the 64 KiB just before the area are still zero (the sparse rest is not read)
nothing_before() {
  local o; o=$(($(stat -c %s "$DISK") - 65536))
  [ "$({ head -c 65536 "$DISK"; dd if="$DISK" bs=4096 skip=$((o / 4096 - 16)) count=16 status=none; } | tr -d '\000' | wc -c)" -eq 0 ]
}

echo "-- GNU dd (the Armbian side: install.sh self-test, sky1-bootlog dump)"
area $TIB
check "writer is GNU dd" [ "$(BPATH=$T/gnu bl x SKY1_BUSYBOX=/nonexistent "$SH" "$BL" writer)" = dd ]
s=$(date +%s); BPATH=$T/gnu bl gnu SKY1_BUSYBOX=/nonexistent "$SH" "$BL" dump 2>/dev/null
check "a dump 1 TiB into the disk lands in the area" at_area bootlog-test-gnu
check "  within 10 s (dd seeks)" [ $(($(date +%s) - s)) -le 10 ]
check "  and nothing is written before the area" nothing_before
check "  and the header block is left as it was" header_kept
check "  and no slow-dump warning" [ ! -s "$T/kmsg" ]

echo "-- busybox dd (the initramfs: the copy the hook installs)"
area $TIB
check "writer is the private busybox" [ "$(bl x SKY1_BUSYBOX="$T/bin/busybox" "$SH" "$BL" writer)" = "$T/bin/busybox dd" ]
bl bb SKY1_BUSYBOX="$T/bin/busybox" "$SH" "$BL" dump 2>/dev/null
check "a dump 1 TiB in lands in the area" at_area bootlog-test-bb
check "  and nothing is written before the area" nothing_before

echo "-- only klibc dd"
area $TIB; : > "$T/klibc.log"
check "writer is none" [ "$(BPATH=$T/klibc bl x SKY1_BUSYBOX=/nonexistent "$SH" "$BL" writer)" = none ]
BPATH=$T/klibc bl kl KLIBC_LOG="$T/klibc.log" SKY1_BUSYBOX=/nonexistent "$SH" "$BL" dump 2>/dev/null
check "klibc dd is never run" [ ! -s "$T/klibc.log" ]
check "  nothing is written" eval '! at_area bootlog-test-kl && nothing_before'
check "  and the kernel log says why" grep -q '^<4>sky1-bootlog: no seeking dd' "$T/kmsg"
check "with no dd at all, writer is none" [ "$(BPATH=$T/none bl x SKY1_BUSYBOX=/nonexistent "$SH" "$BL" writer)" = none ]

echo "-- slow-dump warning"
area 8192; echo "10.00 0.00" > "$T/uptime"
bl slow SKY1_BUSYBOX="$T/bin/busybox" SKY1_UPTIME="$T/uptime" FAKE_UPTIME="$T/uptime" "$SH" "$BL" dump 2>/dev/null
check "a 90 s dump still writes the log" at_area bootlog-test-slow
check "  and warns in the kernel log with its time" grep -q '^<4>sky1-bootlog: manual dump took 90.00 s' "$T/kmsg"
area 8192; echo "10.00 0.00" > "$T/uptime"
bl fast SKY1_BUSYBOX="$T/bin/busybox" SKY1_UPTIME="$T/uptime" "$SH" "$BL" dump 2>/dev/null
check "a dump within 5 s does not warn" [ ! -s "$T/kmsg" ]

echo "-- the area's header is checked before every write"
# unchanged <name> <cmd...>: the command must leave the whole disk byte for byte as it was
unchanged() { local n=$1; shift; cp --sparse=always "$DISK" "$T/before"; "$@" 2>/dev/null; check "$n" cmp -s "$DISK" "$T/before"; }
dumpbb() { bl "$1" SKY1_BUSYBOX="$T/bin/busybox" "${@:2}" "$SH" "$BL" dump; }
area 1048576
check "check passes on a valid area" bl x SKY1_BUSYBOX="$T/bin/busybox" "$SH" "$BL" check
dumpbb ok 2>/dev/null
check "normal path: the log lands after the header" at_area bootlog-test-ok
check "  the header is kept" header_kept
dumpbb again 2>/dev/null
check "  and a second dump still finds it and writes" at_area bootlog-test-again
area 1048576 ffffffffffffffffffffffffffffffff
unchanged "another id in the header (an area made later, another install): nothing is written" dumpbb mism
check "  the kernel log says why" grep -q '^<4>sky1-bootlog: no boot-log area with this initrd.s id at .*; boot log not written' "$T/kmsg"
unchanged "  a later dump writes nothing either" dumpbb mism2
check "  and says it only once" [ "$(wc -l < "$T/kmsg")" = 1 ]
check "  check fails" not bl x SKY1_BUSYBOX="$T/bin/busybox" "$SH" "$BL" check
area 1048576; sed -i 's/^OFFSET=.*/OFFSET=524288/' "$T/conf"
unchanged "stale offset (the file moved; the conf points at other blocks): nothing is written" dumpbb stale
check "  the kernel log says why" grep -q 'no boot-log area' "$T/kmsg"
area 1048576; dd if=/dev/zero of="$DISK" bs=4096 seek=256 count=1 conv=notrunc status=none
unchanged "missing header (zeroed by setup before the file was replaced): nothing is written" dumpbb nohdr
area 1048576; printf 'some other file\nSKY1BOOTLOG-AREA %s\n' "$ID" | dd of="$DISK" bs=4096 seek=256 conv=notrunc status=none
unchanged "blocks reused by another file (id not on the first line): nothing is written" dumpbb reused
area 1048576; sed -i '/^ID=/d' "$T/conf"
unchanged "a conf without an id (older install): nothing is written" dumpbb legacy
check "  the kernel log says to run stage" grep -q 'has no area id' "$T/kmsg"
area 1048576 ffffffffffffffffffffffffffffffff
unchanged "start with a wrong header writes nothing" timeout 20 env -i PATH="$PATH" SKY1_BOOTLOG_CONF="$T/conf" SKY1_TMP="$T/tmp" SKY1_KMSG="$T/kmsg" \
  SKY1_SYSBLOCK="$FS/sys" SKY1_DEVDIR="$FS/dev" SKY1_BOOTLOG_STOP="$T/stop" SKY1_BOOTLOG_PID="$T/pid" SKY1_NETCONSOLE_CONF=/nonexistent \
  SKY1_BUSYBOX="$T/bin/busybox" SKY1_DMESG="echo bootlog-test-start" "$SH" "$BL" start
check "  and its 2 s loop ended by itself (said once)" [ "$(grep -c 'boot log not written' "$T/kmsg")" = 1 ]
unchanged "  final writes nothing either" bl fin SKY1_BUSYBOX="$T/bin/busybox" "$SH" "$BL" final

echo "-- the disk is found by its id, never by kernel name"
area 1048576
check "resolve prints the disk with the conf's id" [ "$(bl x "$SH" "$BL" resolve)" = "$FS/dev/d0" ]
check "diskid prints a disk's id" [ "$(bl x "$SH" "$BL" diskid d0)" = "wwid:eui.0011223344556677" ]
# the same disk under another kernel name, and another disk under the old name (a second NVMe probed first)
mv "$FS/sys/d0" "$FS/sys/d1"; mv "$FS/dev/d0" "$FS/dev/d1"; mkdir "$FS/sys/d0"; echo "eui.ffffffffffffffff" > "$FS/sys/d0/wwid"
truncate -s $((1048576 + 65536)) "$FS/dev/d0"; cp --sparse=always "$FS/dev/d0" "$T/other"; DISK=$FS/dev/d1
dumpbb moved 2>/dev/null
check "the disk under another kernel name still gets the log" at_area bootlog-test-moved
check "  and the disk that now has the old name is untouched" cmp -s "$FS/dev/d0" "$T/other"
area 1048576; echo "eui.ffffffffffffffff" > "$FS/sys/d0/wwid"
unchanged "no disk with the id: nothing is written" dumpbb gone
check "  silently (the disk may still come up)" [ ! -s "$T/kmsg" ]
area 1048576; mkdir "$FS/sys/d2"; cp "$FS/sys/d0/wwid" "$FS/sys/d2/wwid"; cp --sparse=always "$DISK" "$FS/dev/d2"
unchanged "two disks with the id: nothing is written" dumpbb twin
check "  to either of them" cmp -s "$FS/dev/d2" "$T/before"
check "  and the kernel log says why" grep -q 'more than one disk has the id' "$T/kmsg"
area 1048576; sed -i '/^DISKID=/d' "$T/conf"
unchanged "a conf without a disk id: nothing is written" dumpbb noid
# ids from sysfs, in order of preference; a device with none (loop, ram) never matches
mkdir -p "$FS/sys/sda/device" "$FS/sys/mmcblk0/device" "$FS/sys/sdb/device" "$FS/sys/loop0"
echo "naa.5000000000000001" > "$FS/sys/sda/device/wwid"; echo "0123456789abcdef" > "$FS/sys/mmcblk0/device/cid"
echo "Stick" > "$FS/sys/sdb/device/model"; echo "Maker" > "$FS/sys/sdb/device/vendor"; echo 1000 > "$FS/sys/sdb/size"
check "SCSI/USB: device/wwid" [ "$(bl x "$SH" "$BL" diskid sda)" = "wwid:naa.5000000000000001" ]
check "eMMC/SD: device/cid" [ "$(bl x "$SH" "$BL" diskid mmcblk0)" = "cid:0123456789abcdef" ]
check "last resort: vendor/model/size" [ "$(bl x "$SH" "$BL" diskid sdb)" = "model:Maker/Stick/1000" ]
check "a loop device has no id" not bl x "$SH" "$BL" diskid loop0

echo "-- scripts/bootlog-area.sh on ext4: the area is kept in place, and never freed with its id still on disk"
BA=$SRC_REPO/scripts/bootlog-area.sh; MNT=""
if [ "$(id -u)" != 0 ] || ! command -v mkfs.ext4 >/dev/null || ! command -v filefrag >/dev/null; then
  echo "  skip: needs root, mkfs.ext4 and filefrag"
else
  truncate -s 64M "$T/fs.img"; mkfs.ext4 -q -F "$T/fs.img"; mkdir -p "$T/mnt"
  if ! mount -o loop "$T/fs.img" "$T/mnt" 2>/dev/null; then echo "  skip: cannot loop-mount"; else
    MNT=$T/mnt; trap 'umount "$T/mnt" 2>/dev/null; rm -rf "${T:?}"' EXIT
    LOOP=$(findmnt -no SOURCE "$MNT"); L=${LOOP#/dev/}; F=$MNT/bootlog.bin; C=$T/area.conf
    # the loop device gets an id through the stand-in /sys/block; its node is the real one
    S2=$T/sys2; mkdir -p "$S2/$L"; echo "eui.1000000000000001" > "$S2/$L/wwid"
    ba() { SKY1_SYSBLOCK="$S2" bash "$BA" "$@"; }
    cget() { sed -n "s/^$1=//p" "$C"; }
    rawhdr() { dd if="$LOOP" bs=4096 skip=$(($1 / 4096)) count=1 iflag=direct status=none | head -n1 | tr -d '\000'; }
    expect_ok "setup makes the area" ba setup "$F" "$C"
    off1=$(cget OFFSET); id1=$(cget ID)
    check "  the conf has the disk's id, a 32-hex area id and the offset" \
      bash -c "[ '$(cget DISKID)' = wwid:eui.1000000000000001 ] && [[ '$id1' =~ ^[0-9a-f]{32}$ ]] && [ -n '$off1' ]"
    check "  the header is on the raw disk at that offset" [ "$(rawhdr "$off1")" = "SKY1BOOTLOG-AREA $id1" ]
    expect_ok "prove passes (and changes nothing)" ba prove "$C" "$F"
    check "  the log file and the conf are not world-readable (640 root:adm, or 600)" \
      bash -c "case \"\$(stat -c %a '$F') \$(stat -c %a '$C')\" in '640 640'|'600 600') ;; *) exit 1 ;; esac"
    cp "$C" "$T/conf1"
    expect_ok "setup again keeps the area" ba setup "$F" "$C"
    check "  same offset, same id, same conf" cmp -s "$C" "$T/conf1"
    # a dump by the boot logger with this conf, then read it back from the raw disk
    env -i PATH="$PATH" SKY1_BOOTLOG_CONF="$C" SKY1_TMP="$T/tmp" SKY1_KMSG="$T/kmsg" SKY1_SYSBLOCK="$S2" SKY1_BOOTLOG_STOP="$T/stop2" \
      SKY1_BUSYBOX=/nonexistent SKY1_DMESG="echo bootlog-test-ext4" "$SH" "$BL" dump 2>/dev/null
    check "the boot logger writes into the area, read shows it" bash -c "SKY1_SYSBLOCK='$S2' bash '$BA' read '$C' | grep >/dev/null bootlog-test-ext4"
    expect_ok "  and prove still passes (the header was not written over)" ba prove "$C" "$F"
    # the header is lost (an initrd from before the header existed wrote its log there): new id, same blocks
    chattr -i "$F" 2>/dev/null; dd if=/dev/zero of="$F" bs=4096 count=1 conv=notrunc,fsync status=none
    expect_fail "prove sees a lost header" "lost its header" ba prove "$C" "$F"
    expect_ok "setup writes a new header in place" ba setup "$F" "$C"
    check "  same blocks, new id" bash -c "[ '$(cget OFFSET)' = '$off1' ] && [ '$(cget ID)' != '$id1' ]"
    id2=$(cget ID)
    # the file is unusable (wrong size): it is replaced, and the old place loses its id before the blocks are freed
    chattr -i "$F" 2>/dev/null; truncate -s 4096 "$F"
    expect_ok "setup replaces a file that is not a whole area" ba setup "$F" "$C"
    id3=$(cget ID)
    check "  with a new id" [ "$id3" != "$id2" ]
    check "  and no header with the old id is left on the raw disk at the old place" [ "$(rawhdr "$off1")" != "SKY1BOOTLOG-AREA $id2" ]
    # an initrd still carrying the previous conf (id2 at off1) must not write
    printf 'DEV=%s\nDISKID=wwid:eui.1000000000000001\nOFFSET=%s\nSIZE=8388608\nID=%s\n' "$LOOP" "$off1" "$id2" > "$T/oldconf"
    check "  an initrd with the previous conf does not write" not env -i PATH="$PATH" SKY1_BOOTLOG_CONF="$T/oldconf" \
      SKY1_KMSG=/dev/null SKY1_SYSBLOCK="$S2" SKY1_BOOTLOG_STOP="$T/stop3" SKY1_BUSYBOX=/nonexistent "$SH" "$BL" check
    # the file moved (what e4defrag or a copy does): prove fails, setup makes the conf right again
    chattr -i "$F" 2>/dev/null; cp "$F" "$F.new"; sync; mv "$F.new" "$F"; sync
    expect_fail "prove sees a moved file" "no longer matches" ba prove "$C" "$F"
    expect_ok "setup after a move" ba setup "$F" "$C"
    expect_ok "  prove passes again" ba prove "$C" "$F"
    # another disk (the filesystem was copied): the id in the conf is not this disk's
    echo "eui.2000000000000002" > "$S2/$L/wwid"
    expect_fail "prove sees another disk" "another disk" ba prove "$C" "$F"
    expect_fail "read refuses when the disk is not there" "is not here" ba read "$C"
    chattr -i "$F" 2>/dev/null; umount "$MNT"; MNT=""
  fi
fi

echo "-- the initramfs hook picks the kernel being staged"
# A copy of the hook with initramfs-tools' hook-functions replaced by a copy_exec that records what it copies.
HK=$T/hook; mkdir -p "$HK/root/boot/sky1" "$HK/root/etc" "$HK/root/usr/sbin"
sed 's|^\. /usr/share/initramfs-tools/hook-functions$|copy_exec() { echo "$1 -> $2" >> "$HK_LOG"; }|' \
  "$SRC_REPO/initramfs/hook-sky1-bootlog" > "$HK/hook"
echo "AREA=x" > "$HK/root/etc/sky1-bootlog.conf"; : > "$HK/root/usr/sbin/sky1-bootlog"
hk() { rm -rf "$HK/dest" "$HK/log"; mkdir -p "$HK/dest"; : > "$HK/log"
  HK_LOG=$HK/log SKY1_ROOT=$HK/root version=$1 DESTDIR=$HK/dest "$SH" "$HK/hook" 2>/dev/null; }
logger_in() { grep -- '-> /bin/sky1-bootlog$' "$HK/log" >/dev/null && [ -f "$HK/dest/etc/sky1-bootlog.conf" ]; }
echo 7.3.11-sky1 > "$HK/root/boot/sky1/kernel.release"
hk 7.3.11-sky1; logger_in && pass "the kernel named in /boot/sky1/kernel.release gets the boot logger" || fail "release kernel: $(cat "$HK/log")"
hk 7.4.0-sky1; ! logger_in && pass "  another kernel (Armbian's own initrd builds) does not" || fail "foreign kernel got the logger"
echo 7.4.0-sky1 > "$HK/root/boot/sky1/kernel.release.new"
hk 7.4.0-sky1; logger_in && pass "the kernel being staged (kernel.release.new, before the rename) gets it too" || fail "staged kernel: $(cat "$HK/log")"
rm -f "$HK/root/boot/sky1/kernel.release.new"; mkdir -p "$HK/root/boot/sky1-test"; echo 7.3.11-sky1t > "$HK/root/boot/sky1-test/kernel.release.new"
hk 7.3.11-sky1t; logger_in && pass "  and so does a test kernel being staged in /boot/sky1-test" || fail "staged test kernel: $(cat "$HK/log")"

echo "-- the initramfs scripts parse"
for f in sky1-bootlog hook-sky1-bootlog init-top-sky1-bootlog init-bottom-sky1-bootlog; do
  check "$f" "$SH" -n "$SRC_REPO/initramfs/$f"
done
done_testing
