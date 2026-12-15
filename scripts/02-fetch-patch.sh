#!/bin/bash
# Fetch kernel.org $KV (kernel.conf), verify its signature against the pinned key (KERNEL_SIGNING_KEY), apply the Sky1 patches for this track,
# add the Orange Pi 6 (non-Plus) device tree, and configure.
set -euo pipefail
REPO=$(cd "$(dirname "$0")/.." && pwd)
WORK=${WORK:-$HOME/sky1-build}
# shellcheck disable=SC1091
. "$REPO/kernel.conf"; . "$REPO/scripts/lib-patch.sh"; . "$REPO/scripts/lib-guard.sh"; KM=${KV%%.*}
guard_track_explicit "making the kernel source"
echo "== kernel track $KERNEL_TRACK: Linux $KV into $WORK/linux-$KV"
cd "$WORK"
[[ "$SKY1_COMMIT" =~ ^[0-9a-f]{40}$ ]] || guard_die "kernel.conf: SKY1_COMMIT must be a full 40-hex commit, not '$SKY1_COMMIT'"
[ -d linux-sky1 ] || git clone https://github.com/Sky1-Linux/linux-sky1.git
# A clone made for an earlier SKY1_COMMIT lacks a newer one ("reference is not a tree"): fetch only then.
if ! git -C linux-sky1 cat-file -e "$SKY1_COMMIT^{commit}" 2>/dev/null; then
  echo "== linux-sky1: ${SKY1_COMMIT:0:12} is not in $WORK/linux-sky1 yet; fetching"
  git -C linux-sky1 fetch origin || guard_die "cannot fetch $WORK/linux-sky1 (network?)"
  git -C linux-sky1 cat-file -e "$SKY1_COMMIT^{commit}" 2>/dev/null \
    || git -C linux-sky1 fetch origin "$SKY1_COMMIT" \
    || guard_die "linux-sky1 has no commit $SKY1_COMMIT (kernel.conf SKY1_COMMIT), not even after a fetch"
