#!/bin/bash
# Install the Sky1 test kernel beside Armbian, without touching Armbian's files or GRUB default.
#
#   sudo KERNEL_TRACK=7 WORK=/home/<user>/sky1-build scripts/install.sh stage
#                                     # modules, /boot/sky1/*, boot logger, initramfs; then verify (or KERNEL_TRACK=6.18)
#   sudo WORK=...                     scripts/install.sh verify     # re-run every check (no changes)
#   sudo WORK=...                     scripts/install.sh arm dt     # GRUB entry (device tree, GPU) as LAST entry, arm ONE boot
#   sudo WORK=...                     scripts/install.sh arm acpi   # same kernel in ACPI mode (diagnostic: kernel/initrd OK?)
#   sudo                              scripts/install.sh disarm     # remove the entry, clear next_entry
#   sudo                              scripts/install.sh prune      # after a passed check: drop older sky1 module trees
#   sudo                              scripts/install.sh bootlog    # print the raw boot log written by the last test boot
#
# A test kernel (SKY1_TEST=1, release <KV>-sky1t, built in its own WORK) goes to /boot/sky1-test instead, so the release
# kernel in /boot/sky1 stays the default and the way back:
#   sudo SKY1_TEST=1 KERNEL_TRACK=7 WORK=<test build folder> scripts/install.sh stage
#   sudo SKY1_TEST=1 WORK=<test build folder> SERIAL_CAPTURE=on scripts/install.sh arm acpi
#   sudo                              scripts/install.sh unstage-test   # remove it again (and its GRUB entry, if any)
#
# The .deb kernel packages (scripts/package-deb.sh) ship a copy of this script and run `stage` and `default` from
# their postinst with SKY1_PKG=1: WORK then points at the package's files, and dpkg has already put the modules in
# /lib/modules/<release>.
#
# stage needs the track named (KERNEL_TRACK=7 or 6.18, after sudo: sudo drops it when it is set before sudo), as every
# step that installs a kernel does (kernel.conf): the track remembered in $WORK is never used to pick the kernel to
# install. Every command that reads the build folder (stage, verify, arm, default) only takes a tree this
# repository's scripts made for that track (scripts/lib-guard.sh).
#
# Kernel, initrd and DTB live in /boot/sky1/, so Armbian's 10_linux never generates entries for them.
# The GRUB snippet is 45_sky1 (after 10_linux), so entry 0, the default, stays Armbian.
# The initramfs is built from a private confdir, /etc/sky1/initramfs-tools, which Armbian never uses.
set -euo pipefail

