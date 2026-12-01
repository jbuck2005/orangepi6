#!/bin/bash
# Nothing this repo installs may write UEFI variables (the SPI flash's NVRAM). See docs/UEFI-NVRAM.md.
. "$(dirname "$0")/lib.sh"
I="$SRC_REPO/scripts/install.sh"
# every sky1 GRUB entry is built by cmdline() in install.sh; efi=noruntime keeps the kernel off the runtime services
grep -qE '^[[:space:]]*c="[^"]*efi=noruntime' "$I" && pass "install.sh: every sky1 entry has efi=noruntime" ||
  fail "install.sh: the sky1 command line lost efi=noruntime"
# no tool that writes NVRAM: efibootmgr, efivar, grub-install (it runs efibootmgr), writes under efivarfs
hits=$(grep -rnE '^[^#]*(efibootmgr|efivar |grub-install|/sys/firmware/efi/efivars|grub-reboot --firmware|systemctl reboot --firmware-setup)' \
  "$SRC_REPO/scripts" "$SRC_REPO/tools" "$SRC_REPO/systemd" "$SRC_REPO/initramfs" "$SRC_REPO/packaging" "$SRC_REPO/bench" \
  2>/dev/null || true)
[ -z "$hits" ] && pass "no script calls efibootmgr, efivar or grub-install, or writes efivarfs" ||
  fail "NVRAM writers found: $hits"
# quick reboot cycles need an explicit --quick
grep -q 'uptime under 120 s needs --quick' "$SRC_REPO/tools/reboot-cycle.sh" && pass "reboot-cycle.sh: under 120 s needs --quick" ||
  fail "reboot-cycle.sh: no 120 s floor"
done_testing
