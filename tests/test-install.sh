#!/bin/bash
# scripts/install.sh: the parts that can run without a board, with the functions sourced (nothing is installed).
. "$(dirname "$0")/lib.sh"
I="$SRC_REPO/scripts/install.sh"
# run <shell code>: in a shell that has install.sh's functions (WORK and the track are only needed by kernel.conf)
run() { KERNEL_TRACK=7 WORK=/nonexistent bash -c ". '$I'; $1"; }

echo "-- modules from a prebuilt tree become root's"
if [ "$(id -u)" != 0 ]; then echo "  skip: needs root (chown)"; else
  M=$T/modinst/lib/modules/9.9.9-sky1; mkdir -p "$M/kernel/drivers" "$T/lib/modules"
  echo ko > "$M/kernel/drivers/x.ko"; echo dep > "$M/modules.order"; ln -s /etc/passwd "$M/link"
  chown -R 12345:12345 "$T/modinst"; chown -h 12345:12345 "$M/link"; chmod 666 "$M/kernel/drivers/x.ko"; chmod 4777 "$M/modules.order"; chmod 777 "$M/kernel"
  before=$(stat -c '%u %a' /etc/passwd)
  expect_ok "copy_modules" run "copy_modules '$M' '$T/lib/modules/9.9.9-sky1'"
  D=$T/lib/modules/9.9.9-sky1
  [ -d "$D" ] && [ -z "$(find "$D" ! -uid 0 -o ! -gid 0)" ] && pass "every file, directory and symlink is root:root" || fail "not all root-owned: $(find "$D" ! -uid 0 | head -3)"
  [ -d "$D" ] && [ -z "$(find "$D" ! -type l -perm /6022)" ] && pass "nothing is group/other-writable or setuid" || fail "writable or setuid: $(find "$D" ! -type l -perm /6022 | head -3)"
  [ "$(cat "$D/kernel/drivers/x.ko")" = ko ] && [ -L "$D/link" ] && pass "contents and symlinks are copied as they are" || fail "copy differs"
  [ "$(stat -c '%u %a' /etc/passwd)" = "$before" ] && pass "a symlink's target is not touched" || fail "symlink target changed"
  [ "$(stat -c %u "$M/kernel/drivers/x.ko")" = 12345 ] && pass "the source tree is left as it was" || fail "source tree changed"
fi
grep -q 'cp -a "\$SRC/modinst' "$I" && fail "stage still copies modules with the user's ownership" || pass "stage no longer uses plain cp -a for the modules"

echo "-- the default GRUB entry: a kernel that cannot be loaded leads to Armbian, not to GRUB's menu"
# findmnt stand-in: the root filesystem's UUID, and the filesystem that holds /boot/sky1 ($BOOT_UUID)
mkdir -p "$T/bin"
cat > "$T/bin/findmnt" <<'EOF2'
#!/bin/bash
# like the real one, --target fails on a path that does not exist
case "$*" in *--target*) [ -e "${*: -1}" ] || exit 1; echo "${BOOT_UUID:-1111-root}" ;; *) echo 1111-root ;; esac
EOF2
chmod +x "$T/bin/findmnt"
runp() { PATH=$T/bin:$PATH run "$1"; }
expect_ok "write_default_snippet" runp "NETCON_CONF=/nonexistent; write_default_snippet '$T/44_sky1_default'"
sh "$T/44_sky1_default" > "$T/default.cfg"
if command -v grub-script-check >/dev/null; then
  expect_ok "grub-script-check accepts the default entry" grub-script-check "$T/default.cfg"
  runp "NETCON_CONF=/nonexistent; write_snippet '$T/45_sky1' acpi; write_snippet '$T/45_sky1_dt' dt"
  sh "$T/45_sky1" > "$T/test.cfg"; sh "$T/45_sky1_dt" > "$T/testdt.cfg"
  expect_ok "grub-script-check accepts the test entries" bash -c "grub-script-check '$T/test.cfg' && grub-script-check '$T/testdt.cfg'"
else
  echo "  skip: grub-script-check not installed (the entries' logic is still run below)"
