#!/bin/bash
# scripts/preflight-boot.sh on a stand-in root: an Armbian-style grub.cfg with this repository's Sky1 entries and a
# hand-made Armbian cix-p1 test entry, stub kernels (one plain, one gzip-compressed) and cpio initrds. Each case is a
# mistake that was made on the board, or the way it should be done.
. "$(dirname "$0")/lib.sh"
P="$SRC_REPO/scripts/preflight-boot.sh"
for t in lsinitramfs cpio gzip; do command -v "$t" >/dev/null || { echo "  skip: $t not installed"; done_testing; exit; }; done
RD=$T/root U=1111-root
ARM=6.18.45-current-arm64 CIX=6.18.66-current-cix-p1 SKY=7.3.7-sky1
mkdir -p "$RD/boot/grub" "$RD/boot/sky1" "$RD/etc/default" "$T/bin"
# a kernel image: the banner as /proc/version prints it
banner() { echo "Linux version $1 (build@orangepi6) (gcc 15) #1 SMP PREEMPT"; }
# a real Image also holds the banner's template (no build number, no date) before the banner itself
printf 'MZ\0\0Linux version %s (build@orangepi6) (gcc 15) # SMP PREEMPT \n\0%s\n\0pad' $SKY "$(banner $SKY)" > "$RD/boot/sky1/vmlinuz"
printf 'MZ\0\0pad\0' > "$RD/boot/vmlinuz-$ARM"; printf 'xx%s\n\0' "$(banner $ARM)" | gzip -c >> "$RD/boot/vmlinuz-$ARM"
printf 'MZ\0\0%s\n\0' "$(banner $CIX)" > "$RD/boot/vmlinuz-$CIX"
# modules: the Sky1 kernel has NVMe and ext4 built in; the Armbian kernels have them as modules
for k in $ARM $CIX $SKY; do mkdir -p "$RD/lib/modules/$k"; echo dep > "$RD/lib/modules/$k/modules.dep"; done
printf 'kernel/drivers/nvme/host/nvme-core.ko\nkernel/drivers/nvme/host/nvme.ko\nkernel/fs/ext4/ext4.ko\nkernel/drivers/net/netconsole.ko\n' > "$RD/lib/modules/$SKY/modules.builtin"
for k in $ARM $CIX; do printf 'kernel/fs/mbcache.ko\n' > "$RD/lib/modules/$k/modules.builtin"; done
# initrd <file> <release> <module paths...>: a newc cpio with those files
initrd() {
  local f=$1 k=$2 d; d=$(mktemp -d); shift 2
  mkdir -p "$d/usr/lib/modules/$k"; echo dep > "$d/usr/lib/modules/$k/modules.dep"
  for m in "$@"; do mkdir -p "$d/usr/lib/modules/$k/$(dirname "$m")"; echo ko > "$d/usr/lib/modules/$k/$m"; done
  ( cd "$d" && find . | cpio -o -H newc --quiet ) > "$f"; rm -rf "$d"
}
NV="kernel/drivers/nvme/host/nvme.ko.zst kernel/drivers/nvme/host/nvme-core.ko.zst kernel/fs/ext4/ext4.ko.zst"
# shellcheck disable=SC2086
initrd "$RD/boot/initrd.img-$ARM" $ARM $NV
initrd "$RD/boot/sky1/initrd.img" $SKY
# shellcheck disable=SC2086
initrd "$RD/boot/initrd.img-$CIX" $CIX $NV
echo 'GRUB_DEFAULT=0' > "$RD/etc/default/grub"

GOODARM="root=UUID=$U ro rootwait console=ttyAMA2,115200 efi=noruntime clk_ignore_unused panic=10 console=tty1"
CIXLINE="root=UUID=$U ro rootwait panic=10 console=tty0 console=ttyAMA2,115200 earlycon=pl011,mmio32,0x040d0000 keep_bootcon efi=noruntime clk_ignore_unused nowatchdog watchdog_dev.handle_boot_enabled=0"
# the 2026-12-03 mistake: the generic Armbian command line on a cix-p1 kernel
BADCIX="root=UUID=$U ro console=ttyAMA2,115200 efi=noruntime panic=10 console=tty1 splash"
# The Sky1 entries come from install.sh itself, so a change there is tested here too.
printf '#!/bin/bash\necho %s\n' "$U" > "$T/bin/findmnt"; chmod +x "$T/bin/findmnt"
PATH=$T/bin:$PATH KERNEL_TRACK=7 WORK=/nonexistent bash -c ". '$SRC_REPO/scripts/install.sh'; NETCON_CONF=/nonexistent
  write_default_snippet '$T/44'; write_snippet '$T/45' acpi; write_snippet '$T/45dt' dt"