die()  { echo "FAIL: $*" >&2; exit 1; }
ok()   { echo "  ok: $*"; }
need_root() { [ "$(id -u)" -eq 0 ] || die "run with sudo"; }
# Temporary folders of this run (newtmp), removed however it ends: a verify check that failed half-way used to leave
# its unpacked initrd in /tmp.
TMPS=(); trap 'rm -rf "${TMPS[@]}"' EXIT
newtmp() { NEWTMP=$(mktemp -d); TMPS+=("$NEWTMP"); }   # sets NEWTMP
# grubenv edits: in place and flushed past the ext4 journal, so GRUB sees them even after a quick reboot
genv() { bash "$(dirname "${BASH_SOURCE[0]}")/grubenv.sh" "$@" || die "grubenv $1 failed"; }
# trusted_file <file>: root is about to source it or put it where root and the initramfs read it. It comes from
# the build folder, which belongs to a user: accept it only when it is root's or the invoking user's own
# (sudo's SUDO_UID) and nobody else can write it. Otherwise any other account, or anything that got a file into
# a group- or world-writable place, would run as root at the next stage.
trusted_file() {
  local f=$1 o m; o=$(stat -Lc %u "$f") || die "cannot stat $f"; m=$(stat -Lc %a "$f")
  [ "$o" = 0 ] || [ "$o" = "${SUDO_UID:-0}" ] ||
    die "$f belongs to uid $o, not to root or to the user running sudo (uid ${SUDO_UID:-0}); root will not read it. Check the file, then: sudo chown ${SUDO_UID:-0} $f"
  (( (8#$m & 022) == 0 )) || die "$f is writable by its group or by others (mode $m); root will not read it. Check the file, then: chmod go-w $f"
}
# netcon_load <file>: REMOTE_IP REMOTE_MAC LOCAL_IP LOCAL_MAC from a netconsole conf, read as KEY=value data (never
# sourced: it starts as a user's file, and its values go onto the kernel command line in grub.cfg). Anything
# but addresses is refused.
netcon_load() {
  local f=$1 k v
  for k in REMOTE_IP REMOTE_MAC LOCAL_IP LOCAL_MAC; do
    v=$(sed -n "s/^[[:space:]]*\(export[[:space:]][[:space:]]*\)\{0,1\}$k=//p" "$f" | tail -1)
    v=${v%$'\r'}; v=${v#[\"\']}; v=${v%[\"\']}
    case "$k" in
      *_IP)  [[ "$v" =~ ^[0-9a-fA-F:.]+$ ]] || die "$k in $f is not an IP address: '$v'" ;;
      *_MAC) [[ "$v" =~ ^([0-9a-fA-F]{2}:){5}[0-9a-fA-F]{2}$ ]] || die "$k in $f is not a MAC address: '$v'" ;;
    esac
    printf -v "$k" '%s' "$v"
  done
}
# stage and default put a kernel with the non-Plus device tree in the boot path. setup.sh's preflight checks the
# board, but `setup.sh stage`, `setup.sh default` and this script run by hand never passed through it.
need_board() { local why; why=$(board_problem) || die "$why. Nothing was installed. $BOARD_OVERRIDE_HINT"; }
# put <mode> <source> <destination>: replace a file GRUB or the boot depends on. The copy goes to a temporary
# name in the same directory, is flushed, and is renamed over the old file: a full disk, an error or a power cut
# leaves either the old file or the new one, never a truncated kernel, initrd, DTB or grub.cfg.
put() {
  install -m"$1" "$2" "$3.new" || { rm -f "$3.new"; die "cannot write $3.new (disk full?); $3 left as it was"; }
  if ! sync "$3.new" || ! mv -f "$3.new" "$3"; then rm -f "$3.new"; die "cannot replace $3; it is left as it was"; fi
}
# The default entry boots $BOOTDIR/vmlinuz with $BOOTDIR/initrd.img, so stage replaces the boot files as one set:
# each new file (the initrd included, which mkinitramfs takes a while to build and can fail on) is written and
# flushed as <name>.new first, and only when all of them are there are they renamed into place, one right after the
# other. A failure before that leaves the old kernel, initrd, DTB, config and kernel.release whole; a power cut
# inside the few renames is the only window left. (The kernel used to go in before the initrd was built: a failed
# mkinitramfs left the new kernel with the old initrd under the "Sky1 (acpi)" default.)
boot_set_drop() { local f; for f in $BOOT_SET; do rm -f "$BOOTDIR/$f.new"; done; }   # a failed stage's leftovers
boot_set_add() {  # boot_set_add <source> <name>: <source> as $BOOTDIR/<name>.new, mode 644
  install -m644 "$1" "$BOOTDIR/$2.new" || { boot_set_drop; die "cannot write $BOOTDIR/$2.new (disk full?); $BOOTDIR left as it was"; }
}
boot_set_commit() {  # every <name>.new of the set is there: flush them, then rename them all over the old files
  local f
  for f in $BOOT_SET; do
    [ -s "$BOOTDIR/$f.new" ] || { boot_set_drop; die "$BOOTDIR/$f.new missing or empty; $BOOTDIR left as it was"; }
  done
  for f in $BOOT_SET; do sync "$BOOTDIR/$f.new" || { boot_set_drop; die "cannot flush $BOOTDIR/$f.new; $BOOTDIR left as it was"; }; done
  for f in $BOOT_SET; do
    mv -f "$BOOTDIR/$f.new" "$BOOTDIR/$f" || die "cannot rename $BOOTDIR/$f.new: $BOOTDIR may now hold files of two kernels.
       Do not reboot into sky1: run stage again, or make Armbian the default (install.sh undefault)"
  done
}
# GRUB reads ext4 without replaying the journal, so a rename it must see has to be checkpointed (grubenv.sh).
flush_fs() { SKY1_GRUBENV=$1 SKY1_GRUBENV_QUIET=1 bash "$(dirname "${BASH_SOURCE[0]}")/grubenv.sh" flush; }   # $1 = a file on that filesystem
# gen_cfg <out>: grub-mkconfig into <out>. Its chatter is hidden, its errors are not.
gen_cfg() { local log; log=$(grub-mkconfig -o "$1" 2>&1) || { echo "$log" >&2; return 1; }; }
# The entries find the ROOT filesystem by UUID and load $BOOTDIR/vmlinuz from it. With /boot on its own
# partition that path does not exist there (the files are at /sky1/... of another filesystem), GRUB could load
# nothing and a headless board would depend on the fallback at every boot. Refuse instead of installing that.
check_boot_fs() {
  # $BOOTDIR does not exist before the first install, or after another kernel package's prerm removed it:
  # ask about the nearest directory that exists (findmnt --target fails on a missing path)
  local r b t=$BOOTDIR
  while [ ! -e "$t" ]; do t=$(dirname "$t"); done
  r=$(findmnt -no UUID /) || true; b=$(findmnt -no UUID --target "$t") || true
  [ -n "$r" ] || die "no root UUID"
  [ "$b" = "$r" ] || die "$BOOTDIR is not on the root filesystem (a separate /boot partition?). The sky1 GRUB entries
       load $BOOTDIR/vmlinuz from the root filesystem, so they could not find the kernel. This layout is not
       supported: keep /boot on the root filesystem (Armbian's default)."
}

REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck disable=SC1091
. "$REPO/kernel.conf"
# shellcheck disable=SC1091
. "$REPO/scripts/lib-guard.sh"   # board_problem
DTB_NAME=sky1-orangepi-6.dtb
BOOT_SET="vmlinuz initrd.img $DTB_NAME config kernel.release"   # replaced together by stage (boot_set_commit)
# A test kernel (SKY1_TEST=1, release <KV>-sky1t) has its own boot folder, so the release kernel in /boot/sky1 stays
# the default and the way back from its one-time boot.
if [ "$SKY1_TEST" = 1 ]; then BOOTDIR=${BOOTDIR:-/boot/sky1-test}; else BOOTDIR=${BOOTDIR:-/boot/sky1}; fi
MODROOT=${MODROOT:-}   # test hook: alternate root for /lib/modules
GRUB_SNIPPET=/etc/grub.d/45_sky1
ENTRY_PREFIX="Sky1 test"
CONFDIR=/etc/sky1/initramfs-tools
BOOTLOG_FILE=/var/lib/sky1/bootlog.bin
BOOTLOG_CONF=/etc/sky1-bootlog.conf
NETCON_CONF=/etc/sky1-netconsole.conf
# HARDENING=on (default) or speed: speed boots with the costly hardening options switched off (docs/HARDENING.md)
HARDENING_CONF=${HARDENING_CONF:-/etc/sky1-hardening.conf}

load_build() {
  : "${WORK:?set WORK to the build directory}"
  SRC=$WORK/linux-$KV
  # Only a tree made by this repository's scripts for this track, as setup.sh stage checks it: sudo drops
  # KERNEL_TRACK, and the track remembered in $WORK could otherwise pick another track's tree. A package's tree has
  # no stamp; dpkg and package-deb.sh checked it.
  [ "${SKY1_PKG:-0}" = 1 ] || guard_check_tree "$SRC" install
  [ -f "$SRC/include/config/kernel.release" ] || die "no kernel.release; build not finished"
  KREL=$(cat "$SRC/include/config/kernel.release")
  [ -n "$KREL" ] || die "empty kernel release"
  [ -f "$SRC/arch/arm64/boot/Image" ] || die "Image missing"
  [ -f "$SRC/arch/arm64/boot/dts/cix/$DTB_NAME" ] || die "$DTB_NAME missing"
  # A package's files carry the times dpkg gave them, so the freshness check only applies to build trees.
  [ "${SKY1_PKG:-0}" = 1 ] || [ "$SRC/arch/arm64/boot/Image" -nt "$SRC/.config" ] || die "Image older than .config; rebuild"
  if [ "${SKY1_PKG:-0}" != 1 ]; then
    [ -f "$WORK/env.sh" ] || die "$WORK/env.sh missing (setup.sh packages writes it)"
    trusted_file "$WORK/env.sh"   # sourced by root
    # shellcheck disable=SC1091
    . "$WORK/env.sh"
  fi
}

# Only for an r8125 build (NIC_DRIVER=r8125); the default r8169 reads the real MACs itself.
# Under the sky1 kernel the vendor r8125 driver cannot read the NICs' MAC addresses in ACPI
# mode and picks random ones (new DHCP lease, netconsole target missing). Pin each port, by
# PCI path, to the address Armbian's r8169 reads. Driver=r8125 means Armbian never matches.
# The initramfs udev hook copies /etc/systemd/network/*.link, so it applies there too.
# Under sky1 the NICs sit behind platform host bridges, so their ID_PATH gains a prefix
# (platform-sky1-pcie.3.auto-pci-0000:61:00.0); Path= is a glob ending in the PCI address.
LINK_PREFIX=/etc/systemd/network/10-sky1-
# NIC driver built into kernel $1 (from its modules.builtin): r8169 or r8125.
nic_driver() {
  if grep -q "/r8169\.ko" "$MODROOT/lib/modules/$1/modules.builtin"; then echo r8169; else echo r8125; fi
}
write_links() {
  local n path mac drv count=0
  rm -f "$LINK_PREFIX"*.link
  for n in /sys/class/net/*; do
    drv=$(basename "$(readlink -f "$n/device/driver" 2>/dev/null)" 2>/dev/null) || continue
    [ "$drv" = r8169 ] || continue
    path=$(udevadm info -q property -p "$n" | sed -n 's/^ID_PATH=//p')
    mac=$(cat "$n/address")
    [[ "$path" =~ ^pci-[0-9a-f:.]+$ ]] || die "unexpected ID_PATH '$path' for ${n##*/}"
    [[ "$mac" =~ ^([0-9a-f]{2}:){5}[0-9a-f]{2}$ ]] && [ "$mac" != 00:00:00:00:00:00 ] || die "bad MAC for ${n##*/}"
    # A random MAC from r8125 is locally administered (bit 1 of the first byte) and survives a
    # warm reset in the NIC, where r8169 then reads it. Never pin that; a full power-off (~30 s)
    # makes the NIC reload its factory address.
    (( (16#${mac:0:2} & 2) == 0 )) || die "${n##*/} has a locally administered MAC ($mac), probably a random one left by r8125 over a warm reset; power the board off for 30 s and run stage again"
    printf '[Match]\nDriver=r8125\nPath=*%s\n\n[Link]\nMACAddress=%s\nMACAddressPolicy=none\nNamePolicy=keep kernel database onboard slot path\nAlternativeNamesPolicy=database onboard slot path\n' \
      "$path" "$mac" > "$LINK_PREFIX$path.link"
    count=$((count + 1))
  done
  [ "$count" -ge 1 ] || die "no r8169 NICs found; run stage from Armbian"
  ok "pinned $count NIC MAC(s) for r8125 under sky1 ($LINK_PREFIX*.link)"
}

# networkd: keep the configuration through the short carrier drop of a deep-suspend resume. By default networkd
# tears down DHCP and RA config the moment the carrier goes, and with the link back in the same second an RA can
# race the teardown: "Failed to configure NDisc route ... Nexthop id does not exist" puts the link in the Failed
# state (seen 1 in 4 resumes on 2026-12-07; once per kernel in the release test it went with a 2-minute outage).
# The r8169 link is back within about 12 s of resume, so 15 s covers it; a real unplug only waits 15 s longer.
# A drop-in for whichever .network file networkd uses for each r8169 port (netplan's on Armbian); nothing without networkd.
NET_DROPIN=50-orangepi6-resume.conf
write_net_dropins() {
  local n f d count=0
  command -v networkctl >/dev/null && systemctl is-active -q systemd-networkd 2>/dev/null || {
    echo "  note: systemd-networkd not running; no resume carrier drop-in"; return 0; }
  for n in /sys/class/net/*; do
    [ "$(basename "$(readlink -f "$n/device/driver" 2>/dev/null)" 2>/dev/null)" = r8169 ] || continue
    f=$(networkctl status "${n##*/}" --no-pager 2>/dev/null | sed -n 's/^ *Network File: *//p' | head -1)
    case "$f" in /*.network) ;; *) continue ;; esac
    d=/etc/systemd/network/${f##*/}.d
    install -d -m755 "$d"
    printf '# orangepi6 install.sh: keep DHCP/RA config through the carrier drop of a deep-suspend resume
[Network]
IgnoreCarrierLoss=15s
' > "$d/$NET_DROPIN.new"
    chmod 644 "$d/$NET_DROPIN.new"; mv -f "$d/$NET_DROPIN.new" "$d/$NET_DROPIN"
    count=$((count + 1))
  done
  [ "$count" -ge 1 ] || { echo "  note: no r8169 port managed by networkd; no resume carrier drop-in"; return 0; }
  networkctl reload 2>/dev/null || true
  ok "networkd keeps the network through a resume's carrier drop (IgnoreCarrierLoss=15s for $count r8169 port(s))"
}

verify_links() {  # $1 = unpacked initrd root
  local f n cnt=0
  if [ "$(nic_driver "$KREL")" = r8169 ]; then
    for f in "$LINK_PREFIX"*.link; do [ -e "$f" ] && die "$f left over; r8169 needs no MAC pins (run stage)"; done
    ok "r8169 kernel: no NIC MAC pins needed"
    return
  fi
  for f in "$LINK_PREFIX"*.link; do
    [ -f "$f" ] || die "no $LINK_PREFIX*.link (run stage)"
    grep -qx 'Driver=r8125' "$f" || die "$f does not match only r8125"
    cmp -s "$f" "$1/usr/lib/systemd/network/${f##*/}" || die "${f##*/} missing or stale in initrd"
    cnt=$((cnt + 1))
  done
  # On Armbian (r8169) the pin must not apply: udev must still pick its default .link.
  for n in /sys/class/net/*; do
    [ -e "$n/device" ] || continue
    # Under the sky1 kernel (r8125) the pin is supposed to apply; only check r8169 ports.
    [ "$(basename "$(readlink -f "$n/device/driver")")" = r8169 ] || continue
    ! udevadm test-builtin net_setup_link "$n" 2>&1 | grep >/dev/null '10-sky1-' || die "${n##*/}: sky1 .link applies under Armbian"
  done
  ok "$cnt NIC MAC pin(s) in initrd, inert under Armbian's r8169"
}

verify_bootlog() {
  [ -f "$BOOTLOG_CONF" ] || die "$BOOTLOG_CONF missing"
  "$REPO/scripts/bootlog-area.sh" prove "$BOOTLOG_CONF" "$BOOTLOG_FILE"
  if [ -f "$NETCON_CONF" ]; then
    local REMOTE_IP REMOTE_MAC LOCAL_IP LOCAL_MAC
    netcon_load "$NETCON_CONF"
    ok "netconsole target configured"
  else
    echo "  note: no $NETCON_CONF; netconsole disabled"
  fi
}

# check_initrd <initrd>: what the initrd for $KREL must hold and do (modules, the boot logger and its config, busybox,
# the NVMe probe retry, programs that run inside it, the logger's self-test). verify runs it on the installed initrd;
# stage runs it on initrd.img.new before the boot set is replaced, so a bad initrd never reaches the default entry.
check_initrd() {
  [ -s "$1" ] || die "$1 missing or empty"
  local L; L=$(lsinitramfs "$1")
  grep -q "lib/modules/$KREL/modules.dep" <<<"$L" || die "initrd has no modules for $KREL"
  grep -qx 'usr/bin/sky1-bootlog' <<<"$L" || die "initrd lacks the boot logger"
  grep -qx 'etc/sky1-bootlog.conf' <<<"$L" || die "initrd lacks the boot-log config"
  grep -qx 'scripts/init-top/sky1-bootlog' <<<"$L" || die "initrd lacks init-top/sky1-bootlog"
  grep -qx 'usr/lib/sky1/busybox' <<<"$L" || die "initrd lacks the boot logger's busybox (install busybox, rebuild the initrd)"
  grep -qx 'usr/bin/sky1-nvme-retry' <<<"$L" || die "initrd lacks the NVMe probe retry"
  grep -qx 'scripts/local-block/sky1-nvme-retry' <<<"$L" || die "initrd lacks local-block/sky1-nvme-retry"
  local T; newtmp; T=$NEWTMP
  unmkinitramfs "$1" "$T"
  local IR=$T; [ -d "$T/main" ] && IR=$T/main
  grep -q '^/scripts/init-top/sky1-bootlog ' "$IR/scripts/init-top/ORDER" || die "init-top ORDER does not run sky1-bootlog"
  grep -q '^/scripts/init-bottom/sky1-bootlog ' "$IR/scripts/init-bottom/ORDER" || die "init-bottom ORDER does not run sky1-bootlog"
  grep -q '^/scripts/local-block/sky1-nvme-retry ' "$IR/scripts/local-block/ORDER" || die "local-block ORDER does not run sky1-nvme-retry"
  cmp -s "$IR/etc/sky1-bootlog.conf" "$BOOTLOG_CONF" || die "initrd boot-log config differs from $BOOTLOG_CONF"
  # Nothing in the initrd may come from the build tree, and every dynamic program must find
  # all its libraries inside the initrd (checked with the initrd's own loader, chrooted).
  ! grep -q '^home/' <<<"$L" || die "initrd contains files from /home (build env leaked into mkinitramfs)"
  local b missing=""
  for b in usr/sbin/modprobe usr/lib/systemd/systemd-udevd usr/bin/udevadm usr/bin/kmod; do
    [ -e "$IR/$b" ] || continue
    if ! chroot "$IR" /"$b" --version >/dev/null 2>&1; then missing="$missing /$b"; fi
  done
  [ -z "$missing" ] || die "initrd programs cannot run inside the initrd:$missing"
  ok "initrd programs (modprobe, udevd, udevadm) run inside the initrd, nothing from /home"
  # Run the initrd's own logger with the initrd's own tools (its busybox dd etc.) against a scratch
  # disk, so a tool incompatibility shows up here and not as an empty log after a test boot.
  # The scratch disk is a file found through a stand-in for /sys/block, as the real one is at boot.
  local S SID=5e1f7e575e1f7e575e1f7e575e1f7e57; newtmp; S=$NEWTMP
  mkdir -p "$S/sys/t0" "$S/dev"; echo sky1-selftest > "$S/sys/t0/wwid"
  st_area() {  # $1 = offset, $2 = id in the header: a sparse disk with an area header at $1, and its conf
    rm -f "$S/dev/t0" "$S/stop"; truncate -s $(($1 + 65536)) "$S/dev/t0"
    printf 'SKY1BOOTLOG-AREA %s\n' "$2" | dd of="$S/dev/t0" bs=4096 seek=$(($1 / 4096)) conv=notrunc status=none
    printf 'DEV=/dev/t0\nDISKID=wwid:sky1-selftest\nOFFSET=%s\nSIZE=16384\nID=%s\n' "$1" "$SID" > "$S/conf"
  }
  st_run() {  # $1 = dmesg text, $2... = logger arguments
    env -i PATH="$IR/usr/bin:$IR/usr/sbin:$IR/bin:$IR/sbin" SKY1_BOOTLOG_CONF="$S/conf" SKY1_TMP="$S/tmp" \
      SKY1_BOOTLOG_STOP="$S/stop" SKY1_SYSBLOCK="$S/sys" SKY1_DEVDIR="$S/dev" SKY1_BUSYBOX="$IR/usr/lib/sky1/busybox" \
      SKY1_KMSG=/dev/null SKY1_DMESG="echo $1" "$IR/usr/bin/sh" "$IR/usr/bin/sky1-bootlog" "${@:2}"
  }
  st_area 8192 "$SID"; st_run sky1-selftest-dmesg dump
  if ! dd if="$S/dev/t0" bs=4096 skip=3 count=3 status=none | tr -d '\000' | grep >/dev/null 'sky1-selftest-dmesg'; then
    die "initrd's boot logger, run with the initrd's own tools, wrote nothing"
  fi
  [ "$(head -c 8192 "$S/dev/t0" | tr -d '\000' | wc -c)" -eq 0 ] || die "initrd's boot logger wrote outside its area"
  [ "$(dd if="$S/dev/t0" bs=4096 skip=2 count=1 status=none | tr -d '\000')" = "SKY1BOOTLOG-AREA $SID" ] \
    || die "initrd's boot logger wrote over the area's header"
  # The header check must hold with the initrd's tools too: another id at that place, and nothing is written.
  st_area 8192 00000000000000000000000000000000; cp "$S/dev/t0" "$S/before"; st_run sky1-selftest-stale dump 2>/dev/null || true
  cmp -s "$S/dev/t0" "$S/before" || die "initrd's boot logger wrote to a place that is not its area (header check failed)"
  # The writer must seek: klibc dd reads through the disk up to the area, which stalled boots
  # for minutes with the area ~900 GiB in. Check the choice, then time a write 1 TiB into a sparse file.
  local W; W=$(st_run x writer)
  case "$W" in "$IR/usr/lib/sky1/busybox dd") ;; *) die "initrd's boot logger has no seeking dd (writer: '$W'); install busybox and rebuild the initrd";; esac
  st_area $((1024 * 1024 * 1024 * 1024)) "$SID"
  if ! timeout 20 env -i PATH="$IR/usr/bin:$IR/usr/sbin:$IR/bin:$IR/sbin" SKY1_BOOTLOG_CONF="$S/conf" SKY1_TMP="$S/tmp" \
      SKY1_BOOTLOG_STOP="$S/stop" SKY1_SYSBLOCK="$S/sys" SKY1_DEVDIR="$S/dev" SKY1_BUSYBOX="$IR/usr/lib/sky1/busybox" \
      SKY1_KMSG=/dev/null SKY1_DMESG="echo sky1-selftest-far" "$IR/usr/bin/sh" "$IR/usr/bin/sky1-bootlog" dump \
    || ! tail -c 65536 "$S/dev/t0" | tr -d '\000' | grep >/dev/null 'sky1-selftest-far'; then
    die "initrd's boot logger cannot write 1 TiB into a disk within 20 s (dd does not seek)"
  fi
  ok "initrd's boot logger works with the initrd's own seeking dd (self-test, near and 1 TiB in), and only where its header is"
  # And the real thing, read-only: with the conf in the initrd and the initrd's tools, the logger finds the
  # disk by its id and the area's header on it. This is the check every boot makes before it writes.
  env -i PATH="$IR/usr/bin:$IR/usr/sbin:$IR/bin:$IR/sbin" SKY1_BOOTLOG_CONF="$IR/etc/sky1-bootlog.conf" SKY1_BOOTLOG_STOP="$S/stop2" \
    SKY1_BUSYBOX="$IR/usr/lib/sky1/busybox" SKY1_KMSG=/dev/null "$IR/usr/bin/sh" "$IR/usr/bin/sky1-bootlog" check \
    || die "initrd's boot logger does not find the boot-log area (disk id or header); run stage"
  ok "initrd's boot logger finds the disk by its id and the area's header on it"
  ( verify_links "$IR" ) || die "NIC MAC pin check failed"
  rm -rf "$S" "$T"   # (the unpacked initrd is large; a failed check leaves it to the EXIT trap)
  ok "initrd has modules for $KREL and the boot logger wired into init-top/init-bottom"
}