fi
grep -q 'set fallback=0' "$T/default.cfg" && pass "GRUB's own fallback is entry 0" || fail "no fallback=0"
# Run the fragment's logic in bash with GRUB's commands as functions: `set a=b` assigns, linux/initrd succeed or
# fail as the test says, save_env and configfile record what they were given.
grub_run() {  # $1 = fail: "" | linux | initrd; env: sky1_pending sky1_failed boot_once at the start; prints the trace
  sed -e 's/^menuentry "\(.*\)" {$/entry() {/' "$T/default.cfg" > "$T/default.sh"
  # shellcheck disable=SC2218  # this is bash's own set (the stand-in for GRUB's is defined on the next line, for the fragment)
  ( FAIL=$1; set +u   # GRUB reads unset variables as empty
    set() { [ $# -eq 0 ] || eval "${1%%=*}=\${1#*=}"; }
    save_env() { local v; for v in "$@"; do builtin echo "saved $v=${!v}"; done; }
    search() { :; }; echo() { :; }
    linux() { [ "$FAIL" != linux ] || return 1; builtin echo "linux $1"; }
    initrd() { [ "$FAIL" != initrd ] || return 1; builtin echo "initrd $1"; }
    configfile() { builtin echo "configfile $1"; }
    # shellcheck disable=SC2034  # used by the fragment
    prefix="(hd0,gpt2)/boot/grub"
    # shellcheck disable=SC1091
    . "$T/default.sh"
    # shellcheck disable=SC2154  # default is set by the fragment
    builtin echo "default=${default:-0}"
    [ "${default:-0}" = 0 ] || entry )
}
out=$(sky1_pending=0 sky1_failed=0 grub_run "")
grep -q '^default=Sky1 (acpi)$' <<<"$out" && grep -q '^saved sky1_pending=1$' <<<"$out" && grep -q '^linux /boot/sky1/vmlinuz$' <<<"$out" \
  && grep -q '^initrd /boot/sky1/initrd.img$' <<<"$out" && ! grep -q 'configfile\|sky1_failed' <<<"$out" \
  && pass "normal boot: marked pending, kernel and initrd loaded, no fallback" || fail "normal boot: $out"
for what in linux initrd; do
  out=$(sky1_pending=0 sky1_failed=0 grub_run $what)
  grep -q '^saved sky1_failed=1$' <<<"$out" && grep -q '^saved sky1_pending=0$' <<<"$out" && grep -q '^configfile (hd0,gpt2)/boot/grub/grub.cfg$' <<<"$out" \
    && pass "$what cannot be loaded: sky1_failed=1 is saved and the menu is loaded again" || fail "$what failure: $out"
done
out=$(sky1_pending=0 sky1_failed=1 grub_run "")
grep -q '^default=0$' <<<"$out" && pass "  and with sky1_failed=1 the reloaded menu's default is entry 0 (Armbian)" || fail "reload: $out"
out=$(sky1_pending=1 sky1_failed=0 grub_run "")
grep -q '^default=0$' <<<"$out" && grep -q '^saved sky1_failed=1$' <<<"$out" && pass "a boot that never confirmed still falls back (unchanged)" || fail "pending: $out"
out=$(sky1_pending=1 sky1_failed=0 boot_once=true grub_run "")
! grep -q 'sky1_failed' <<<"$out" && pass "a one-time test boot leaves the marks alone (unchanged)" || fail "boot_once: $out"
grep -A12 'boot_returned' "$I" | grep >/dev/null 'configfile' && pass "test entries reload the menu when they cannot boot" || fail "test entry has no way back"

echo "-- a separate /boot partition is refused"
expect_ok "/boot on the root filesystem passes" runp "check_boot_fs"
# before the first install, or after another kernel package's prerm removed it, /boot/sky1 does not exist
mkdir -p "$T/boot"
expect_ok "a /boot/sky1 that does not exist yet passes (its parent is on the root filesystem)" runp "BOOTDIR='$T/boot/sky1/deeper'; check_boot_fs"
expect_fail "  and is still refused when its parent is another filesystem" "not on the root filesystem" env BOOT_UUID=2222-boot PATH="$T/bin:$PATH" KERNEL_TRACK=7 WORK=/nonexistent bash -c ". '$I'; BOOTDIR='$T/boot/sky1'; check_boot_fs"
expect_fail "/boot/sky1 on another filesystem" "not on the root filesystem" env BOOT_UUID=2222-boot PATH="$T/bin:$PATH" KERNEL_TRACK=7 WORK=/nonexistent bash -c ". '$I'; check_boot_fs"
for f in stage make_default arm; do
  sed -n "/^$f() {/,/^}/p" "$I" | grep >/dev/null 'check_boot_fs' && pass "$f checks it" || fail "$f does not call check_boot_fs"
done

echo "-- files GRUB loads are replaced by rename, never written in place"
mkdir -p "$T/boot"; echo old > "$T/boot/vmlinuz"; echo new > "$T/new"
expect_ok "put replaces a file" run "put 644 '$T/new' '$T/boot/vmlinuz'"
[ "$(cat "$T/boot/vmlinuz")" = new ] && [ ! -e "$T/boot/vmlinuz.new" ] && pass "  new contents, no temporary file left" || fail "put result"
echo old > "$T/boot/vmlinuz"
expect_fail "a source that cannot be copied" "left as it was" run "put 644 '$T/missing' '$T/boot/vmlinuz'"
[ "$(cat "$T/boot/vmlinuz")" = old ] && [ ! -e "$T/boot/vmlinuz.new" ] && pass "  leaves the old file whole and no temporary file" || fail "put failure result"
! grep -nE '^[^#]*install -m644 [^|]*("\$BOOTDIR/|/boot/grub/grub.cfg)' "$I" && pass "no install straight onto /boot/sky1/* or grub.cfg" || fail "in-place install left"
! grep -nE '^[^#]*(update-grub|grub-mkconfig)[^|]*2>/dev/null' "$I" && pass "grub-mkconfig errors are not thrown away" || fail "grub errors hidden"
PR=$SRC_REPO/packaging/kernel/prerm
sed -n '/install.sh undefault/,/^      fi/p' "$PR" | grep >/dev/null 'exit 1' && pass "prerm stops when the GRUB default could not be handed back" || fail "prerm deletes the kernel after a failed undefault"

echo "-- board check (setup.sh preflight, install.sh stage and default, the .deb's preinst)"
mkdir -p "$T/dmi" "$T/pci/0000:61:00.0" "$T/pci/0000:00:00.0" "$T/nopci/0000:00:00.0"
echo "CIX Board" > "$T/dmi/board_name"; echo 0x8125 > "$T/pci/0000:61:00.0/device"; echo 0x0001 > "$T/pci/0000:00:00.0/device"
echo 0x8126 > "$T/nopci/0000:00:00.0/device"; mkdir -p "$T/pc"; echo "Some PC" > "$T/pc/board_name"
bp() { env "$@" KERNEL_TRACK=7 WORK=/nonexistent bash -c ". '$I'; need_board"; }
expect_ok "an Orange Pi 6 passes" bp SKY1_DMI_DIR="$T/dmi" SKY1_PCI_DIR="$T/pci"
expect_fail "another machine is refused" "not a CIX Sky1 board.*Nothing was installed.*SKY1_FORCE=1" bp SKY1_DMI_DIR="$T/pc" SKY1_PCI_DIR="$T/pci"
expect_fail "no DMI at all is refused" "not a CIX Sky1 board" bp SKY1_DMI_DIR="$T/none" SKY1_PCI_DIR="$T/pci"
expect_fail "a CIX board without RTL8125 (the Plus) is refused" "not the Orange Pi 6 \(non-Plus\)" bp SKY1_DMI_DIR="$T/dmi" SKY1_PCI_DIR="$T/nopci"
expect_ok "SKY1_FORCE=1 overrides" bp SKY1_FORCE=1 SKY1_DMI_DIR="$T/pc" SKY1_PCI_DIR="$T/nopci"
for f in stage make_default; do
  sed -n "/^$f() {/,/^}/p" "$I" | grep >/dev/null 'need_board' && pass "install.sh $f checks the board" || fail "$f has no board check"
done
grep -q 'why=$(board_problem)' "$SRC_REPO/scripts/setup.sh" && ! grep -q 'dmi/id/board_name' "$SRC_REPO/scripts/setup.sh" "$SRC_REPO/packaging/kernel/preinst" \
  && pass "setup.sh preflight and the preinst use the shared check, not their own" || fail "a second copy of the board check"

echo "-- disarm from a sky1 kernel (package removal)"
cat > "$T/bin/grub-script-check" <<'EOF2'
#!/bin/sh
exit 0
EOF2
chmod +x "$T/bin/grub-script-check"
printf "menuentry 'Armbian GNU/Linux, with Linux 6.12.1-current-arm64' {\n}\n" > "$T/armbian.cfg"
printf "menuentry 'Armbian GNU/Linux, with Linux 9.9.9-sky1' {\n}\n" > "$T/sky1first.cfg"
cd_() { PATH=$T/bin:$PATH run "uname() { echo $1; }; KV=0.0.0; check_disarmed '$2'"; }
expect_ok "from a sky1 kernel, an Armbian first entry passes" cd_ 7.3.7-sky1 "$T/armbian.cfg"
expect_ok "from Armbian's kernel, its own first entry passes" cd_ 6.12.1-current-arm64 "$T/armbian.cfg"
expect_fail "from Armbian's kernel, another first entry is refused" "not the running Armbian kernel" cd_ 6.12.9-current-arm64 "$T/armbian.cfg"
expect_fail "a sky1 first entry is refused" "not an Armbian kernel|still referenced" cd_ 7.3.7-sky1 "$T/sky1first.cfg"
sed -n '/^disarm() {/,/^}/p' "$I" | grep -A1 'genv unset next_entry' | grep >/dev/null check_disarmed && pass "disarm clears next_entry before the check can stop it" || fail "disarm checks before clearing next_entry"
echo "-- kernel command line of the entries"
cl() { PATH=$T/bin:$PATH run "NETCON_CONF=/nonexistent; $1 cmdline $2 1111-root"; }
for m in "DEFAULT=1:acpi" ":acpi" ":dt"; do
  c=$(cl "${m%%:*}" "${m##*:}")
  grep -qw 'clk_ignore_unused' <<<"$c" && grep -qw 'efi=noruntime' <<<"$c" && grep -q '^root=UUID=1111-root ro rootwait rootdelay=180 ' <<<"$c" \
    && pass "$m: root, clk_ignore_unused and efi=noruntime are there" || fail "$m: $c"
  # SMMUv3 has no disable_bypass parameter (that is the SMMUv1/v2 driver's): it did nothing
  ! grep -q 'disable_bypass' <<<"$c" && pass "$m: no dead arm-smmu-v3.disable_bypass" || fail "$m: $c"
done
grep -qw 'acpi=force' <<<"$(cl "" acpi)" && grep -qw 'acpi=off' <<<"$(cl "" dt)" && pass "acpi entries force ACPI, dt entries turn it off" || fail "acpi= switch"

echo "-- NPU device node"
U=$SRC_REPO/udev/60-sky1-npu.rules
[ "$(grep -v '^#' "$U")" = 'KERNEL=="aipu", GROUP="render", MODE="0660"' ] && pass "the udev rule gives /dev/aipu to the render group, 0660" || fail "udev rule: $(grep -v '^#' "$U")"
if command -v udevadm >/dev/null && udevadm verify --help >/dev/null 2>&1; then
  expect_ok "udevadm verify accepts the rule" udevadm verify "$U"
fi
grep -q 'udev/60-sky1-npu.rules" /etc/udev/rules.d/60-sky1-npu.rules' "$I" && pass "stage installs it" || fail "stage does not install the udev rule"
grep -q 'udev/60-sky1-npu.rules" "\$R/usr/lib/udev/rules.d/60-sky1-npu.rules"' "$SRC_REPO/scripts/package-deb.sh" && pass "the kernel .deb ships it" || fail "the .deb lacks the udev rule"
! grep -rnE '^[^#]*(usermod|gpasswd|adduser)' "$SRC_REPO/scripts" "$SRC_REPO/packaging" | grep -v 'die "\|echo \|^[^:]*:[0-9]*: *sudo usermod' \
  && pass "no script adds a user to a group by itself" || fail "a script changes group membership"
grep -q 'render group' "$SRC_REPO/tools/npu-run.cpp" && grep -q 'usermod -aG render' "$SRC_REPO/scripts/setup.sh" && pass "npu-run and setup.sh npu say how to get access" || fail "no access hint"

echo "-- boot report is not world-readable"
B=$SRC_REPO/scripts/boot-report.sh
# every command it could act with is a stand-in (ip reports a default route, so it ends at once; systemctl does nothing)
mkdir -p "$T/rbin"; printf '#!/bin/sh\nexit 0\n' > "$T/rbin/systemctl"; printf '#!/bin/sh\nexit 0\n' > "$T/rbin/sleep"
for c in ip dmesg lsmod; do printf '#!/bin/sh\n[ "$1" = -4 ] && echo "default via 192.0.2.1"\necho "aa:bb:cc:dd:ee:ff"\n' > "$T/rbin/$c"; done; chmod +x "$T/rbin/"*
PATH=$T/rbin:$PATH SKY1_REPORT=$T/report.txt bash "$B" >/dev/null 2>&1
case "$(stat -c %a "$T/report.txt" 2>/dev/null)" in 640|600) pass "the report is 640 (root:adm) or 600" ;; *) fail "report mode $(stat -c %a "$T/report.txt" 2>&1)" ;; esac
! grep -q 'chmod 644' "$B" && pass "boot-report.sh no longer makes it 644" || fail "chmod 644 left"

