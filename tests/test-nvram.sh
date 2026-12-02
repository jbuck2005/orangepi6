#!/bin/bash
# Nothing this repo installs may write UEFI variables (the SPI flash's NVRAM). See docs/UEFI-NVRAM.md.
. "$(dirname "$0")/lib.sh"
I="$SRC_REPO/scripts/install.sh"
# every sky1 GRUB entry is built by cmdline() in install.sh; efi=noruntime keeps the kernel off the runtime services
grep -qE '^[[:space:]]*c="[^"]*efi=noruntime' "$I" && pass "install.sh: every sky1 entry has efi=noruntime" ||
  fail "install.sh: the sky1 command line lost efi=noruntime"
# the kernel's own NVRAM writers are configured out (the Sky1 configs have both =y), and the result is checked
F="$SRC_REPO/scripts/02-fetch-patch.sh"
for o in EFI_VARS_PSTORE EFI_CAPSULE_LOADER; do
  grep -qE "^[^#]*--disable $o( |\$)" "$F" && pass "02-fetch-patch.sh disables $o" || fail "02-fetch-patch.sh does not disable $o"
  ! grep -qE "^[^#]*--(enable|module) $o( |\$)" "$F" "$SRC_REPO/kernel.conf" && pass "  and nothing turns $o on again" || fail "$o is enabled somewhere"
done
grep -q "EFI_VARS_PSTORE|EFI_CAPSULE_LOADER)=' .config || guard_die" "$F" && pass "02-fetch-patch.sh refuses a config that still has them" || fail "no check of the final .config"
grep -qE '^[^#]*--enable PSTORE_RAM' "$F" && pass "crash records stay in RAM (PSTORE_RAM)" || fail "PSTORE_RAM lost"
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