fi
git -C linux-sky1 checkout -q "$SKY1_COMMIT"
# a checkout with local edits would carry them into the patch series
[ -z "$(git -C linux-sky1 status --porcelain)" ] || guard_die "$WORK/linux-sky1 has local changes (git -C $WORK/linux-sky1 status)"
[ "$(git -C linux-sky1 rev-parse HEAD)" = "$SKY1_COMMIT" ] || guard_die "linux-sky1 is at $(git -C linux-sky1 rev-parse HEAD), not $SKY1_COMMIT"
if [ -n "${KERNEL_RC_TAG:-}" ]; then
  # Release candidate (exploratory tracks only): no signed tarball exists, so take the tree from Linus Torvalds' git
  # repository at the tag and accept it only if the tag has a valid signature by exactly KERNEL_RC_SIGNING_KEY. The
  # clone is kept between runs; the source tree is exported from it, so it has no .git (kernelrelease stays $KV-sky1).
  export GNUPGHOME=$WORK/gnupg; mkdir -p "$GNUPGHOME"; chmod 700 "$GNUPGHOME"
  gpg -q --auto-key-locate wkd --locate-keys torvalds@kernel.org >/dev/null
  RC_GIT=linux-$KV.git
  [ -d "$RC_GIT" ] || git clone -q --bare --depth 1 --branch "$KERNEL_RC_TAG" \
    https://git.kernel.org/pub/scm/linux/kernel/git/torvalds/linux.git "$RC_GIT"
  [ "$(git -C "$RC_GIT" cat-file -t "$KERNEL_RC_TAG")" = tag ] || guard_die "$WORK/$RC_GIT: $KERNEL_RC_TAG is not a signed (annotated) tag"
  SIG=$(LC_ALL=C git -C "$RC_GIT" verify-tag --raw "$KERNEL_RC_TAG" 2>&1) || true
  guard_check_sig "$SIG" "$KERNEL_RC_SIGNING_KEY" || { echo "$SIG" >&2; guard_die "$KERNEL_RC_TAG: BAD SIGNATURE (no valid signature by $KERNEL_RC_SIGNING_KEY).
       To fetch it afresh: rm -rf $WORK/$RC_GIT"; }
  rm -rf linux-$KV && git -C "$RC_GIT" archive --prefix="linux-$KV/" "$KERNEL_RC_TAG" | tar x && cd linux-$KV
else
# (release tracks: the signed kernel.org tarball; kept unindented so this path reads as before)
# the tarball is kept between runs; it only gets its name once the download finished (guard_fetch)
# (linux-$KSRC: the same as linux-$KV, except for a mainline X.Y.0 release, published as linux-X.Y; kernel.conf)
[ -f "linux-$KSRC.tar.xz" ] || guard_fetch "https://cdn.kernel.org/pub/linux/kernel/v$KM.x/linux-$KSRC.tar.xz" "linux-$KSRC.tar.xz"
guard_fetch "https://cdn.kernel.org/pub/linux/kernel/v$KM.x/linux-$KSRC.tar.sign" "linux-$KSRC.tar.sign"
export GNUPGHOME=$WORK/gnupg; mkdir -p "$GNUPGHOME"; chmod 700 "$GNUPGHOME"
# The key comes from kernel.org's WKD into a keyring of its own. Whatever arrives there, only a signature by
# the pinned key counts: gpg's machine-readable status (not its translated messages) must report it valid
# and name that fingerprint as the primary key (guard_check_sig in lib-guard.sh).
# Stable releases are signed by Greg Kroah-Hartman, mainline X.Y releases by Linus Torvalds (KSRC_KEY, kernel.conf).
gpg -q --auto-key-locate wkd --locate-keys "$KSRC_SIGNER" >/dev/null
SIG=$(xz -dc "linux-$KSRC.tar.xz" | LC_ALL=C gpg --status-fd 1 --verify "linux-$KSRC.tar.sign" - 2>"$WORK/gpg-verify.log") || true
guard_check_sig "$SIG" "$KSRC_KEY" || { cat "$WORK/gpg-verify.log" >&2; guard_die "linux-$KSRC.tar.xz: BAD SIGNATURE (no valid signature by $KSRC_KEY).
       The tarball is kept and would be checked again as it is. If it may be damaged or incomplete (it was
       downloaded by an older version of this script, or the disk was full), delete it to download it afresh:
       rm $WORK/linux-$KSRC.tar.xz"; }
guard_unpack_kernel "linux-$KSRC.tar.xz" . || guard_die "cannot unpack linux-$KSRC.tar.xz"
cd linux-$KV
fi
apply_sky1_patches ../linux-sky1 "$WORK/patch-$KV.log"
cp "$REPO/dts/sky1-orangepi-6.dts" arch/arm64/boot/dts/cix/
if ! grep -q sky1-orangepi-6.dtb arch/arm64/boot/dts/cix/Makefile; then
  # shellcheck disable=SC2016  # literal make syntax
  echo 'dtb-$(CONFIG_ARCH_CIX) += sky1-orangepi-6.dtb' >> arch/arm64/boot/dts/cix/Makefile
fi
# shellcheck disable=SC1091
. "$WORK/env.sh"
cp "../linux-sky1/config/$SKY1_CONFIG" .config
# RTC_DRV_RX8900: the board's RA8900CE clock in ACPI mode (patches 7.3/0059, 6.18.66/post/0014; it is only created
# with the I2C ACPI enumeration fix, 7.3/0060, 6.18.66/post/0015). TYPEC_RTS5453 (USB-C PD controller, CIXH200D on
# I2C) is on again: its oops in cdns_role_stop() came from 7.3's USB glue never setting up the controller roles,
# fixed by 7.3/0061 (on 6.18 the core does it).
# TCG_CRB: driver for the TPM (ACPI MSFT0101) when firmware uses the CRB interface; the Sky1 config leaves it off.
# EFI_VARS_PSTORE, EFI_CAPSULE_LOADER off: both Sky1 configs build them in, and they are the kernel's own ways to
# write the SPI flash (crash dumps into UEFI variables on a panic; firmware capsules through /dev/efi_capsule_loader).
# efi=noruntime on the command line was the only thing in their way; a boot without it must not write NVRAM either
# (docs/UEFI-NVRAM.md). Crash records stay in RAM (ramoops, PSTORE_RAM).
# PM_DEBUG, PM_ADVANCED_DEBUG, PM_SLEEP_DEBUG: /sys/power/pm_test and pm_print_times (one line per device callback
# with its time in suspend and resume), as Armbian's cix-p1 configs have them; they cost nothing until switched on.
./scripts/config --set-str LOCALVERSION "$LOCALVER" --disable DEBUG_INFO_BTF --disable DEBUG_INFO \
  --enable DEBUG_INFO_NONE --disable DEBUG_INFO_DWARF_TOOLCHAIN_DEFAULT --disable DEBUG_INFO_DWARF5 \
  --enable PSTORE_RAM --enable PSTORE_CONSOLE --enable PSTORE_PMSG \
  --disable EFI_VARS_PSTORE --disable EFI_CAPSULE_LOADER \
  --enable NETCONSOLE --enable NETCONSOLE_DYNAMIC --enable NETPOLL --enable CONFIGFS_FS --enable NVME_HWMON \
  --enable RTC_DRV_RX8900 --enable TYPEC_RTS5453 --module TCG_CRB \
  --enable PM_DEBUG --enable PM_ADVANCED_DEBUG --enable PM_SLEEP_DEBUG
# NIC driver for the two RTL8125B ports: mainline r8169 (default) or Realtek's r8125 (NIC_DRIVER=r8125).
# r8169 needs rtl_nic/rtl8125b-2.fw from linux-firmware in the root filesystem (Armbian has it). With
# r8125, every warm reboot loses both NICs until a power cut (state r8125 leaves in the chip at probe
# breaks the firmware's link training), and r8125 can't read the MACs in ACPI mode.
case ${NIC_DRIVER:-r8169} in
  r8125) ./scripts/config --enable R8125 --disable R8169 ;;
  r8169) ./scripts/config --disable R8125 --enable R8169 --enable REALTEK_PHY ;;
  *) echo "NIC_DRIVER must be r8125 or r8169"; exit 1 ;;