verify() {
  echo "== verify $KREL"
  local M=$MODROOT/lib/modules/$KREL
  [ -d "$M" ] || die "$M missing"; ok "$M exists"
  for f in modules.dep modules.builtin modules.order; do [ -s "$M/$f" ] || die "$M/$f missing/empty"; done; ok "modules.dep/builtin/order present"
  local bad; bad=$(find "$M" ! -type l \( ! -uid 0 -o -perm /022 \) -print -quit)
  [ -z "$bad" ] || die "$bad is not root's or is writable by others: a user could replace a module root loads (run stage)"
  ok "module tree is root's and only root can write it"
  modinfo ${MODROOT:+-b "$MODROOT"} -k "$KREL" panthor >/dev/null 2>&1 || die "module panthor not found for $KREL"
  local vm; vm=$(modinfo ${MODROOT:+-b "$MODROOT"} -k "$KREL" -F vermagic panthor | awk '{print $1}')
  [ "$vm" = "$KREL" ] || die "panthor vermagic '$vm' != '$KREL'"; ok "panthor module present, vermagic matches"
  local nic; nic=$(nic_driver "$KREL")
  for b in nvme ext4 pcie-sky1 phy-cix-pcie ramoops $nic netconsole; do
    grep -qE "/$b\.ko|/${b//-/_}\.ko" "$M/modules.builtin" || die "$b not built in"
  done; ok "nvme, ext4, Sky1 PCIe host+PHY, ramoops, $nic, netconsole built in"
  cmp -s "$BOOTDIR/vmlinuz" "$SRC/arch/arm64/boot/Image" || die "$BOOTDIR/vmlinuz missing or stale"; ok "kernel in $BOOTDIR matches build"
  cmp -s "$BOOTDIR/$DTB_NAME" "$SRC/arch/arm64/boot/dts/cix/$DTB_NAME" || die "DTB missing or stale"
  local D; D=$(dtc -q -I dtb -O dts "$BOOTDIR/$DTB_NAME") || die "dtc cannot read DTB"
  grep -q 'model = "Orange Pi 6";' <<<"$D" || die "DTB model is not Orange Pi 6"
  for n in 0a070000 0a0d0000; do grep -A40 "pcie@$n {" <<<"$D" | grep -m1 'status =' | grep >/dev/null disabled || die "pcie@$n not disabled in DTB"; done
  ok "DTB is the non-Plus Orange Pi 6 (unused PCIe ports disabled)"
  check_initrd "$BOOTDIR/initrd.img"
  verify_bootlog
  [ -f /lib/firmware/arm/mali/arch12.8/mali_csffw.bin ] || die "Mali CSF firmware missing"; ok "Mali CSF firmware present"
  [ -f /etc/udev/rules.d/60-sky1-npu.rules ] || [ -f /usr/lib/udev/rules.d/60-sky1-npu.rules ] || die "udev rule for /dev/aipu missing (run stage)"
  ok "udev rule: /dev/aipu (NPU) is root:render 0660"
  echo "== all checks passed"
}