# mkcfg <cix-p1 entry args> [extra snippet]: grub.cfg as grub-mkconfig would make it
mkcfg() {
  {
    cat <<EOF
if [ -s \$prefix/grubenv ]; then
  load_env
fi
if [ "\${next_entry}" ] ; then
   set default="\${next_entry}"
   set next_entry=
   save_env next_entry
   set boot_once=true
else
   set default="0"
fi
function load_video {
  insmod all_video
}
menuentry 'Armbian GNU/Linux' --class armbian \$menuentry_id_option 'gnulinux-simple-$U' {
	load_video
	search --no-floppy --fs-uuid --set=root $U
	linux	/boot/vmlinuz-$ARM $GOODARM
	initrd	/boot/initrd.img-$ARM
}
submenu 'Advanced options for Armbian GNU/Linux' \$menuentry_id_option 'gnulinux-advanced-$U' {
	menuentry 'Armbian GNU/Linux, with Linux $ARM' --class armbian \$menuentry_id_option 'gnulinux-$ARM-advanced-$U' {
		search --no-floppy --fs-uuid --set=root $U
		linux	/boot/vmlinuz-$ARM $GOODARM
		initrd	/boot/initrd.img-$ARM
	}
}
EOF
    [ "${WITH_DEFAULT:-0}" = 1 ] && sh "$T/44"
    cat <<EOF
menuentry 'cix-p1 test' {
	search --no-floppy --fs-uuid --set=root $U
	linux /boot/vmlinuz-$CIX $1
	initrd /boot/initrd.img-$CIX
}
EOF
    [ -z "${2:-}" ] || sh "$2"
  } > "$RD/boot/grub/grub.cfg"
}
# arm <next_entry> [k=v...]: a fresh grubenv
arm() {
  rm -f "$RD/boot/grub/grubenv"; grub-editenv "$RD/boot/grub/grubenv" create
  [ -z "$1" ] || grub-editenv "$RD/boot/grub/grubenv" set "next_entry=$1"
  shift; [ $# = 0 ] || grub-editenv "$RD/boot/grub/grubenv" set "$@"
}
command -v grub-editenv >/dev/null || { echo "  skip: grub-editenv not installed"; done_testing; exit; }
# pre <args...>: the preflight against the stand-in root, the Armbian 6.18.45 kernel known to boot (it is running)
# shellcheck disable=SC2120  # called with --reboot and --entry through expect_ok/expect_fail
pre() {
  env SKY1_PF_ROOTDIR="$RD" SKY1_PF_SYSTEM=0 SKY1_FORCE=1 SKY1_PF_ROOT_UUID=$U SKY1_PF_BOOT_UUID=$U SKY1_PF_ROOT_FSTYPE=ext4 \
    SKY1_PF_UPTIME="${UPT:-600}" SKY1_PF_PROC_VERSION="$(banner "${RUNNING:-$ARM}")" SKY1_PF_STATE="${PFSTATE:-$T/state}" SERIAL_CAPTURE="${SC-on}" \
    bash "$P" "$@"
}

echo "-- the 2026-12-03 mistake: a cix-p1 test entry with the generic Armbian command line"
mkcfg "$BADCIX"; arm 'cix-p1 test'
expect_fail "refused: no clk_ignore_unused" "FAIL +missing clk_ignore_unused" pre
grep -q 'FAIL *missing rootwait' "$T/out" && pass "also: no rootwait" || fail "rootwait not reported"
grep -q 'FAIL *missing nowatchdog (Armbian cix-p1' "$T/out" && pass "also: the cix-p1 family parameters" || fail "cix-p1 family parameters not reported"
grep -q 'WARN *drops parameters the way-back entry .*clk_ignore_unused' "$T/out" && pass "the diff against the known-good entry names it" || fail "no diff against the known-good entry"
grep -q 'kernel says: Linux version 6.18.66-current-cix-p1' "$T/out" && pass "reads the kernel's version string" || fail "no version string"
grep -q 'nvme in the initrd' "$T/out" && pass "nvme found in the initrd (a module on Armbian)" || fail "nvme not found in the initrd"
expect_fail "--reboot refuses too" "NOT rebooting" pre --reboot

echo "-- the same kernel with the family's whole command line"
mkcfg "$CIXLINE"; arm 'cix-p1 test'
expect_ok "passes" pre
grep -q 'way-back kernel (6.18.45-current-arm64) has booted' "$T/out" && pass "the way back (gzip vmlinuz) is a kernel known to boot" || fail "way back not recognised"
grep -q '^== boot PREFLIGHT PASS' "$T/out" && pass "verdict line" || fail "no verdict line"
grep -qxF "$(banner $ARM)" "$T/state/booted-kernels" && pass "the running kernel is recorded as booting here" || fail "running kernel not recorded"

echo "-- serial evidence (2026-12-03: the edge 7.3.7 test boot went quiet at 0.02 s)"
mkcfg "${CIXLINE/console=tty0 console=ttyAMA2,115200/console=ttyAMA2,115200 console=tty0}"; arm 'cix-p1 test'
expect_fail "the screen as the last console= on a test boot is refused" "FAIL .*last console= is 'console=tty0'" pre
mkcfg "${CIXLINE/ keep_bootcon/}"; arm 'cix-p1 test'
expect_fail "a test boot without keep_bootcon is refused" "FAIL .*missing keep_bootcon" pre
mkcfg "${CIXLINE/ earlycon=pl011,mmio32,0x040d0000/}"; arm 'cix-p1 test'
expect_fail "a test boot without earlycon is refused" "FAIL .*no earlycon" pre
mkcfg "${CIXLINE/ keep_bootcon/}"; echo 'GRUB_DEFAULT=cix-p1 test' > "$RD/etc/default/grub"; arm ''
pre > "$T/out" 2>&1; grep -q 'WARN .*missing keep_bootcon' "$T/out" && pass "on the everyday default boot it is a warning" || fail "no warning on the default boot"
echo 'GRUB_DEFAULT=0' > "$RD/etc/default/grub"

echo "-- the initrd lacks nvme (a module kernel)"
mkcfg "$CIXLINE"; arm 'cix-p1 test'
# shellcheck disable=SC2086
initrd "$RD/boot/initrd.img-$CIX" $CIX kernel/fs/ext4/ext4.ko.zst
expect_fail "refused" "nvme is neither built into" pre
initrd "$RD/boot/initrd.img-$CIX" "6.18.65-current-cix-p1" kernel/drivers/nvme/host/nvme.ko
expect_fail "an initrd made for another kernel is refused" "initrd has no lib/modules/$CIX" pre
# shellcheck disable=SC2086
initrd "$RD/boot/initrd.img-$CIX" $CIX $NV

echo "-- device tree"
cp "$T/45dt" "$T/45plus"; sed -i 's/sky1-orangepi-6\.dtb/sky1-orangepi-6-plus.dtb/' "$T/45plus"
mkcfg "$CIXLINE" "$T/45plus"; arm 'Sky1 test (dt)'
expect_fail "the Plus device tree is refused" "Plus device tree" pre
mkcfg "$CIXLINE acpi=off"; arm 'cix-p1 test'
expect_fail "acpi=off without a device tree is refused" "acpi=off without a device tree" pre

echo "-- the repository's own one-time entry (install.sh arm acpi)"
mkcfg "$CIXLINE" "$T/45"; arm 'Sky1 test (acpi)'
expect_ok "passes" pre
grep -q 'has rootdelay=180' "$T/out" && pass "Sky1 kernel: rootdelay=180 checked" || fail "rootdelay not checked"
grep -q 'nvme built into 7.3.7-sky1' "$T/out" && pass "nvme built in" || fail "built-in nvme not seen"
expect_ok "--entry checks an entry before it is armed" pre --entry 'Sky1 test (acpi)'
arm ''
expect_fail "--entry with --reboot needs it armed" "is not armed" pre --entry 'Sky1 test (acpi)' --reboot

echo "-- first boot of a new kernel as the default"
echo 'GRUB_DEFAULT=cix-p1 test' > "$RD/etc/default/grub"; mkcfg "$CIXLINE"; arm ''
expect_fail "a kernel never seen booting as the default is refused" "has not booted on this board is the default" pre
echo 'GRUB_DEFAULT=0' > "$RD/etc/default/grub"
WITH_DEFAULT=1 mkcfg "$CIXLINE"; arm ''
expect_ok "the Sky1 default with its automatic fallback is allowed" pre
grep -q "WARN .*automatic fallback to Armbian covers it" "$T/out" && pass "with a warning to boot it once first" || fail "no warning"
grep -q "way back if this boot fails: 'Armbian GNU/Linux'" "$T/out" && pass "the way back is entry 0" || fail "way back is not entry 0"
WITH_DEFAULT=1 mkcfg "$CIXLINE"; arm '' sky1_failed=1
expect_ok "after a failed Sky1 boot, the default is Armbian again" pre
grep -q "next boot: the default entry '0'" "$T/out" && pass "default resolved to entry 0" || fail "default not entry 0"

echo "-- the running Sky1 kernel as the way back"
WITH_DEFAULT=1 mkcfg "$CIXLINE"; arm 'cix-p1 test'
RUNNING=$SKY expect_ok "passes" pre
grep -q 'way-back kernel (7.3.7-sky1) has booted' "$T/out" && pass "matched against /proc/version past the banner template" || fail "running Sky1 kernel not recognised as the way back"

echo "-- addresses stay out of the output"
mkcfg "$CIXLINE netconsole=6665@192.0.2.10/end0,6666@192.0.2.1/02:00:5e:00:53:01"; arm 'cix-p1 test'
pre > "$T/out" 2>&1
! grep -qE '192\.0\.2\.|02:00:5e' "$T/out" && grep -q 'netconsole=6665@<ip>/end0,6666@<ip>/<mac>' "$T/out" && pass "IP and MAC addresses masked" || fail "addresses printed"

echo "-- a staged test kernel is also the Sky1 default's kernel (install.sh stage replaces /boot/sky1)"
WITH_DEFAULT=1 mkcfg "$CIXLINE" "$T/45"; arm 'Sky1 test (acpi)'
# a fresh record each time: only the running kernel counts as booted here
PFSTATE=$T/st1 expect_ok "allowed when the Sky1 default falls back to a kernel known to boot" pre
grep -q "WARN .*falls back to 'Armbian GNU/Linux', which has" "$T/out" && pass "with a warning (two resets)" || fail "no two-step warning"
WITH_DEFAULT=1 mkcfg "$CIXLINE" "$T/45"; arm 'Sky1 test (acpi)'
PFSTATE=$T/st2 RUNNING=$CIX expect_fail "refused when entry 0 has not been seen booting either" "nothing proven is behind it" pre
WITH_DEFAULT=1 mkcfg "$CIXLINE" "$T/45"; arm 'Sky1 test (acpi)' sky1_failed=1
PFSTATE=$T/st3 expect_ok "after a failed Sky1 boot the way back is Armbian itself" pre
grep -q "way back if this boot fails: 'Armbian GNU/Linux'" "$T/out" && pass "way back is entry 0" || fail "way back not entry 0"

echo "-- a test kernel (SKY1_TEST=1) in /boot/sky1-test: the release kernel stays the way back"
TK=7.3.7-sky1t; mkdir -p "$RD/boot/sky1-test" "$RD/lib/modules/$TK"
printf 'MZ\0\0%s\n\0' "$(banner $TK)" > "$RD/boot/sky1-test/vmlinuz"
cp "$RD/lib/modules/$SKY/modules.builtin" "$RD/lib/modules/$SKY/modules.dep" "$RD/lib/modules/$TK/"
initrd "$RD/boot/sky1-test/initrd.img" $TK
PATH=$T/bin:$PATH SKY1_TEST=1 KERNEL_TRACK=7 WORK=/nonexistent bash -c ". '$SRC_REPO/scripts/install.sh'; NETCON_CONF=/nonexistent; write_snippet '$T/45t' acpi"
grep -q 'linux /boot/sky1-test/vmlinuz' "$T/45t" && pass "install.sh arm (SKY1_TEST=1) boots /boot/sky1-test" || fail "test entry does not use /boot/sky1-test"
WITH_DEFAULT=1 mkcfg "$CIXLINE" "$T/45t"; arm 'Sky1 test (acpi)'
PFSTATE=$T/st4 RUNNING=$SKY expect_ok "passes with the running release kernel as the way back" pre
grep -q "kernel says: Linux version $TK" "$T/out" && grep -q 'way-back kernel (7.3.7-sky1) has booted' "$T/out" \
  && pass "test kernel next, release kernel behind it" || fail "test/release kernels not as expected"
! grep -q 'WARN .*falls back to' "$T/out" && pass "no two-reset warning: the way back itself is proven" || fail "still the two-step way back"

echo "-- the board right now"
mkcfg "$CIXLINE"; arm 'cix-p1 test'
UPT=45 expect_fail "a quick reboot (up 45 s) is refused" "up only 45 s" pre
SC='' expect_fail "serial capture must be stated" "SERIAL_CAPTURE not set" pre
SC=none expect_ok "no serial adapter: a warning only" pre
mkdir -p "$RD/var/lib/sky1"; touch "$RD/var/lib/sky1/reboot-cycle.conf"
expect_fail "a running reboot cycle is refused" "a reboot cycle is running" pre
rm -f "$RD/var/lib/sky1/reboot-cycle.conf"

echo "-- UEFI variables and the way back"
GOODARM=${GOODARM/efi=noruntime /} mkcfg "$CIXLINE"; arm 'cix-p1 test'
expect_fail "an entry without efi=noruntime is refused" "without efi=noruntime.*Armbian GNU/Linux" pre
mkcfg "$CIXLINE"; arm 'Armbian GNU/Linux'; echo 'GRUB_DEFAULT=Armbian GNU/Linux' > "$RD/etc/default/grub"
expect_fail "a one-time entry that is also the default has no way back" "no way back" pre
echo 'GRUB_DEFAULT=0' > "$RD/etc/default/grub"
mkcfg "$CIXLINE"; arm 'no such entry'
expect_fail "an armed entry that is not in grub.cfg is refused" "matches 0 entries" pre
mkcfg "$CIXLINE"; arm 'Advanced options for Armbian GNU/Linux>Armbian GNU/Linux, with Linux 6.18.45-current-arm64'
# (the Armbian entry fails as a test boot: its tty1 is the last console; only the lookup is checked here)
pre > "$T/out" 2>&1; grep -q "PASS entry .* found once: 'Advanced options" "$T/out" && pass "a submenu path resolves (title>title)" || fail "title path not resolved"
mkcfg "$CIXLINE"; arm '1>0'
pre > "$T/out" 2>&1
grep -q "found once: 'Advanced options for Armbian GNU/Linux>Armbian GNU/Linux, with Linux $ARM'" "$T/out" && pass "by numbers too" || fail "number path not resolved"
echo "-- the known-kernels list on the live board (2026-12-09: an empty journal search hid the preflight's own record)"
# known_kernels and is_known as the script has them, with SYSTEM=1, a journalctl that finds nothing (exit 1) and a
# record that lists the kernel
mkdir -p "$T/kk/bin" "$T/kk/state"; printf '#!/bin/sh\nexit 1\n' > "$T/kk/bin/journalctl"; chmod +x "$T/kk/bin/journalctl"
banner 7.3.11-sky1 > "$T/kk/state/booted-kernels"
kk() {
  PATH=$T/kk/bin:$PATH bash -c "set -uo pipefail; SYSTEM=1 RD='$T/kk' STATE='$T/kk/state'
    proc_version() { banner $ARM; }; banner() { echo \"Linux version \$1 (build@orangepi6) (gcc 15) #1 SMP PREEMPT\"; }
    $(sed -n -e '/^trim()/p' -e '/^known_kernels()/,/^}/p' -e '/^is_known()/,/^}/p' "$P")
    is_known \"\$1\"" _ "$1"
}
kk "$(banner 7.3.11-sky1)" && pass "a kernel in the record is known though the journal search finds nothing" || fail "empty journal search hides the record"
kk "$(banner $ARM)" && pass "the running kernel is known" || fail "running kernel not known"
! kk "$(banner 7.3.9-sky1)" && pass "a kernel in no source is still unknown" || fail "unknown kernel accepted"
done_testing