esac
# per-track config changes from kernel.conf (word splitting intended)
# shellcheck disable=SC2086
[ -z "${KCONFIG_EXTRA:-}" ] || ./scripts/config $KCONFIG_EXTRA
# Hardening, the same on both tracks (docs/HARDENING.md, cost measured with bench/harden-ab.sh). All are off in both
# Sky1 configs. KERNEL_HARDENING=0 builds without them, for A/B benchmarks only (release kernels have them; the
# setting is part of the tree's input hash, so a tree built one way is never taken for the other).
case ${KERNEL_HARDENING:=1} in
  1) # shellcheck disable=SC2086  # option list from kernel.conf, word splitting intended
     ./scripts/config $HARDEN_ON ;;
  0) echo "== KERNEL_HARDENING=0: building WITHOUT the hardening options (benchmark baseline only)" ;;
  *) guard_die "KERNEL_HARDENING must be 0 or 1, not '$KERNEL_HARDENING'" ;;
esac
make HOSTCC="$HOSTCC" CC="$CC" olddefconfig >/dev/null
# olddefconfig must not have turned the NVRAM writers back on (a new `select` or default in a later kernel)
! grep -qE '^CONFIG_(EFI_VARS_PSTORE|EFI_CAPSULE_LOADER)=' .config || guard_die "the config has EFI_VARS_PSTORE or EFI_CAPSULE_LOADER on (docs/UEFI-NVRAM.md)"
# ... nor dropped a hardening option (a missing dependency), nor changed what must stay as it is for the NPU module
# and for debugging: debugfs and panic-on-oops on; module signing, lockdown and FORTIFY_SOURCE off.
if [ "$KERNEL_HARDENING" = 1 ]; then
  for o in $HARDEN_Y; do grep -qx "CONFIG_$o=y" .config || guard_die "hardening: CONFIG_$o did not stay =y after olddefconfig"; done
  for o in $HARDEN_N; do ! grep -q "^CONFIG_$o=" .config || guard_die "hardening: CONFIG_$o is on after olddefconfig"; done
fi
for o in $HARDEN_KEEP_Y; do grep -qx "CONFIG_$o=y" .config || guard_die "CONFIG_$o must stay =y (docs/HARDENING.md)"; done
for o in $HARDEN_KEEP_N; do ! grep -q "^CONFIG_$o=" .config || guard_die "CONFIG_$o must stay off (docs/HARDENING.md)"; done
# every symbol the board needs (root disk built in, CIX clocks and mailbox, PCIe and AER, netconsole, pstore, ...):
# a later kernel or config can drop one through olddefconfig without a word (docs/BOOT-PREFLIGHT.md)
# shellcheck disable=SC1091
. "$REPO/scripts/lib-preflight.sh"
pf_check_config .config "$KERNEL_TRACK" "${NIC_DRIVER:-r8169}" || guard_die "the kernel config lacks symbols this board needs (above)"
KREL=$(make -s kernelrelease)
[ "$KREL" = "$KV$LOCALVER" ] || { echo "unexpected kernel release $KREL (is $WORK inside a git repo?)"; exit 1; }
# the kernel.org Makefile must be the version this track asks for
MKV=$(make -s kernelversion)
[ "$MKV" = "$KV" ] || guard_die "the source tree is Linux $MKV, kernel.conf's $KERNEL_TRACK track is $KV"
guard_write_source_stamp "$WORK/linux-$KV" "$WORK/linux-sky1"
guard_check_tree "$WORK/linux-$KV" source
echo "Source ready in $WORK/linux-$KV ($KREL, track $KERNEL_TRACK, $(sed -n 's/^commit=//p' "$WORK/linux-$KV/$STAMP_NAME" | cut -c1-12))"