# Root loads these modules, so root must own them and nobody else may write them. A prebuilt tree was unpacked
# by the user who ran setup.sh: copied as it is (cp -a) it stayed that user's, and any process of that user could
# replace a module. Symlinks are not followed, and no setuid/setgid bit survives.
own_modules() {  # $1 = installed module tree
  chown -R -h 0:0 "$1"
  chmod -R go-w,a-s "$1"
}
copy_modules() {  # $1 = module tree unpacked from a release, $2 = where to install it
  rm -rf "$2"
  cp -a --no-preserve=ownership "$1" "$2"
  own_modules "$2"
}

stage() {
  # the kernel to install is never picked by the track remembered in $WORK (kernel.conf); the package names its own
  [ "${SKY1_PKG:-0}" = 1 ] || guard_track_explicit "install.sh stage"
  need_root; need_board; load_build; check_boot_fs
  echo "== stage $KREL"
  if [ "${SKY1_PKG:-0}" = 1 ]; then
    # .deb package: dpkg owns /lib/modules/$KREL and has already unpacked it
    [ -d "/lib/modules/$KREL/kernel" ] || die "/lib/modules/$KREL missing; the package did not unpack its modules"
  elif [ -d "$SRC/modinst/lib/modules/$KREL" ]; then
    # prebuilt release (setup.sh --prebuilt): modules come ready-installed in modinst/
    copy_modules "$SRC/modinst/lib/modules/$KREL" "/lib/modules/$KREL"
  else
    make -C "$SRC" HOSTCC="$HOSTCC" CC="$CC" -s modules_install
    own_modules "/lib/modules/$KREL"
  fi
  depmod "$KREL"
  # Module trees of earlier sky1 releases stay until the new kernel has booted and passed
  # `setup.sh check`, which then runs `install.sh prune`.
  install -d "$BOOTDIR"
  # the boot files are replaced together, after the initrd is built (boot_set_commit); nothing in $BOOTDIR changes
  # before that
  boot_set_drop
  # boot logger: raw log area + private initramfs confdir
  install -d "$(dirname "$BOOTLOG_FILE")"
  "$REPO/scripts/bootlog-area.sh" setup "$BOOTLOG_FILE" "$BOOTLOG_CONF"
  # netconsole target: only the four addresses, checked and rewritten, go to /etc (and from there into the initrd)
  if [ -f "$WORK/netconsole.conf" ]; then
    trusted_file "$WORK/netconsole.conf"
    local REMOTE_IP REMOTE_MAC LOCAL_IP LOCAL_MAC
    netcon_load "$WORK/netconsole.conf"
    printf 'REMOTE_IP=%s\nREMOTE_MAC=%s\nLOCAL_IP=%s\nLOCAL_MAC=%s\n' "$REMOTE_IP" "$REMOTE_MAC" "$LOCAL_IP" "$LOCAL_MAC" > "$NETCON_CONF.new"
    chmod 640 "$NETCON_CONF.new"; chgrp adm "$NETCON_CONF.new" 2>/dev/null || chmod 600 "$NETCON_CONF.new"
    mv -f "$NETCON_CONF.new" "$NETCON_CONF"
  fi
  if [ "$(nic_driver "$KREL")" = r8169 ]; then
    rm -f "$LINK_PREFIX"*.link; ok "r8169 kernel: no NIC MAC pins needed"
  else
    write_links
  fi
  install -m755 "$REPO/initramfs/sky1-bootlog" /usr/sbin/sky1-bootlog
  rm -rf "$CONFDIR"; install -d "$(dirname "$CONFDIR")"
  cp -a /etc/initramfs-tools "$CONFDIR"
  install -D -m755 "$REPO/initramfs/hook-sky1-bootlog" "$CONFDIR/hooks/sky1-bootlog"
  install -D -m755 "$REPO/initramfs/init-top-sky1-bootlog" "$CONFDIR/scripts/init-top/sky1-bootlog"
  install -D -m755 "$REPO/initramfs/init-bottom-sky1-bootlog" "$CONFDIR/scripts/init-bottom/sky1-bootlog"
  # NVMe probe retry while the initramfs waits for the root disk (initramfs/sky1-nvme-retry)
  install -m755 "$REPO/initramfs/sky1-nvme-retry" /usr/sbin/sky1-nvme-retry
  install -D -m755 "$REPO/initramfs/local-block-sky1-nvme-retry" "$CONFDIR/scripts/local-block/sky1-nvme-retry"
  install -D -m755 "$REPO/initramfs/local-top-sky1-nvme-retry" "$CONFDIR/scripts/local-top/sky1-nvme-retry"
  # Clean environment: env.sh exports LD_LIBRARY_PATH=<toolchain>/rtlib, and copy_exec follows
  # it, which put libcrypto.so.3 under /home/.../tc/rtlib in the initrd (modprobe and udevd
  # then fail at boot). mkinitramfs must resolve libraries exactly as the booted system will.
  # The initramfs hook (initramfs/hook-sky1-bootlog) only adds the boot logger and the NVMe retry to an initrd for
  # the kernel that $BOOTDIR names, so name the new kernel first, as part of the boot set (renamed with the rest).
  echo "$KREL" > "$BOOTDIR/kernel.release.new" || { boot_set_drop; die "cannot write $BOOTDIR/kernel.release.new; $BOOTDIR left as it was"; }
  echo "  building the initramfs for $KREL (mkinitramfs)"
  env -u LD_LIBRARY_PATH -u CC -u HOSTCC PATH=/usr/sbin:/usr/bin:/sbin:/bin \
    mkinitramfs -d "$CONFDIR" -o "$BOOTDIR/initrd.img.new" "$KREL" 2> >(grep -v 'Kernel configuration /boot/config-' >&2) \
    || { boot_set_drop; die "mkinitramfs failed; $BOOTDIR left as it was (kernel and initrd)"; }
  [ -s "$BOOTDIR/initrd.img.new" ] || { boot_set_drop; die "mkinitramfs wrote an empty initrd; $BOOTDIR left as it was (kernel and initrd)"; }
  # The new initrd's checks run now, in a subshell with errexit (die there ends only the subshell), so that a failed
  # one drops the new set and leaves the old kernel and initrd in place.
  echo "  checking the new initrd before it replaces the old one"
  local rc; set +e
  ( set -e; trap 'rm -rf "${TMPS[@]}"' EXIT; check_initrd "$BOOTDIR/initrd.img.new" ); rc=$?
  set -e
  [ "$rc" = 0 ] || { boot_set_drop; die "the new initrd failed its checks (above); $BOOTDIR left as it was (kernel and initrd)"; }
  boot_set_add "$SRC/arch/arm64/boot/Image" vmlinuz
  boot_set_add "$SRC/arch/arm64/boot/dts/cix/$DTB_NAME" "$DTB_NAME"
  boot_set_add "$SRC/.config" config
  boot_set_commit
  flush_fs "$BOOTDIR/vmlinuz"   # the renames, where GRUB reads them (again at the end, with everything else)
  ok "$BOOTDIR: kernel, initrd, DTB, config and kernel.release of $KREL replaced together"
  install -m755 "$REPO/scripts/boot-report.sh" /usr/local/sbin/sky1-boot-report
  install -m755 "$REPO/scripts/grubenv.sh" /usr/local/sbin/sky1-grubenv
  install -m644 "$REPO/systemd/sky1-boot-report.service" "$REPO/systemd/sky1-boot-confirm.service" /etc/systemd/system/
  # netconsole to the log host, as a runtime target once the network is up (the command-line target starts before
  # the NIC exists): only with $NETCON_CONF (scripts/netcon.sh)
  install -m755 "$REPO/scripts/netcon.sh" /usr/local/sbin/sky1-netcon
  install -m644 "$REPO/systemd/sky1-netcon.service" /etc/systemd/system/
  # Armbian's fake-hwclock would set the clock back to its last-shutdown time after the RTC driver set it
  # (systemd/fake-hwclock-load-forward-only.conf). This repo's own drop-in file; Armbian's files stay as they are.
  if [ -f /lib/systemd/system/fake-hwclock-load.service ] || [ -f /usr/lib/systemd/system/fake-hwclock-load.service ]; then
    install -D -m644 "$REPO/systemd/fake-hwclock-load-forward-only.conf"       /etc/systemd/system/fake-hwclock-load.service.d/orangepi6-forward-only.conf
    ok "fake-hwclock only moves the clock forward (the RTC sets it at boot)"
  fi
  systemctl daemon-reload; systemctl enable -q sky1-boot-report.service sky1-boot-confirm.service
  write_net_dropins
  if [ -f "$NETCON_CONF" ]; then systemctl enable -q sky1-netcon.service; ok "netconsole service enabled (log host from $NETCON_CONF)"
  else systemctl disable -q sky1-netcon.service 2>/dev/null || true; fi
  # /dev/aipu (the NPU) for the render group; the kernel packages ship the rule themselves (udev/60-sky1-npu.rules)
  [ "${SKY1_PKG:-0}" = 1 ] || install -D -m644 "$REPO/udev/60-sky1-npu.rules" /etc/udev/rules.d/60-sky1-npu.rules
  udevadm control --reload 2>/dev/null || true
  [ ! -e /dev/aipu ] || udevadm trigger --name-match=aipu 2>/dev/null || true
  sync   # modules, /boot/sky1 and the initrd must be on disk before anyone reboots
  flush_fs "$BOOTDIR/vmlinuz"   # and where GRUB reads them
  verify
}

