#!/bin/bash
# initramfs/sky1-bootlog: the boot logger must write with a dd that seeks. klibc dd (the initramfs default) reads
# through the disk for seek=, which stalled boots for minutes with the area ~900 GiB into the disk. Runs the logger
# under dash (the closest POSIX sh to the initramfs one) against sparse files; no root, no block device needed.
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
for c in cat cut grep printf sync sleep; do ln -sf "$(command -v $c)" "$T/klibc/$c"; ln -sf "$(command -v $c)" "$T/none/$c"; done
# GNU dd and the basics, without any busybox the host may have (CI runners do)
for c in cat cut grep printf sync sleep dd; do ln -sf "$(command -v $c)" "$T/gnu/$c"; done

# area <offset>: a sparse disk with a 64 KiB area at <offset>, and its conf
area() {
  rm -f "$T/disk"; truncate -s $(($1 + 65536)) "$T/disk"
  printf 'DEV=%s\nOFFSET=%s\nSIZE=16384\n' "$T/disk" "$1" > "$T/conf"; : > "$T/kmsg"
}
# bl <tag> [VAR=value...] <cmd...>: run with a clean environment (PATH from $BPATH, else the host's)
bl() { env -i PATH="${BPATH:-$PATH}" SKY1_BOOTLOG_CONF="$T/conf" SKY1_TMP="$T/tmp" SKY1_KMSG="$T/kmsg" \
  SKY1_DMESG="echo bootlog-test-$1" "${@:2}"; }
check() { local n=$1; shift; if "$@"; then pass "$n"; else fail "$n"; fi; }
at_area() { tail -c 65536 "$T/disk" | tr -d '\000' | grep -q "$1"; }
# the disk's first 64 KiB and the 64 KiB just before the area are still zero (the sparse rest is not read)
nothing_before() {
  local o; o=$(($(stat -c %s "$T/disk") - 65536))
  [ "$({ head -c 65536 "$T/disk"; dd if="$T/disk" bs=4096 skip=$((o / 4096 - 16)) count=16 status=none; } | tr -d '\000' | wc -c)" -eq 0 ]
}

echo "-- GNU dd (the Armbian side: install.sh self-test, sky1-bootlog dump)"
area $TIB
check "writer is GNU dd" [ "$(BPATH=$T/gnu bl x SKY1_BUSYBOX=/nonexistent "$SH" "$BL" writer)" = dd ]
s=$(date +%s); BPATH=$T/gnu bl gnu SKY1_BUSYBOX=/nonexistent "$SH" "$BL" dump 2>/dev/null
check "a dump 1 TiB into the disk lands in the area" at_area bootlog-test-gnu
check "  within 10 s (dd seeks)" [ $(($(date +%s) - s)) -le 10 ]
check "  and nothing is written before the area" nothing_before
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

echo "-- the initramfs scripts parse"
for f in sky1-bootlog hook-sky1-bootlog init-top-sky1-bootlog init-bottom-sky1-bootlog; do
  check "$f" "$SH" -n "$SRC_REPO/initramfs/$f"
done
done_testing