echo "-- files from the build folder that root sources or installs"
echo 'export CC=gcc' > "$T/env.sh"; chmod 644 "$T/env.sh"
tf() { env "${@:2}" KERNEL_TRACK=7 WORK=/nonexistent bash -c ". '$I'; trusted_file '$1'"; }
if [ "$(id -u)" = 0 ]; then
  expect_ok "root's own file is accepted" tf "$T/env.sh"
  chown 12345 "$T/env.sh"
  expect_ok "the invoking user's file is accepted (SUDO_UID)" tf "$T/env.sh" SUDO_UID=12345
  expect_fail "another user's file is refused" "belongs to uid 12345" tf "$T/env.sh" SUDO_UID=1000
  expect_fail "  also without sudo" "belongs to uid 12345" env -u SUDO_UID KERNEL_TRACK=7 WORK=/nonexistent bash -c ". '$I'; trusted_file '$T/env.sh'"
  chown 0 "$T/env.sh"
else
  expect_ok "the user's own file is accepted" tf "$T/env.sh" SUDO_UID="$(id -u)"
fi
chmod 664 "$T/env.sh"; expect_fail "a group-writable file is refused" "writable by its group or by others" tf "$T/env.sh" SUDO_UID="$(id -u)"
chmod 646 "$T/env.sh"; expect_fail "a world-writable file is refused" "writable by its group or by others" tf "$T/env.sh" SUDO_UID="$(id -u)"
# setup.sh and 01-toolchain.sh must leave an env.sh that passes, whatever the umask (002 is the Armbian default)
S=$SRC_REPO/scripts/setup.sh
( umask 002; WORK=$T/w2; mkdir -p "$WORK"; eval "$(sed -n '/^env_mode() {/p' "$S")"
  printf 'export CC=gcc\n' > "$WORK/env.sh"; : > "$WORK/netconsole.conf"; env_mode )