# hardening_mode: HARDENING from the environment, else the HARDENING= line of $HARDENING_CONF (read, never sourced),
# else on. Anything but on or speed stops the script. No file (the normal case) or an unreadable one means on: the
# script runs with errexit and pipefail, so a failing sed on a missing file must never reach the assignment (it did,
# 2026-12-04: `install.sh arm` stopped silently on every board without the file).
hardening_mode() {
  local m=${HARDENING:-}
  if [ -z "$m" ] && [ -r "$HARDENING_CONF" ]; then
    m=$(sed -n 's/^[[:space:]]*HARDENING=[[:space:]]*"\{0,1\}\([a-z]*\)"\{0,1\}[[:space:]]*$/\1/p' "$HARDENING_CONF" 2>/dev/null | tail -1) || m=
  fi
  case ${m:-on} in on|speed) echo "${m:-on}" ;; *) die "HARDENING must be on or speed, not '$m' ($HARDENING_CONF)" ;; esac
}

cmdline() {  # $1 = mode (dt|acpi), $2 = root uuid
  local mode=$1 uuid=$2 c panic=10 early=""
  # SCREEN=1 (someone at the monitor): print from the very first instruction on the EFI
  # framebuffer and stop on a panic instead of rebooting, so the message stays on screen.
  if [ "${SCREEN:-0}" = 1 ]; then panic=0; early=" earlycon=efifb keep_bootcon"; fi
  # SERIAL=1 (debug UART logged): earlycon straight on UART2 (SBSA/PL011 at 0x040d0000, the
  # board's DEBUG header; the firmware has no SPCR table, so a bare "earlycon" prints nothing in
  # ACPI mode). efi=debug makes the EFI stub report each step. Stop on panic, keep the text.
  if [ "${SERIAL:-0}" = 1 ]; then panic=0; early=" earlycon=pl011,mmio32,0x040d0000 keep_bootcon efi=debug"; fi
  # One-shot test boots without SERIAL/SCREEN get the debug-UART early console too, kept (keep_bootcon) after the real
  # consoles register: without it the early console is dropped the moment tty1 registers, and the serial log of a
  # boot that hangs later is empty (2026-12-03, silent from 0.02 s). scripts/preflight-boot.sh requires both.
  [ -n "$early" ] || early=" earlycon=pl011,mmio32,0x040d0000 keep_bootcon"
  local tag=$mode dbg=" ignore_loglevel printk.devkmsg=on"
  # DEFAULT=1: the everyday boot entry. Normal log level, panic reboots (so GRUB's fallback can
  # act), early console on the debug UART, sky1test=default (boot-report confirms, never reboots).
  if [ "${DEFAULT:-0}" = 1 ]; then panic=10; early=" earlycon=pl011,mmio32,0x040d0000"; tag=default; dbg=""; fi
  # rootdelay=180: initramfs-tools waits up to 180 s (default 30) for the root disk, so a failed NVMe probe at about
  # 86 s still gets its retry (initramfs/sky1-nvme-retry). Only a boot whose root disk never comes falls back later.
  c="root=UUID=$uuid ro rootwait rootdelay=180 panic=$panic sky1test=$tag$dbg clk_ignore_unused efi=noruntime$early"
  # No netconsole= here: on these kernels it starts before the NIC exists and gives up, and it would put the log
  # host's and the board's addresses into grub.cfg and /proc/cmdline. sky1-netcon.service sets the target up instead.
  # Hardening switches (docs/HARDENING.md). on: page_alloc.shuffle=1 turns on the page allocator shuffling the
  # hardening options build in (a kernel without CONFIG_SHUFFLE_PAGE_ALLOCATOR ignores it). speed: the three options
  # that cost speed are switched off at boot, for whoever wants it back: zeroing on allocation, the user-copy checks
  # and shuffling. The rest (slab free-list checks, Yama, no TIOCSTI) cannot be switched off and cost under 1%.
  # A bad HARDENING ends only the $(...) that runs cmdline, with its message already out. write_snippet and
  # write_default_snippet take the command line before they write anything and stop when it fails, and arm and
  # default check HARDENING before that, so no entry is written without the switch.
  local hm; hm=$(hardening_mode) || exit 1
  case "$hm" in
    on)    c="$c page_alloc.shuffle=1" ;;
    speed) c="$c init_on_alloc=0 hardened_usercopy=off page_alloc.shuffle=0" ;;
  esac
  # EXTRA_CMDLINE: extra parameters for a one-shot debug boot (e.g. initcall_debug). Not used
  # by the default entry.
  if [ -n "${EXTRA_CMDLINE:-}" ] && [ "${DEFAULT:-0}" != 1 ]; then c="$c $EXTRA_CMDLINE"; fi
  case "$mode" in
    dt)   c="$c acpi=off console=ttyAMA2,115200" ;;   # (early is never empty here: an earlycon= is always set above)
    acpi) c="$c acpi=force" ;;
    *) die "mode must be dt or acpi" ;;
  esac
  # The last console= becomes /dev/console (the primary console), which gets the initramfs and init messages.
  # One-time test boots put the debug UART (ttyAMA2) last, so everything reaches the serial log; the screen still
  # shows the kernel messages. The everyday default entry keeps tty1 as /dev/console and also logs to the UART.
  if [ "${DEFAULT:-0}" = 1 ]; then echo "$c console=ttyAMA2,115200 console=tty1"
  else echo "$c console=tty1 console=ttyAMA2,115200"; fi
}

