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
! grep -nE '^[^#]*install -m644 [^|]*("\$BOOTDIR/|/boot/grub/grub.cfg)' "$I" | grep -v '\.new"' && pass "no install straight onto /boot/sky1/* or grub.cfg" || fail "in-place install left"
! grep -nE '^[^#]*(update-grub|grub-mkconfig)[^|]*2>/dev/null' "$I" && pass "grub-mkconfig errors are not thrown away" || fail "grub errors hidden"
PR=$SRC_REPO/packaging/kernel/prerm
sed -n '/install.sh"\{0,1\} undefault/,/^      fi/p' "$PR" | grep >/dev/null 'exit 1' && pass "prerm stops when the GRUB default could not be handed back" || fail "prerm deletes the kernel after a failed undefault"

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
sed -n '/^make_default() {/,/^}/p' "$I" | grep >/dev/null 'genv unset sky1_picked sky1_stage' && pass "default clears the test entry's stale sky1_picked/sky1_stage markers" || fail "default leaves the test-entry markers in grubenv"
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
# the initramfs hook only acts for the kernel $BOOTDIR names: kernel.release.new must exist before mkinitramfs runs
st=$(sed -n '/^stage() {/,/^}/p' "$I")
krn=$(grep -n 'kernel.release.new"' <<<"$st" | head -1 | cut -d: -f1); mki=$(grep -n 'mkinitramfs -d' <<<"$st" | head -1 | cut -d: -f1)
[ -n "$krn" ] && [ -n "$mki" ] && [ "$krn" -lt "$mki" ] && pass "stage names the new kernel (kernel.release.new) before it builds the initrd" \
  || fail "kernel.release.new (line ${krn:-none}) is not written before mkinitramfs (line ${mki:-none})"
echo "-- stage checks the new initrd before it replaces the boot set"
chk=$(grep -n 'check_initrd "$BOOTDIR/initrd.img.new"' <<<"$st" | head -1 | cut -d: -f1); com=$(grep -n '^  boot_set_commit' <<<"$st" | head -1 | cut -d: -f1)
[ -n "$chk" ] && [ -n "$com" ] && [ "$chk" -lt "$com" ] && pass "stage runs check_initrd on initrd.img.new before boot_set_commit" \
  || fail "check_initrd on initrd.img.new (line ${chk:-none}) is not before boot_set_commit (line ${com:-none})"
grep -A3 'check_initrd "$BOOTDIR/initrd.img.new"' <<<"$st" | grep 'rc" = 0' | grep >/dev/null 'boot_set_drop' \
  && pass "  a failed check drops the new set" || fail "a failed check of the new initrd does not drop the new set"
sed -n '/^verify() {/,/^}/p' "$I" | grep >/dev/null 'check_initrd "$BOOTDIR/initrd.img"' && pass "verify still checks the installed initrd" \
  || fail "verify does not run check_initrd on the installed initrd"
echo -n > "$T/empty-initrd"; echo x > "$T/nologger-initrd"
expect_fail "check_initrd refuses an empty initrd" "empty-initrd missing or empty" run "KREL=9.9.9-sky1; check_initrd '$T/empty-initrd'"
expect_fail "check_initrd refuses an initrd without the boot logger" "initrd lacks the boot logger" \
  run "KREL=9.9.9-sky1; lsinitramfs() { echo usr/lib/modules/9.9.9-sky1/modules.dep; }; check_initrd '$T/nologger-initrd'"
echo "-- stage replaces kernel, initrd, DTB, config and kernel.release together, after the initrd is built"
BD=$T/bootset; mkdir -p "$BD"
for f in vmlinuz initrd.img sky1-orangepi-6.dtb config kernel.release; do echo "old $f" > "$BD/$f"; echo "new $f" > "$T/src-$f"; done
bs() { run "BOOTDIR='$BD'; $1"; }
expect_fail "a set with the initrd missing is refused" "initrd.img.new missing" \
  bs "for f in vmlinuz sky1-orangepi-6.dtb config kernel.release; do boot_set_add '$T/src-'\$f \$f; done; boot_set_commit"