expect_ok "env.sh written under umask 002 passes after setup.sh's env_mode" tf "$T/w2/env.sh" SUDO_UID="$(id -u)"
expect_ok "  and so does a hand-made netconsole.conf" tf "$T/w2/netconsole.conf" SUDO_UID="$(id -u)"
[ "$(sed -n '/^packages() {/,/^}/p' "$S" | grep -A1 '> "\$WORK/env.sh"' | tail -1 | tr -d ' ')" = env_mode ] && pass "packages fixes the mode right after writing env.sh" || fail "packages does not call env_mode"
for st in stage default_; do
  sed -n "/^$st() {/,/^}/p" "$S" | grep -B1 'install.sh" \(stage\|default\)$' | grep >/dev/null '^  env_mode$' && pass "$st repairs an older env.sh before install.sh" || fail "$st does not call env_mode"
done
grep -A1 '^ENV$' "$SRC_REPO/scripts/01-toolchain.sh" | grep >/dev/null 'chmod go-w "\$WORK/env.sh"' && pass "01-toolchain.sh fixes the mode of its env.sh" || fail "01-toolchain.sh leaves env.sh to the umask"
sed -n '/^load_build() {/,/^}/p' "$I" | grep -B3 '\. "\$WORK/env.sh"' | grep >/dev/null 'trusted_file "\$WORK/env.sh"' && pass "load_build checks env.sh before sourcing it" || fail "env.sh sourced unchecked"
! grep -nE '^[^#]*\. "\$(NETCON_CONF|WORK/netconsole.conf)"' "$I" "$SRC_REPO/initramfs/sky1-bootlog" "$SRC_REPO/tools/netconsole-selftest.sh" \
  && ! grep -nE '^[^#]*\. "\$(NCONF|CONF)"' "$SRC_REPO/initramfs/sky1-bootlog" "$SRC_REPO/tools/netconsole-selftest.sh" \
  && pass "the netconsole conf is never sourced (install.sh, the initramfs logger, the self-test)" || fail "a conf is still sourced"