# ---- Sky1 as the default boot, with automatic fallback to Armbian ----
# GRUB sets sky1_pending=1 when it boots the default entry; sky1-boot-confirm clears it once
# userspace is up (in place and flushed past the ext4 journal: scripts/grubenv.sh says why). If GRUB finds it still set, that boot never came up (hang, panic, power
# loss): it boots Armbian instead and sets sky1_failed=1, which keeps Armbian the default
# until "install.sh default" is run again. One-shot test boots (grub-reboot) are untouched.
DEFAULT_SNIPPET=/etc/grub.d/44_sky1_default
DEFAULT_ENTRY="Sky1 (acpi)"
write_default_snippet() {  # $1 = output file
  local uuid cl; uuid=$(findmnt -no UUID /); [ -n "$uuid" ] || die "no root UUID"
  cl=$(DEFAULT=1 SERIAL=0 SCREEN=0 cmdline acpi "$uuid") || exit 1   # (its message is already out)
  # A kernel or initrd GRUB cannot load (missing, unreadable filesystem) is a failed boot too, and one the
  # pending mark alone would never catch: the entry would end without booting and GRUB would wait at its menu
  # for a key, for ever on a headless board. So the entry checks `linux` and `initrd`; if either fails it records
  # the failure the same way the top of the file does for a boot that never came up (sky1_failed=1) and loads
  # the menu again, where sky1_failed=1 now leaves the default at entry 0, Armbian. `fallback=0` is GRUB's own
  # net under that: if the entry still ends without booting, GRUB tries entry 0.
  cat > "$1" <<GRUB
#!/bin/sh
cat <<'MENU'
if [ "\${boot_once}" != "true" ]; then
  if [ "\${sky1_pending}" = "1" ]; then
    set sky1_failed=1
    set sky1_pending=0
    save_env sky1_failed sky1_pending
  fi
  if [ "\${sky1_failed}" != "1" ]; then
    set default="$DEFAULT_ENTRY"
    set fallback=0
  fi
fi
menuentry "$DEFAULT_ENTRY" {
    set sky1_pending=1
    save_env sky1_pending
    search --no-floppy --fs-uuid --set=root $uuid
    set sky1_loaded=0
    if linux $BOOTDIR/vmlinuz $cl; then
      if initrd $BOOTDIR/initrd.img; then set sky1_loaded=1; fi
    fi
    if [ "\${sky1_loaded}" != "1" ]; then
      set sky1_failed=1
      set sky1_pending=0
      save_env sky1_failed sky1_pending
      echo "Sky1: kernel or initrd could not be loaded; booting Armbian (entry 0)"
      configfile \${prefix}/grub.cfg
    fi
}
MENU
GRUB
  chmod 755 "$1"
}

# snippet_back <snippet> <copy> <had>: after a failed run, put back the snippet that was there (had=1, copied to <copy>
# before it was rewritten), or remove the new one (had=0).
snippet_back() { if [ "$3" = 1 ]; then cp -p "$2" "$1"; else rm -f "$1"; fi; }

check_default_cfg() {  # $1 = grub.cfg
  local cfg=$1 first
  grub-script-check "$cfg" || die "grub-script-check failed on $cfg"
  first=$(grep -m1 -E '^[[:space:]]*(menuentry|submenu) ' "$cfg")
  grep -q 'Armbian' <<<"$first" || die "entry 0 (the fallback) is not Armbian: $first"
  [ "$(grep -c "menuentry \"$DEFAULT_ENTRY\"" "$cfg")" -eq 1 ] || die "default entry missing or duplicated"
  grep -q "set default=\"$DEFAULT_ENTRY\"" "$cfg" || die "default selection missing"
  grep -q 'set sky1_failed=1' "$cfg" || die "fallback logic missing"
  grep -A4 "menuentry \"$DEFAULT_ENTRY\"" "$cfg" | grep >/dev/null 'save_env sky1_pending' || die "entry does not set sky1_pending"
  grep -A8 "menuentry \"$DEFAULT_ENTRY\"" "$cfg" | grep >/dev/null 'sky1test=default' || die "entry lacks sky1test=default"
  grep -A8 "menuentry \"$DEFAULT_ENTRY\"" "$cfg" | grep >/dev/null 'panic=10' || die "entry would not reboot on panic"
  grep -A16 "menuentry \"$DEFAULT_ENTRY\"" "$cfg" | grep >/dev/null "if linux $BOOTDIR/vmlinuz " || die "entry does not check that the kernel loads"
  grep -A16 "menuentry \"$DEFAULT_ENTRY\"" "$cfg" | grep >/dev/null 'configfile ' || die "entry has no way to Armbian when the kernel cannot be loaded"
  grep -q 'set fallback=0' "$cfg" || die "GRUB fallback entry not set"
  local which="generated grub.cfg"; [ "$cfg" = /boot/grub/grub.cfg ] && which="installed /boot/grub/grub.cfg"
  ok "$which: '$DEFAULT_ENTRY' is the default, Armbian is entry 0 and the fallback, syntax OK"
}