[ "$(cat "$BD"/vmlinuz "$BD"/initrd.img)" = "old vmlinuz
old initrd.img" ] && ! compgen -G "$BD/*.new" >/dev/null && pass "  the old kernel and initrd stay, no .new file is left" || fail "after a refused set: $(ls "$BD")"
expect_ok "a whole set is renamed into place" \
  bs "for f in \$BOOT_SET; do boot_set_add '$T/src-'\$f \$f; done; boot_set_commit"
[ "$(cat "$BD"/vmlinuz "$BD"/initrd.img "$BD"/kernel.release)" = "new vmlinuz
new initrd.img
new kernel.release" ] && ! compgen -G "$BD/*.new" >/dev/null && pass "  every file is the new one" || fail "after the set: $(cat "$BD"/*)"
ST=$(sed -n '/^stage() {/,/^}/p' "$I")
mk=$(grep -n 'mkinitramfs -d' <<<"$ST" | cut -d: -f1); cm=$(grep -n '^  boot_set_commit$' <<<"$ST" | cut -d: -f1)
[ -n "$mk" ] && [ -n "$cm" ] && [ "$mk" -lt "$cm" ] && ! grep -nE '^[^#]*(put .*"\$BOOTDIR/|mv .*"\$BOOTDIR/)' <<<"$ST" \
  && pass "stage builds the initrd first and changes nothing in \$BOOTDIR before boot_set_commit" || fail "stage order: mkinitramfs line $mk, commit line $cm"
grep -q '^BOOT_SET="vmlinuz initrd.img \$DTB_NAME config kernel.release"' "$I" && pass "  the set is kernel, initrd, DTB, config and kernel.release" || fail "BOOT_SET"

echo "-- install.sh only takes a tree made for the named track"
make_repo
LW=$T/lb; mkdir -p "$LW"; make_tree "$LW" 7; touch "$LW/linux-$(kv_of 7)/arch/arm64/boot/Image"; chmod go-w "$LW/env.sh"   # (umask 002)
lb() { env SUDO_UID="$(id -u)" WORK="$LW" "$@" bash -c ". '$I'; load_build; echo \"release \$KREL\""; }
expect_ok "a track 7 tree loads with KERNEL_TRACK=7" lb KERNEL_TRACK=7
cp -a "$LW" "$T/lb2"; rm "$T/lb2/linux-$(kv_of 7)/.orangepi6-stamp"
expect_fail "a tree without the stamp is refused" "has no .orangepi6-stamp" env SUDO_UID="$(id -u)" WORK="$T/lb2" KERNEL_TRACK=7 bash -c ". '$I'; load_build"
LW3=$T/lb3; mkdir -p "$LW3"; make_tree "$LW3" 6.18; mv "$LW3/linux-$(kv_of 6.18)" "$LW3/linux-$(kv_of 7)"
expect_fail "a 6.18 tree in track 7's place is refused" "was made for track '6.18'" env SUDO_UID="$(id -u)" WORK="$LW3" KERNEL_TRACK=7 bash -c ". '$I'; load_build"
sed -n '/^load_build() {/,/^}/p' "$I" | grep >/dev/null '\[ "\${SKY1_PKG:-0}" = 1 \] || guard_check_tree "\$SRC" install' \
  && pass "  (not for a package's tree, which has no stamp)" || fail "load_build guard"
echo 7 > "$LW/.kernel-track"
expect_fail "stage with the track only remembered in WORK (sudo dropped it) is refused" "needs the kernel track named" \
  env -u KERNEL_TRACK WORK="$LW" SKY1_DMI_DIR=/nonexistent bash "$I" stage
[ "$(sed -n '/^stage() {/,/^}/p' "$I" | sed -n 3p)" = '  [ "${SKY1_PKG:-0}" = 1 ] || guard_track_explicit "install.sh stage"' ] \
  && pass "  stage checks the track before anything else" || fail "stage track guard"

echo "-- a bad HARDENING writes no entry"
rm -f "$T/45bad" "$T/44bad"
expect_fail "write_snippet stops" "HARDENING must be on or speed" runp "NETCON_CONF=/nonexistent; HARDENING=fast; write_snippet '$T/45bad' acpi"
expect_fail "write_default_snippet stops" "HARDENING must be on or speed" runp "NETCON_CONF=/nonexistent; HARDENING=fast; write_default_snippet '$T/44bad'"
[ ! -e "$T/45bad" ] && [ ! -e "$T/44bad" ] && pass "  and neither file was written" || fail "an entry was written without the hardening switch"
grep -qw 'earlycon=pl011,mmio32,0x040d0000' <<<"$(cl "" dt)" && pass "dt entries keep the debug-UART earlycon" || fail "dt earlycon"

echo "-- a failed re-run of default leaves the working snippet"
md() {  # md <what fails: gen|check> : make_default with everything but the snippet handling stubbed
  PATH=$T/bin:$PATH run "need_root() { :; }; need_board() { :; }; load_build() { :; }; check_boot_fs() { :; }; verify() { :; }
    systemctl() { :; }; grep() { case \"\$*\" in *sky1-grubenv*) return 0 ;; *) command grep \"\$@\" ;; esac; }
    DEFAULT_SNIPPET='$T/44md'; NETCON_CONF=/nonexistent; HARDENING_CONF=/nonexistent
    gen_cfg() { [ '$1' != gen ] || return 1; sh \"\$DEFAULT_SNIPPET\" > \"\$1\"; }
    check_default_cfg() { [ '$1' != check ] || die 'rejected'; }
    put() { echo \"put \$*\"; exit 3; }
    make_default"
}
echo "working snippet" > "$T/44md"; chmod 755 "$T/44md"
expect_fail "grub-mkconfig fails" "grub-mkconfig failed" md gen
[ "$(cat "$T/44md")" = "working snippet" ] && [ "$(stat -c %a "$T/44md")" = 755 ] && pass "  the snippet that was there is back" || fail "snippet: $(head -c 80 "$T/44md")"
expect_fail "the generated grub.cfg is rejected" "rejected" md check
[ "$(cat "$T/44md")" = "working snippet" ] && pass "  the snippet that was there is back" || fail "snippet: $(head -c 80 "$T/44md")"
rm -f "$T/44md"
expect_fail "with no snippet before" "grub-mkconfig failed" md gen
[ ! -e "$T/44md" ] && pass "  none is left behind" || fail "a new snippet was left"

echo "-- prune keeps a module tree a package owns"
PM=$T/prune; mkdir -p "$PM/lib/modules/7.3.6-sky1" "$PM/lib/modules/7.3.7-sky1" "$PM/lib/modules/7.3.11-sky1" "$PM/boot" "$T/pbin"
echo 7.3.11-sky1 > "$PM/boot/kernel.release"
printf '#!/bin/sh\n[ "$2" = /usr/lib/modules/7.3.7-sky1 ] || { echo "dpkg-query: no path found matching pattern $2" >&2; exit 1; }\necho "orangepi6-kernel-7: $2"\n' > "$T/pbin/dpkg-query"; chmod +x "$T/pbin/dpkg-query"
expect_ok "prune" env PATH="$T/pbin:$PATH" KERNEL_TRACK=7 WORK=/nonexistent bash -c ". '$I'; need_root() { :; }; uname() { echo 7.3.11-sky1; }; MODROOT='$PM'; BOOTDIR='$PM/boot'; prune"
[ ! -e "$PM/lib/modules/7.3.6-sky1" ] && [ -d "$PM/lib/modules/7.3.7-sky1" ] && [ -d "$PM/lib/modules/7.3.11-sky1" ] \
  && grep -q 'kept: 7.3.7-sky1 belongs to the package orangepi6-kernel-7' "$T/out" \
  && pass "  removes an old staged tree, keeps the package's and the running one, and says why" || { fail "prune result: $(ls "$PM/lib/modules")"; sed 's/^/      | /' "$T/out"; }

echo "-- kernel package upgrade: Armbian is the default while the modules are replaced"
PK=$T/pkg; mkdir -p "$PK/share/scripts" "$PK/boot" "$PK/grub.d" "$PK/state" "$PK/bin"
# stand-in install.sh: logs what it is asked; fails the command named in STUB_FAIL
printf '#!/bin/bash\necho "install.sh $* (pkg=$SKY1_PKG track=$KERNEL_TRACK)" >> "%s/log"\n[ "$1" != "${STUB_FAIL:-}" ] || { echo "stub: $1 failed" >&2; exit 1; }\n' "$PK" > "$PK/share/scripts/install.sh"
printf '#!/bin/sh\nexit 0\n' > "$PK/bin/depmod"; chmod +x "$PK/bin/depmod"
for s in prerm postinst; do sed 's/@KREL@/7.3.11-sky1/; s/@TRACK@/7/' "$SRC_REPO/packaging/kernel/$s" > "$PK/$s"; done
mstate() { env PATH="$PK/bin:$PATH" ORANGEPI6_SHARE="$PK/share" ORANGEPI6_BOOT="$PK/boot" ORANGEPI6_GRUBD="$PK/grub.d" ORANGEPI6_STATE="$PK/state" \
  ORANGEPI6_LIB="$PK/lib" "$@"; }
pk() { : > "$PK/log"; mstate "${@:2}" bash "$PK/$1" "${PK_ARGS[@]}"; }
echo 7.3.11-sky1 > "$PK/boot/kernel.release"; : > "$PK/grub.d/44_sky1_default"
PK_ARGS=(upgrade 7.3.12-2027.01.20-1)
expect_ok "prerm upgrade of the default kernel" pk prerm
grep -q '^install.sh undefault' "$PK/log" && [ -f "$PK/state/redefault-after-upgrade" ] && pass "  makes Armbian the default and leaves a note for the new postinst" || fail "prerm upgrade: $(cat "$PK/log")"
rm -f "$PK/state/redefault-after-upgrade"
expect_fail "prerm upgrade when the default cannot be handed back" "could not make Armbian the GRUB default for the upgrade" pk prerm STUB_FAIL=undefault
[ ! -f "$PK/state/redefault-after-upgrade" ] && pass "  stops the upgrade, no note" || fail "note left after a failed undefault"
PK_ARGS=(failed-upgrade 7.3.11-2026.12.11-1)
if pk prerm >/dev/null 2>&1; then fail "  the new version's prerm lets it go on"; else pass "  and the new version's prerm (failed-upgrade) keeps it stopped"; fi
rm -f "$PK/grub.d/44_sky1_default"; PK_ARGS=(upgrade 7.3.12-2027.01.20-1)
expect_ok "prerm upgrade when Sky1 is not the default" pk prerm
! grep -q undefault "$PK/log" && [ ! -f "$PK/state/redefault-after-upgrade" ] && pass "  leaves GRUB alone" || fail "prerm upgrade, not default: $(cat "$PK/log")"
echo 7.3.11-sky1 > "$PK/state/redefault-after-upgrade"; PK_ARGS=(configure 7.3.7-2026.12.04-1)
expect_ok "postinst after such an upgrade, with SKY1_MAKE_DEFAULT=no" pk postinst SKY1_MAKE_DEFAULT=no
grep -q '^install.sh stage (pkg=1 track=7)' "$PK/log" && grep -q '^install.sh default (pkg=1 track=7)' "$PK/log" && [ ! -f "$PK/state/redefault-after-upgrade" ] \
  && pass "  stages the new kernel and makes it the default again (it replaced the default)" || fail "postinst: $(cat "$PK/log")"
expect_ok "postinst with SKY1_MAKE_DEFAULT=no and no note" pk postinst SKY1_MAKE_DEFAULT=no
grep -q '^install.sh stage' "$PK/log" && ! grep -q '^install.sh default' "$PK/log" && pass "  leaves the default alone" || fail "postinst no: $(cat "$PK/log")"
echo 7.3.11-sky1 > "$PK/state/redefault-after-upgrade"
expect_fail "postinst whose stage fails" "stub: stage failed" pk postinst STUB_FAIL=stage
! grep -q '^install.sh default' "$PK/log" && [ -f "$PK/state/redefault-after-upgrade" ] && pass "  leaves Armbian the default and keeps the note for the next configure" || fail "postinst after a failed stage: $(cat "$PK/log")"
PK_ARGS=(abort-upgrade 7.3.12-2027.01.20-1)
expect_ok "postinst abort-upgrade (the upgrade stopped before the new files)" pk postinst
grep -q '^install.sh default' "$PK/log" && [ ! -f "$PK/state/redefault-after-upgrade" ] && pass "  makes the old kernel the default again" || fail "abort-upgrade: $(cat "$PK/log")"
echo 7.3.11-sky1 > "$PK/state/redefault-after-upgrade"; PK_ARGS=(remove)
expect_ok "prerm remove" pk prerm
grep -q '^install.sh undefault' "$PK/log" && [ ! -e "$PK/boot/kernel.release" ] && [ ! -f "$PK/state/redefault-after-upgrade" ] \
  && pass "  hands the default back, empties the boot folder, drops the note" || fail "prerm remove: $(cat "$PK/log")"
done_testing