printf 'REMOTE_IP=192.0.2.10\nREMOTE_MAC="02:00:00:00:00:01"\nexport LOCAL_IP=192.0.2.20\nLOCAL_MAC=02:00:00:00:00:02\n' > "$T/nc.conf"
nl() { run "netcon_load '$1'; echo \"\$REMOTE_IP \$REMOTE_MAC \$LOCAL_IP \$LOCAL_MAC\""; }
[ "$(nl "$T/nc.conf")" = "192.0.2.10 02:00:00:00:00:01 192.0.2.20 02:00:00:00:00:02" ] && pass "netcon_load reads the four addresses (quotes and export allowed)" || fail "netcon_load: $(nl "$T/nc.conf" 2>&1)"
c=$(PATH=$T/bin:$PATH run "NETCON_CONF='$T/nc.conf'; DEFAULT=1 cmdline acpi 1111-root")
! grep -qE 'netconsole=|192\.0\.2\.|02:00:00:00:00:0' <<<"$c" && pass "  and none of them reach the kernel command line" || fail "cmdline: $c"
printf 'REMOTE_IP=$(touch %s/pwned)\nREMOTE_MAC=02:00:00:00:00:01\nLOCAL_IP=192.0.2.20\nLOCAL_MAC=02:00:00:00:00:02\n' "$T" > "$T/evil.conf"
expect_fail "a conf with a command in it is refused" "REMOTE_IP in .* is not an IP address" nl "$T/evil.conf"
[ ! -e "$T/pwned" ] && pass "  and the command did not run" || fail "the conf's command ran"
printf 'REMOTE_IP=192.0.2.10\nREMOTE_MAC=02:00:00:00:00:01 ; reboot\nLOCAL_IP=192.0.2.20\nLOCAL_MAC=02:00:00:00:00:02\n' > "$T/evil2.conf"
expect_fail "extra text after a MAC (it would land in grub.cfg) is refused" "REMOTE_MAC in .* is not a MAC address" nl "$T/evil2.conf"
printf 'REMOTE_IP=192.0.2.10\n' > "$T/short.conf"
expect_fail "a conf with addresses missing is refused" "is not a" nl "$T/short.conf"
echo "-- disarm names the default it leaves (2026-12-03: it said Armbian while Sky1 was the default)"
mkdir -p "$T/dbin"; printf '#!/bin/sh\nprintf "%%s\\n" "$SKY1_TEST_GRUBENV"\n' > "$T/dbin/grub-editenv"; chmod +x "$T/dbin/grub-editenv"
echo 'menuentry "Sky1 (acpi)" {' > "$T/dg.cfg"; touch "$T/44d"
dbn() { PATH=$T/dbin:$PATH SKY1_TEST_GRUBENV="$2" SKY1_GRUB_CFG="$T/dg.cfg" run "DEFAULT_SNIPPET='$1'; default_boot_name"; }
case "$(dbn "$T/44d" '')" in "'Sky1 (acpi)'"*) pass "Sky1 default installed: names 'Sky1 (acpi)'" ;; *) fail "got: $(dbn "$T/44d" '')" ;; esac
[ "$(dbn "$T/44d" 'sky1_failed=1')" = "Armbian (entry 0)" ] && pass "after a failed Sky1 boot: Armbian" || fail "got: $(dbn "$T/44d" 'sky1_failed=1')"
[ "$(dbn "$T/none" '')" = "Armbian (entry 0)" ] && pass "no Sky1 default: Armbian" || fail "got: $(dbn "$T/none" '')"
! grep -q 'GRUB default is Armbian"' "$I" && pass "the fixed 'GRUB default is Armbian' message is gone" || fail "old message still there"
echo "-- unstage-test removes a test entry a plain disarm left (2026-12-03 board run)"
mkdir -p "$T/ub"; printf '#!/bin/sh\nprintf "%%s\\n" "$SKY1_TEST_GRUBENV"\n' > "$T/ub/grub-editenv"; chmod +x "$T/ub/grub-editenv"
ut() {  # ut <next_entry>: grub.cfg and the snippet boot /boot/sky1-test; regen_cfg rebuilds grub.cfg from the snippet
  printf 'menuentry "Sky1 test (acpi)" {\n  linux /boot/sky1-test/vmlinuz\n}\n' > "$T/ub/45"; cp "$T/ub/45" "$T/ub/grub.cfg"; : > "$T/ub/log"
  PATH=$T/ub:$PATH SKY1_TEST_GRUBENV="next_entry=$1" SKY1_GRUB_CFG="$T/ub/grub.cfg" run "need_root() { :; }; uname() { echo 7.3.7-sky1; }
    genv() { echo \"genv \$*\" >> '$T/ub/log'; }
    regen_cfg() { cat '$T/ub/45' > '$T/ub/grub.cfg' 2>/dev/null || : > '$T/ub/grub.cfg'; }
    rm() { case \"\$*\" in *sky1-test*|*sky1t*) echo \"rm \$*\" >> '$T/ub/log' ;; *) command rm \"\$@\" ;; esac; }
    GRUB_SNIPPET='$T/ub/45'; DEFAULT_SNIPPET=/nonexistent; MODROOT='$T/ub/root'; unstage_test"
}
expect_ok "a test entry left in GRUB is removed, then the test kernel" ut "Sky1 test (acpi)"
[ ! -e "$T/ub/45" ] && ! grep -q sky1-test "$T/ub/grub.cfg" && pass "the test snippet is gone and grub.cfg no longer boots /boot/sky1-test" || fail "test entry still there"
grep -q 'genv unset next_entry' "$T/ub/log" && grep -q 'rm -rf /boot/sky1-test' "$T/ub/log" && pass "the one-time boot armed for it is cleared, and the files removed" || { fail "log:"; sed 's/^/      | /' "$T/ub/log"; }
expect_ok "with no one-time boot armed for it" ut ""
! grep -q 'genv' "$T/ub/log" && pass "another next_entry is left alone" || fail "next_entry touched"
# a hand-made entry (not the test snippet) that boots /boot/sky1-test: unstage-test stops and removes nothing
printf 'menuentry "hand-made" {\n linux /boot/sky1-test/vmlinuz\n}\n' > "$T/ub/hand"
uh() { ut "" >/dev/null 2>&1; printf 'menuentry "x" {\n}\n' > "$T/ub/45"; cat "$T/ub/hand" > "$T/ub/grub.cfg"; : > "$T/ub/log"
  PATH=$T/ub:$PATH SKY1_GRUB_CFG="$T/ub/grub.cfg" run "need_root() { :; }; uname() { echo 7.3.7-sky1; }; genv() { :; }
    regen_cfg() { cat '$T/ub/hand' > '$T/ub/grub.cfg'; }
    rm() { case \"\$*\" in *sky1-test*|*sky1t*) echo \"rm \$*\" >> '$T/ub/log' ;; *) command rm \"\$@\" ;; esac; }
    GRUB_SNIPPET='$T/ub/45'; DEFAULT_SNIPPET=/nonexistent; MODROOT='$T/ub/root'; unstage_test"; }
expect_fail "an entry it did not make that boots /boot/sky1-test stops unstage-test" "still boots /boot/sky1-test" uh
[ ! -s "$T/ub/log" ] && [ -e "$T/ub/45" ] && pass "then nothing is removed (another snippet is left alone)" || fail "removed: $(cat "$T/ub/log")"
printf "menuentry 'Armbian GNU/Linux, with Linux 6.12.1-current-arm64' {\n}\nmenuentry \"hand-made\" {\n linux /boot/sky1-test/vmlinuz\n}\n" > "$T/sky1test.cfg"
expect_fail "check_disarmed refuses a grub.cfg that still boots /boot/sky1-test" "/boot/sky1-test\\) is still referenced" cd_ 6.12.1-current-arm64 "$T/sky1test.cfg"
done_testing