make_default() {
  guard_no_test_kernel "install.sh default"
  need_root; need_board; load_build; check_boot_fs
  local hm; hm=$(hardening_mode) || exit 1; ok "hardening: $hm ($HARDENING_CONF, docs/HARDENING.md)"
  # the package postinst runs stage (which ends with verify) right before this; don't run every check twice
  [ "${SKY1_VERIFIED:-0}" = 1 ] || verify
  systemctl is-enabled -q sky1-boot-confirm.service || die "sky1-boot-confirm.service not enabled (it confirms boots); run stage"
  grep -q 'sky1_pending=0' /usr/local/sbin/sky1-grubenv || die "installed sky1-grubenv cannot confirm boots; run stage"
  # A failed run leaves the snippet as it found it: grub.cfg is not replaced then, and a re-run that deleted a working
  # snippet made the next update-grub (an Armbian kernel update) drop the Sky1 default without a word.
  local tmpcfg saved had=0; tmpcfg=$(mktemp); newtmp; saved=$NEWTMP/44_sky1_default
  if [ -f "$DEFAULT_SNIPPET" ]; then cp -p "$DEFAULT_SNIPPET" "$saved"; had=1; fi
  write_default_snippet "$DEFAULT_SNIPPET"
  gen_cfg "$tmpcfg" || { snippet_back "$DEFAULT_SNIPPET" "$saved" "$had"; rm -f "$tmpcfg"; die "grub-mkconfig failed; GRUB left as it was"; }
  ( check_default_cfg "$tmpcfg" ) || { snippet_back "$DEFAULT_SNIPPET" "$saved" "$had"; rm -f "$tmpcfg"; die "generated grub.cfg rejected; nothing installed, GRUB left as it was"; }
  put 644 "$tmpcfg" /boot/grub/grub.cfg; rm -f "$tmpcfg"; flush_fs /boot/grub/grub.cfg
  check_default_cfg /boot/grub/grub.cfg
  genv unset sky1_failed sky1_pending
  ! grub-editenv list | grep >/dev/null -E '^sky1_(failed|pending)=' || die "fallback state not cleared"
  # the test entry's markers (sky1_picked/sky1_stage) describe the test boot that led here; once that kernel is the
  # default they are stale, and `bootlog` would show them after every later default boot. Print them, then clear them.
  local m; m=$(grub-editenv list | grep -E '^sky1_(picked|stage)=' | tr '\n' ' ' || true)
  if [ -n "$m" ]; then
    echo "   test-entry markers from the last test boot: $m(cleared)"
    genv unset sky1_picked sky1_stage
  fi
  ok "sky1 is the default boot; Armbian takes over automatically if a sky1 boot never comes up"
}

# regen_cfg: grub.cfg from the snippets as they are now, checked, then renamed into place. A failure is reported
# (update-grub's errors used to be thrown away, and set -e ended the script without a word) and leaves grub.cfg alone.
regen_cfg() {
  local tmpcfg; tmpcfg=$(mktemp)
  gen_cfg "$tmpcfg" || { rm -f "$tmpcfg"; die "grub-mkconfig failed; /boot/grub/grub.cfg left as it was"; }
  grub-script-check "$tmpcfg" || { rm -f "$tmpcfg"; die "grub-script-check failed on the generated grub.cfg; /boot/grub/grub.cfg left as it was"; }
  put 644 "$tmpcfg" /boot/grub/grub.cfg; rm -f "$tmpcfg"; flush_fs /boot/grub/grub.cfg
}

unmake_default() {
  need_root
  rm -f "$DEFAULT_SNIPPET"
  regen_cfg
  ! grep -q "$DEFAULT_ENTRY" /boot/grub/grub.cfg || die "default entry still in grub.cfg"
  genv unset sky1_failed sky1_pending
  ok "Armbian is the default again"
}

write_snippet() {  # $1 = output file, $2 = mode
  local uuid entry cl dtline=""
  uuid=$(findmnt -no UUID /); [ -n "$uuid" ] || die "no root UUID"
  cl=$(cmdline "$2" "$uuid") || exit 1   # (its message is already out)
  entry="$ENTRY_PREFIX ($2)"
  # sky1_stage records the last GRUB step reached, so a failure that falls back to Armbian
  # (hidden menu, timeout 0) still says where it failed. "boot_returned" = kernel was started
  # but its EFI stub returned to GRUB, or nothing could be loaded. The entry then loads the menu again
  # (next_entry is already cleared, so that boots the default) instead of leaving GRUB waiting at its menu.
  [ "$2" = dt ] && dtline="    if devicetree $BOOTDIR/$DTB_NAME; then set sky1_stage=dtb_ok; else set sky1_stage=dtb_failed; fi
    save_env sky1_stage"
  cat > "$1" <<GRUB
#!/bin/sh
cat <<'MENU'
menuentry "$entry" {
    set sky1_picked="$entry"
    set sky1_stage=picked
    save_env sky1_picked sky1_stage
    if search --no-floppy --fs-uuid --set=root $uuid; then set sky1_stage=search_ok; else set sky1_stage=search_failed; fi
    save_env sky1_stage
    if linux $BOOTDIR/vmlinuz $cl; then set sky1_stage=linux_ok; else set sky1_stage=linux_failed; fi
    save_env sky1_stage
    if initrd $BOOTDIR/initrd.img; then set sky1_stage=initrd_ok; else set sky1_stage=initrd_failed; fi
    save_env sky1_stage
$dtline
    boot
    set sky1_stage=boot_returned
    save_env sky1_stage
    echo "Sky1 test entry could not boot; back to the default entry"
    configfile \${prefix}/grub.cfg
}
MENU
GRUB
  chmod 755 "$1"
}

check_grub_cfg() {  # $1 = grub.cfg to check, $2 = mode
  local cfg=$1 entry="$ENTRY_PREFIX ($2)" first
  grub-script-check "$cfg" || die "grub-script-check failed on $cfg"
  first=$(grep -m1 -E '^[[:space:]]*(menuentry|submenu) ' "$cfg")
  grep -q 'Armbian' <<<"$first" || die "first entry is not Armbian: $first"
  ! grep -q "$ENTRY_PREFIX" <<<"$first" || die "test entry is the first (default) entry"
  [ "$(grep -c "menuentry \"$entry\"" "$cfg")" -eq 1 ] || die "test entry missing or duplicated"
  [ "$(grep -c "menuentry \"$ENTRY_PREFIX" "$cfg")" -eq 1 ] || die "more than one test entry"
  grep -qE '^GRUB_DEFAULT=0$' /etc/default/grub || die "GRUB_DEFAULT is not 0"
  grep -q 'next_entry' "$cfg" || die "grub.cfg lacks next_entry (no one-shot support)"
  grep -A3 "menuentry \"$entry\"" "$cfg" | grep >/dev/null 'save_env sky1_picked' || die "test entry lacks the sky1_picked marker"
  # the hardening options' page shuffling is only active with this parameter (docs/HARDENING.md)
  grep -A20 "menuentry \"$entry\"" "$cfg" | grep >/dev/null 'page_alloc.shuffle=' || die "test entry lacks its page_alloc.shuffle= switch"
  ! grep -E "^menuentry 'Armbian.*sky1" "$cfg" >/dev/null || die "10_linux generated Armbian entries for the sky1 kernel"
  if [ "$2" = dt ]; then
    grep -A20 "menuentry \"$entry\"" "$cfg" | grep >/dev/null "devicetree $BOOTDIR/$DTB_NAME" || die "dt entry lacks devicetree line"
    grep -A20 "menuentry \"$entry\"" "$cfg" | grep >/dev/null 'acpi=off' || die "dt entry lacks acpi=off"
  fi
  ok "grub.cfg: Armbian is entry 0, one test entry ($2), syntax OK"
}

check_disarmed() {  # $1 = grub.cfg
  local first
  grub-script-check "$1" || die "grub-script-check failed on $1"
  ! grep -q "$ENTRY_PREFIX" "$1" || die "test entry still in $1"
  ! grep -q "$KV-sky1" "$1" || die "sky1 kernel still referenced in $1"
  ! grep -q "/boot/sky1-test/" "$1" || die "the test kernel (/boot/sky1-test) is still referenced in $1"
  first=$(grep -m1 -E '^[[:space:]]*(menuentry|submenu) ' "$1")
  case "$(uname -r)" in
    *-sky1*)  # run from a sky1 kernel (a package removal): entry 0 cannot be the running kernel, it must be Armbian's
      grep -q "Armbian GNU/Linux" <<<"$first" && ! grep -q -- "-sky1" <<<"$first" || die "first entry is not an Armbian kernel: $first"
      ok "grub.cfg: only Armbian entries" ;;
    *)
      grep -q "Armbian GNU/Linux, with Linux $(uname -r)'" <<<"$first" || die "first entry is not the running Armbian kernel: $first"
      ok "grub.cfg: only Armbian entries, running kernel is entry 0" ;;
  esac
}

arm() {  # $1 = mode
  local mode=${1:?usage: arm dt|acpi}
  [ "$mode" = dt ] || [ "$mode" = acpi ] || die "mode must be dt or acpi"
  # the boot checklist at the end needs the operator's word on the serial capture; ask before anything is changed.
  # sudo drops variables set before it, so they go after it: sudo SERIAL_CAPTURE=on scripts/install.sh arm acpi
  case "${SERIAL_CAPTURE:-}" in on|none) ;; *)
    die "SERIAL_CAPTURE is not set (sudo drops it when it is set before sudo). Run: sudo SERIAL_CAPTURE=on $0 arm $mode
       (on: the serial capture of the debug UART is running; none: no serial adapter). Nothing was changed" ;;
  esac
  need_root; load_build; check_boot_fs; verify
  hardening_mode >/dev/null   # a bad HARDENING stops here, not half-way through writing the entry
  local tmpcfg; tmpcfg=$(mktemp)
  write_snippet "$GRUB_SNIPPET" "$mode"
  gen_cfg "$tmpcfg" || { rm -f "$GRUB_SNIPPET" "$tmpcfg"; die "grub-mkconfig failed"; }
  ( check_grub_cfg "$tmpcfg" "$mode" ) || { rm -f "$GRUB_SNIPPET" "$tmpcfg"; die "generated grub.cfg rejected; nothing installed"; }
  put 644 "$tmpcfg" /boot/grub/grub.cfg; rm -f "$tmpcfg"; flush_fs /boot/grub/grub.cfg
  check_grub_cfg /boot/grub/grub.cfg "$mode"
  genv unset sky1_picked sky1_stage
  genv set "next_entry=$ENTRY_PREFIX ($mode)"   # what grub-reboot does, but in place and flushed
  local E; E=$(grub-editenv list)
  grep -qx "next_entry=$ENTRY_PREFIX ($mode)" <<<"$E" || die "next_entry not set"
  ! grep -qE '^sky1_(picked|stage)=' <<<"$E" || die "sky1_picked/sky1_stage markers not cleared"
  grep -A20 "menuentry \"$ENTRY_PREFIX ($mode)\"" /boot/grub/grub.cfg | sed 's/^/    /'
  ok "armed for ONE boot; afterwards GRUB boots its default: $(default_boot_name)"
  # the pre-boot checklist (docs/BOOT-PREFLIGHT.md) on the armed entry; a boot it refuses is not left armed
  if ! SERIAL_CAPTURE=$SERIAL_CAPTURE NETCONSOLE=${NETCONSOLE:-} bash "$REPO/scripts/preflight-boot.sh" --entry "$ENTRY_PREFIX ($mode)"; then
    genv unset next_entry
    die "boot preflight failed (above): disarmed again, the next boot is the default. Fix the failures and arm again"
  fi
  echo "  reboot with: sudo SERIAL_CAPTURE=$SERIAL_CAPTURE $REPO/scripts/preflight-boot.sh --reboot"
}

# unstage-test: remove a staged test kernel (/boot/sky1-test and its /lib/modules/<KV>-sky1t), once it is not running.
# A test entry still in GRUB is removed first (with a plain disarm forgotten or failed, the board found it left there):
# its snippet, a one-time boot armed for it, and grub.cfg regenerated; the files go only once nothing boots them.
unstage_test() {
  need_root
  local cur cfg=${SKY1_GRUB_CFG:-/boot/grub/grub.cfg}; cur=$(uname -r)
  case "$cur" in *-sky1t) die "running the test kernel $cur: boot the release kernel first" ;; esac
  if grep -q "/boot/sky1-test/" "$cfg" 2>/dev/null; then
    echo "   a GRUB entry boots /boot/sky1-test: removing the test entry first"
    if grep -qs "/boot/sky1-test/" "$GRUB_SNIPPET"; then rm -f "$GRUB_SNIPPET"; fi
    case "$(grub-editenv list 2>/dev/null | sed -n 's/^next_entry=//p')" in "$ENTRY_PREFIX"*) genv unset next_entry ;; esac
    regen_cfg
    ! grep -q "/boot/sky1-test/" "$cfg" || die "$cfg still boots /boot/sky1-test after the test entry was removed
       (grep -n sky1-test $cfg shows where it comes from). Nothing was removed"
    ok "test entry removed from GRUB; the next boot is the GRUB default: $(default_boot_name)"
  fi
  rm -rf /boot/sky1-test "$MODROOT"/lib/modules/*-sky1t
  ok "test kernel removed (/boot/sky1-test, /lib/modules/*-sky1t); the release kernel in /boot/sky1 is untouched"
}

# pkg_owner <release>: the package that owns /lib/modules/<release> (dpkg lists a usrmerged package's files under
# /usr/lib/modules), or nothing
pkg_owner() {
  local p o
  command -v dpkg-query >/dev/null || return 0
  for p in "/lib/modules/$1" "/usr/lib/modules/$1"; do
    o=$(dpkg-query -S "$p" 2>/dev/null | head -1) || true
    [ -z "$o" ] || { echo "${o%%:*}"; return 0; }
  done
}

prune() {  # remove module trees of sky1 releases other than the one running now
  need_root
  local cur old n=0 pkg; cur=$(uname -r)
  case "$cur" in *-sky1) ;; *) die "running $cur: prune only from a sky1 kernel that has passed setup.sh check";; esac
  [ "$(cat "$BOOTDIR/kernel.release" 2>/dev/null)" = "$cur" ] || die "$BOOTDIR holds a different kernel than the running $cur"
  for old in "$MODROOT"/lib/modules/*-sky1 "$MODROOT"/lib/modules/*-sky1+; do
    [ -d "$old" ] && [ "${old##*/}" != "$cur" ] || continue
    # a kernel package's tree is dpkg's: removing it here would leave the package with files that are gone
    pkg=$(pkg_owner "${old##*/}")
    if [ -n "$pkg" ]; then echo "  kept: ${old##*/} belongs to the package $pkg (sudo apt remove $pkg removes it)"; continue; fi
    rm -rf "$old"; ok "removed old modules ${old##*/}"; n=$((n+1))
  done
  [ "$n" -gt 0 ] || ok "no old sky1 modules"
}

disarm() {
  need_root
  rm -f "$GRUB_SNIPPET" /etc/grub.d/06_sky1
  # leftovers of the first (broken) install, which made 10_linux add sky1 entries
  rm -f /boot/vmlinuz-6.18.14-sky1 /boot/initrd.img-6.18.14-sky1 /boot/config-6.18.14-sky1 /boot/sky1-orangepi-6.dtb
  rm -rf "/lib/modules/6.18.14-sky1+"
  regen_cfg
  genv unset next_entry   # before the check: a grub.cfg the check dislikes must not leave a one-time boot armed
  check_disarmed /boot/grub/grub.cfg
  local E; E=$(grub-editenv list)
  ! grep -q '^next_entry=.' <<<"$E" || die "next_entry still set"
  ok "disarmed; the next boot is the GRUB default: $(default_boot_name)"
}

# default_boot_name: what GRUB boots when no one-time entry is armed: this repository's "Sky1 (acpi)" when its default
# snippet is installed and the last default boot did not fail (sky1_failed), Armbian (entry 0) otherwise.
default_boot_name() {
  if [ -f "$DEFAULT_SNIPPET" ] && grep -q "menuentry \"$DEFAULT_ENTRY\"" "${SKY1_GRUB_CFG:-/boot/grub/grub.cfg}" 2>/dev/null \
     && ! grub-editenv list 2>/dev/null | grep >/dev/null -x 'sky1_failed=1'; then
    echo "'$DEFAULT_ENTRY' (falls back to Armbian if it never comes up)"
  else
    echo "Armbian (entry 0)"
  fi
}

[[ "${BASH_SOURCE[0]}" == "$0" ]] || return 0   # allow sourcing for tests
case "${1:-}" in
  stage) stage ;;
  verify) load_build; verify ;;
  arm) arm "${2:-}" ;;
  disarm) disarm ;;
  default) make_default ;;
  undefault) unmake_default ;;
  prune) prune ;;
  unstage-test) unstage_test ;;
  bootlog)
    echo "== GRUB markers: $(grub-editenv list | grep -E '^sky1_(picked|stage|pending|failed)=' | tr '\n' ' ' || true)"
    grub-editenv list | grep >/dev/null '^sky1_picked=' || echo "   (none: GRUB has not booted the test entry since arming)"
    "$REPO/scripts/bootlog-area.sh" read "$BOOTLOG_CONF" ;;
  *) echo "usage: $0 stage|verify|arm dt|arm acpi|disarm|default|undefault|prune|unstage-test|bootlog"; exit 2 ;;
esac
