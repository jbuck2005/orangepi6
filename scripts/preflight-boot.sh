#!/bin/bash
# Pre-boot check: run it before EVERY reboot into a new or test kernel, and before any reboot during board work.
# It reads what GRUB will boot next (or the entry named with --entry) and checks it against every rule I learned
# the hard way on this board (docs/BOOT-PREFLIGHT.md has the list and where each rule comes from). Each check prints
# PASS, FAIL, WARN or INFO the moment it is done. Any FAIL: exit 1, and with --reboot the board is not rebooted.
#
#   sudo SERIAL_CAPTURE=on scripts/preflight-boot.sh             check the next boot
#   sudo SERIAL_CAPTURE=on scripts/preflight-boot.sh --reboot    check it, and reboot only if everything passed
#   sudo SERIAL_CAPTURE=on scripts/preflight-boot.sh --entry 'Sky1 test (acpi)'   check an entry before arming it
#
#   SERIAL_CAPTURE  required, what the operator sees: "on" (the capture of the debug UART, ttyAMA2 at 115200, is
#                   running and logging; software on the board cannot see it), or "none" (no serial adapter: a
#                   warning, the boot can still go ahead but a hang leaves no trace)
#   NETCONSOLE      optional: "none" when there is no log host (a warning instead of a failure)
#
# Nothing here changes GRUB or the boot. It only records: this report in /var/log/sky1-preflight/, a one-line
# verdict in the kernel log (so it reaches the serial capture and netconsole), and the running kernel's version in
# /var/lib/sky1/preflight/booted-kernels once it has been up 120 s (the list of kernels known to boot here).
set -uo pipefail
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck disable=SC1091
. "$HERE/lib-preflight.sh"
# shellcheck disable=SC1091
. "$HERE/lib-grubcfg.sh"
# board_problem (the non-Plus check) without the build settings: lib-guard.sh needs nothing else for it
# shellcheck disable=SC1091
. "$HERE/lib-guard.sh"

# Test hooks (tests/test-preflight-boot.sh): another root for every file, and stand-ins for what only a live board has.
RD=${SKY1_PF_ROOTDIR:-}
CFG=${SKY1_PF_GRUB_CFG:-$RD/boot/grub/grub.cfg}
ENV_FILE=${SKY1_PF_GRUBENV:-$RD/boot/grub/grubenv}
STATE=${SKY1_PF_STATE:-$RD/var/lib/sky1/preflight}
LOGDIR=${SKY1_PF_LOGDIR:-$RD/var/log/sky1-preflight}
SYSTEM=${SKY1_PF_SYSTEM:-1}   # 0: skip what needs the live board (processes, services, debconf, sync, kernel log)

ENTRY_ARG="" REBOOT=0
while [ $# -gt 0 ]; do
  case "$1" in
    --entry) ENTRY_ARG=${2:?--entry needs a GRUB entry title, id or number}; shift 2 ;;
    --reboot) REBOOT=1; shift ;;
    -h|--help) sed -n '2,20p' "$0"; exit 0 ;;
    *) echo "usage: $0 [--entry <GRUB entry>] [--reboot]" >&2; exit 2 ;;
  esac
done
if [ "$SYSTEM" = 1 ] && [ "$(id -u)" != 0 ]; then echo "run with sudo (it reads the initrd, debconf and grubenv)" >&2; exit 2; fi

echo "== boot preflight, $(date '+%Y-%m-%d %H:%M:%S %Z'), running $(uname -r)"

# ---- helpers ----
root_uuid()   { [ -n "${SKY1_PF_ROOT_UUID:-}" ] && { echo "$SKY1_PF_ROOT_UUID"; return; }; findmnt -no UUID / 2>/dev/null; }
boot_uuid()   { [ -n "${SKY1_PF_BOOT_UUID:-}" ] && { echo "$SKY1_PF_BOOT_UUID"; return; }; findmnt -no UUID /boot 2>/dev/null; }
root_fstype() { [ -n "${SKY1_PF_ROOT_FSTYPE:-}" ] && { echo "$SKY1_PF_ROOT_FSTYPE"; return; }; findmnt -no FSTYPE / 2>/dev/null; }
uptime_s()    { [ -n "${SKY1_PF_UPTIME:-}" ] && { echo "$SKY1_PF_UPTIME"; return; }; cut -d. -f1 /proc/uptime; }
proc_version() { [ -n "${SKY1_PF_PROC_VERSION:-}" ] && { echo "$SKY1_PF_PROC_VERSION"; return; }; cat /proc/version; }

# resolve <grub path> <search uuid>: where GRUB's path is in this system's tree.
resolve() {
  local p=$1 u=$2
  case "$p" in /*) ;; *) return 1 ;; esac
  if [ -z "$u" ] || [ "$u" = "$(root_uuid)" ]; then echo "$RD$p"
  elif [ -n "$(boot_uuid)" ] && [ "$u" = "$(boot_uuid)" ]; then echo "$RD/boot$p"
  else return 1; fi
}

# pick_banner: from every "Linux version ..." string in an image, the real banner. An Image also holds the banner's
# template from init/version.c ("... # SMP PREEMPT", no build number or date), often first; /proc/version is the
# one with "#<number>" and the build date.
pick_banner() {
  local all; all=$(LC_ALL=C grep -ao 'Linux version [0-9][^[:cntrl:]]*' 2>/dev/null)
  [ -n "$all" ] || return 1
  grep -m1 ' #[0-9]' <<<"$all" || head -n1 <<<"$all"
}
# image_banner <kernel file>: the "Linux version ..." line compiled into it, from a plain arm64 Image or from a
# gzip, zstd or xz payload inside it (Armbian's vmlinuz files are compressed).
image_banner() {
  local f=$1 b off magic dec
  b=$(pick_banner < "$f")
  if [ -n "$b" ]; then echo "$b"; return 0; fi
  for magic in '\x1f\x8b\x08' '\x28\xb5\x2f\xfd' '\xfd\x37\x7a\x58\x5a\x00'; do
    case $magic in '\x1f'*) dec="gzip -dc" ;; '\x28'*) dec="zstd -dcq" ;; *) dec="xz -dcq" ;; esac
    command -v "${dec%% *}" >/dev/null || continue
    for off in $(LC_ALL=C grep -obUaP "$magic" "$f" 2>/dev/null | cut -d: -f1 | head -5); do
      b=$(tail -c +"$((off + 1))" "$f" | $dec 2>/dev/null | pick_banner)
      if [ -n "$b" ]; then echo "$b"; return 0; fi
    done
  done
  return 1
}
banner_release() { awk '{print $3}' <<<"$1"; }
trim() { sed 's/[[:space:]]*$//' <<<"$1"; }

# Kernels seen booting on this board: this preflight's own record, the running kernel, the bench loggers' per-boot
# kernel logs, and a persistent journal if there is one. Each source may be missing or empty (the journal search
# exits 1 when the runtime journal no longer holds the boot's "Linux version" line), so none of them may fail the
# list: under pipefail one empty source would hide the kernels the others found.
known_kernels() {
  {
    cat "$STATE/booted-kernels" 2>/dev/null || true
    proc_version || true
    if [ "$SYSTEM" = 1 ]; then
      grep -ah -m1 -o 'Linux version .*' "$RD"/var/log/opi6-bench/boots/*/dmesg-*.log 2>/dev/null || true
      timeout 20 journalctl -k -q -o cat --no-pager -g '^Linux version' 2>/dev/null || true
    fi
  } | sed 's/[[:space:]]*$//' | sort -u
}
# Read the whole list before matching: grep -q stops at the first match, and a writer cut off by that would fail
# the pipeline under pipefail.
is_known() {
  local list
  [ -n "$1" ] || return 1
  list=$(known_kernels)
  grep -qxF -- "$(trim "$1")" <<<"$list"
}
is_packaged() { [ "$SYSTEM" = 1 ] && dpkg -S "${1#"$RD"}" >/dev/null 2>&1; }

# The entry GRUB boots when next_entry is empty: GRUB_DEFAULT, or this repository's "Sky1 (acpi)" default with its
# fallback, which sets default itself unless the last default boot failed (sky1_failed=1).
default_selector() {
  local gd
  if grep -q 'set default="Sky1 (acpi)"' "$CFG" 2>/dev/null && [ "$(grubenv_get "$ENV_FILE" sky1_failed)" != 1 ]; then
    if [ "$(grubenv_get "$ENV_FILE" sky1_pending)" = 1 ]; then echo 0; else echo "Sky1 (acpi)"; fi
    return
  fi
  gd=$(sed -n 's/^GRUB_DEFAULT=//p' "$RD/etc/default/grub" 2>/dev/null | tail -1 | tr -d "\"'")
  case "$gd" in
    saved) gd=$(grubenv_get "$ENV_FILE" saved_entry); echo "${gd:-0}" ;;
    "") echo 0 ;;
    *) echo "$gd" ;;
  esac
}

# entry_field <entry line> <n>: field n of a grubcfg_entries line (1 = "E").
entry_field() { awk -F'\t' -v n="$2" '{print $n}' <<<"$1"; }

# proven_fallback <entry line>: when that entry is this repository's "Sky1 (acpi)" default with its automatic fallback
# in grub.cfg (sky1_pending marks each boot, an unconfirmed one sets sky1_failed and GRUB boots entry 0), and entry 0's
# kernel has booted on this board, print entry 0's title. Otherwise fail.
proven_fallback() {
  local z zk zb
  [ "$(entry_field "$1" 3)" = "Sky1 (acpi)" ] || return 1
  grep -q 'set fallback=0' "$CFG" && grep -q 'set sky1_failed=1' "$CFG" && grep -q 'save_env sky1_pending' "$CFG" || return 1
  [ "$(grubenv_get "$ENV_FILE" sky1_failed)" != 1 ] || return 1
  z=$(grubcfg_find "$CFG" 0); [ -n "$z" ] || return 1
  zk=$(resolve "$(entry_field "$z" 6)" "$(entry_field "$z" 5)") || return 1
  [ -s "$zk" ] && zb=$(image_banner "$zk") && is_known "$zb" || return 1
  entry_field "$z" 3
}

# ---- 1. what boots next ----
pf_section "what GRUB boots next"
[ -f "$CFG" ] && pf PASS "grub.cfg $CFG" || { pf FAIL "no $CFG"; pf_result boot; exit 1; }
if command -v grub-script-check >/dev/null; then
  if grub-script-check "$CFG" >/dev/null 2>&1; then pf PASS "grub.cfg syntax (grub-script-check)"; else pf FAIL "grub-script-check rejects $CFG"; fi
else pf INFO "grub-script-check not installed; grub.cfg syntax not checked"; fi
if [ -f "$ENV_FILE" ] && head -c 24 "$ENV_FILE" | grep >/dev/null '^# GRUB Environment Block'; then
  sz=$(stat -c %s "$ENV_FILE")
  [ "$sz" = 1024 ] && pf PASS "grubenv is a 1024-byte GRUB environment block" || pf FAIL "grubenv is $sz bytes, not 1024 (GRUB may ignore it)"
else pf FAIL "grubenv $ENV_FILE missing or not a GRUB environment block"; fi

NEXT=$(grubenv_get "$ENV_FILE" next_entry)
DEF=$(default_selector)
if [ -n "$ENTRY_ARG" ]; then
  PENDING=$ENTRY_ARG
  if [ "$NEXT" = "$ENTRY_ARG" ]; then ONESHOT=1; pf PASS "checking '$ENTRY_ARG', armed as the one-time next boot (next_entry)"
  else ONESHOT=1; pf INFO "checking '$ENTRY_ARG' as a planned one-time boot (not armed yet; next_entry='${NEXT}')"
    [ "$REBOOT" = 0 ] || pf FAIL "--reboot with --entry: '$ENTRY_ARG' is not armed (next_entry='${NEXT}'); arm it first"
  fi
elif [ -n "$NEXT" ]; then PENDING=$NEXT; ONESHOT=1; pf INFO "next boot: one-time entry '$NEXT' (next_entry)"
else PENDING=$DEF; ONESHOT=0; pf INFO "next boot: the default entry '$DEF' (no one-time entry armed)"; fi
[ "$(grubenv_get "$ENV_FILE" sky1_pending)" != 1 ] || pf WARN "sky1_pending=1: the last default Sky1 boot was never confirmed; GRUB will treat it as failed and boot Armbian"

mapfile -t M < <(grubcfg_find "$CFG" "$PENDING")
if [ "${#M[@]}" = 1 ]; then E=${M[0]}; pf PASS "entry '$PENDING' found once: '$(entry_field "$E" 3)'"
else pf FAIL "entry '$PENDING' matches ${#M[@]} entries in grub.cfg (needs exactly 1)"; pf_result boot; exit 1; fi
mapfile -t MD < <(grubcfg_find "$CFG" "$DEF")
RET=""; [ "${#MD[@]}" = 1 ] && RET=${MD[0]}
if [ "$ONESHOT" = 0 ] && grep -q 'set default="Sky1 (acpi)"' "$CFG" && [ "$(entry_field "$E" 3)" = "Sky1 (acpi)" ]; then
  # the default is the Sky1 entry; when it fails, GRUB's fallback is entry 0
  mapfile -t MD < <(grubcfg_find "$CFG" 0); RET=""; [ "${#MD[@]}" = 1 ] && RET=${MD[0]}
fi
[ -n "$RET" ] && pf PASS "way back if this boot fails: '$(entry_field "$RET" 3)'" || pf FAIL "the default/fallback entry '$DEF' is not exactly one entry in grub.cfg"

UUID=$(entry_field "$E" 5); KPATH=$(entry_field "$E" 6); ARGS=$(entry_field "$E" 7); IPATH=$(entry_field "$E" 8); DTB=$(entry_field "$E" 9)

# ---- 2. kernel, modules, initrd ----
pf_section "kernel, modules and initrd of '$(entry_field "$E" 3)'"
KFILE="" KREL="" BANNER=""
if [ -z "$KPATH" ]; then pf FAIL "the entry has no linux line"
elif ! KFILE=$(resolve "$KPATH" "$UUID"); then pf FAIL "kernel $KPATH is on filesystem '$UUID', which is neither / nor /boot here"
elif [ ! -s "$KFILE" ]; then pf FAIL "kernel $KFILE missing or empty"
else
  pf PASS "kernel $KFILE ($(stat -c %s "$KFILE") bytes)"
  if BANNER=$(image_banner "$KFILE"); then KREL=$(banner_release "$BANNER"); pf PASS "kernel says: $BANNER"
  else
    KREL=${KFILE##*/vmlinuz-}; [ "$KREL" != "$KFILE" ] || KREL=$(cat "${KFILE%/*}/kernel.release" 2>/dev/null)
    pf WARN "no version string found in $KFILE; release taken from the file name: ${KREL:-unknown}"
  fi
fi
MODDIR=$RD/lib/modules/$KREL
if [ -n "$KREL" ] && [ -s "$MODDIR/modules.dep" ] && [ -s "$MODDIR/modules.builtin" ]; then pf PASS "modules for $KREL in /lib/modules/$KREL"
else pf FAIL "no module tree for '${KREL:-?}' (/lib/modules/${KREL:-?}/modules.dep and modules.builtin)"; fi

builtin() { grep -qE "/$1\.ko$" "$MODDIR/modules.builtin" 2>/dev/null; }
INITRD_LIST=""
if [ -z "$IPATH" ]; then pf FAIL "the entry has no initrd line"
else
  # only the first initrd file can be checked as an initramfs; extra ones (microcode) are listed
  IFILE=$(resolve "${IPATH%% *}" "$UUID") || IFILE=""
  if [ -z "$IFILE" ] || [ ! -s "$IFILE" ]; then pf FAIL "initrd ${IPATH%% *} missing or empty"
  # lsinitramfs can exit non-zero after listing a whole archive (it looks for more after the end); the listing counts
  elif INITRD_LIST=$(lsinitramfs "$IFILE" 2>/dev/null); [ -z "$INITRD_LIST" ]; then pf FAIL "lsinitramfs cannot read $IFILE"
  else
    pf PASS "initrd $IFILE ($(stat -c %s "$IFILE") bytes, $(wc -l <<<"$INITRD_LIST") files)"
    if grep -qE "^(usr/)?lib/modules/$KREL/" <<<"$INITRD_LIST"; then pf PASS "initrd has modules for $KREL"
    else pf FAIL "initrd has no lib/modules/$KREL: it was made for another kernel"; fi
  fi
fi
# need_mod <module>: built into the kernel, or in the initrd
need_mod() {
  local m=$1 alt=${1//-/_}
  if builtin "$m" || builtin "$alt"; then pf PASS "$m built into $KREL"
  elif grep -qE "/($m|$alt)\.ko(\.(zst|xz|gz))?$" <<<"$INITRD_LIST"; then pf PASS "$m in the initrd"
  else pf FAIL "$m is neither built into $KREL nor in the initrd: the root disk cannot be found"; fi
}
need_mod nvme-core
need_mod nvme
FST=$(root_fstype)
case "$FST" in
  ext4|xfs|btrfs|f2fs) need_mod "$FST" ;;
  *) pf WARN "root filesystem type '${FST:-unknown}': its driver is not checked" ;;
esac

# device tree or ACPI. The Plus device tree is wrong for this board (other network chips, other PCIe lanes).
if grep -qi 'orangepi-6-plus' <<<"$KPATH $ARGS $DTB"; then pf FAIL "the entry uses the Orange Pi 6 Plus device tree; this board is the non-Plus"
elif [ -n "$DTB" ]; then
  DFILE=$(resolve "$DTB" "$UUID") || DFILE=""
  if [ "${DTB##*/}" != sky1-orangepi-6.dtb ]; then pf FAIL "device tree ${DTB##*/} is not sky1-orangepi-6.dtb"
  elif [ -z "$DFILE" ] || [ ! -s "$DFILE" ]; then pf FAIL "device tree $DTB missing"
  elif command -v dtc >/dev/null && ! dtc -q -I dtb -O dts "$DFILE" 2>/dev/null | grep >/dev/null 'model = "Orange Pi 6";'; then pf FAIL "device tree $DFILE does not say model \"Orange Pi 6\""
  else pf PASS "device tree $DTB (non-Plus)"; fi
  [ "$(pf_param_value "$ARGS" acpi)" = off ] && pf PASS "acpi=off with the device tree" || pf FAIL "device tree loaded without acpi=off: the kernel would mix ACPI and DT"
else
  [ "$(pf_param_value "$ARGS" acpi)" != off ] && pf PASS "ACPI boot (no device tree in the entry)" || pf FAIL "acpi=off without a device tree: the kernel would have no hardware description"
fi
if grep -qi 'orangepi-6-plus' "$CFG"; then pf FAIL "grub.cfg mentions the Plus device tree somewhere: $(grep -i -m1 'orangepi-6-plus' "$CFG" | sed 's/^[[:space:]]*//')"; fi
if why=$(board_problem); then pf PASS "board: Orange Pi 6 (non-Plus)"; else pf FAIL "board: $why"; fi
CONF=""; for c in "$RD/boot/config-$KREL" ${KFILE:+"$(dirname "$KFILE")/config"}; do [ -f "$c" ] && { CONF=$c; break; }; done
if [ -n "$CONF" ] && [ "$(pf_config_value "$CONF" EFI_VARS_PSTORE)" = y ]; then
  pf WARN "$KREL has EFI_VARS_PSTORE=y: efi=noruntime is the only thing keeping crash dumps out of the SPI flash"
fi

# ---- 3. command line ----
pf_section "kernel command line"
pf INFO "cmdline: $ARGS"
for p in $PF_CMDLINE_REQUIRED; do
  pf_has_param "$ARGS" "$p" && pf PASS "has $p" || pf FAIL "missing $p"
done
RU=$(pf_param_value "$ARGS" root)
case "$RU" in
  "UUID=$(root_uuid)") pf PASS "root=UUID= is this system's root filesystem" ;;
  UUID=*) pf FAIL "root=$RU is not this root filesystem (UUID=$(root_uuid))" ;;
  "") pf FAIL "no root= parameter" ;;
  *) pf WARN "root=$RU is not by UUID (device names can change between kernels)" ;;
esac
[ "$(grep -o 'root=' <<<"$ARGS" | wc -l)" -le 1 ] || pf FAIL "more than one root= parameter"
case "$KREL" in
  *cix-p1*) for p in $PF_CMDLINE_CIXP1; do pf_has_param "$ARGS" "$p" && pf PASS "has $p (Armbian cix-p1 family command line)" || pf FAIL "missing $p (Armbian cix-p1.conf sets it; copy the family's whole command line)"; done ;;
  *-sky1*)  for p in $PF_CMDLINE_SKY1; do pf_has_param "$ARGS" "$p" && pf PASS "has $p (NVMe probe retry)" || pf FAIL "missing $p (the initramfs NVMe probe retry needs it)"; done ;;
esac
# serial evidence: the debug UART as the primary console, and the early console kept until it registers
LC=$(pf_last_console "$ARGS"); EC=$(pf_param_value "$ARGS" earlycon)
if [ "$ONESHOT" = 1 ]; then sev=FAIL; else sev=WARN; fi
[ "$LC" = "$PF_SERIAL_CONSOLE" ] && pf PASS "the last console= is ttyAMA2,115200 (serial is /dev/console)" \
  || pf "$sev" "the last console= is '${LC:-none}', not $PF_SERIAL_CONSOLE: put console=tty1 (or tty0) BEFORE console=ttyAMA2,115200, or the serial log goes quiet once the screen console registers"
if [ -z "$EC" ] && ! pf_has_param "$ARGS" earlycon; then pf "$sev" "no earlycon: nothing reaches the serial capture before the UART driver probes (add $PF_EARLYCON)"
elif [ "earlycon=$EC" != "$PF_EARLYCON" ]; then pf WARN "earlycon=${EC:-(bare)} is not $PF_EARLYCON (a bare earlycon prints nothing in ACPI mode: no SPCR table)"
else pf PASS "has $PF_EARLYCON"; fi
pf_has_param "$ARGS" keep_bootcon && pf PASS "has keep_bootcon (the early console stays after the real consoles register)" \
  || pf "$sev" "missing keep_bootcon: the early serial console is dropped the moment another console registers (silent from 0.02 s on 2026-12-03)"
pf_has_param "$ARGS" console=ttyAMA0,115200 && pf WARN "console=ttyAMA0 is not this board's debug UART (ttyAMA2); harmless only if ttyAMA2 is there too"
PV=$(pf_param_value "$ARGS" panic)
case "$PV" in
  ""|0) pf WARN "panic=${PV:-unset}: a panic stops the board instead of rebooting to the way back (fine with someone at the screen or serial)" ;;
  *) pf PASS "panic=$PV: a panic reboots, and the next boot is the way back" ;;
esac
if [ "$ONESHOT" = 1 ] && { pf_has_param "$ARGS" quiet || [ -n "$(pf_param_value "$ARGS" loglevel)" ]; }; then
  pf WARN "quiet or loglevel= on a test boot: the serial capture will miss most of what happens"
fi
# compare with the entry that is known to boot: everything it has (except debug and console noise) must stay
if [ -n "$RET" ]; then
  RARGS=$(entry_field "$RET" 7); miss=""
  for w in $RARGS; do
    [[ "$w" =~ $PF_CMDLINE_FREE ]] && continue
    pf_has_param "$ARGS" "$w" || miss+=" $w"
  done
  if [ -z "$miss" ]; then pf PASS "keeps every parameter of the way-back entry '$(entry_field "$RET" 3)'"
  else pf WARN "drops parameters the way-back entry '$(entry_field "$RET" 3)' has:$miss"; fi
  extra=""; for w in $ARGS; do pf_has_param "$RARGS" "$w" || extra+=" $w"; done
  [ -z "$extra" ] || pf INFO "adds (compared with the way back):$extra"
fi

# ---- 4. the way back ----
pf_section "first boot and the way back"
if grep -q 'next_entry' "$CFG"; then pf PASS "grub.cfg clears next_entry when it uses it (a one-time boot stays one-time)"
else pf FAIL "grub.cfg has no next_entry handling: a one-time boot would not be one-time"; fi
if [ "$ONESHOT" = 1 ]; then
  pf PASS "a one-time boot; the default stays '$(entry_field "${RET:-}" 3)'"
elif is_known "$BANNER"; then
  pf PASS "the default kernel has booted on this board before"
elif grep -q 'set fallback=0' "$CFG" && grep -q 'set sky1_failed=1' "$CFG" && [ "$(entry_field "$E" 3)" = "Sky1 (acpi)" ]; then
  pf WARN "the default kernel has not booted here before; the Sky1 default's automatic fallback to Armbian covers it (a one-time boot first is better: sudo scripts/install.sh arm acpi)"
else
  pf FAIL "a kernel that has not booted on this board is the default boot. Boot it once first with a one-time entry (sudo scripts/install.sh arm acpi, or grub-reboot) and keep the default on a known kernel"
fi
if [ -n "$RET" ]; then
  RK=$(resolve "$(entry_field "$RET" 6)" "$(entry_field "$RET" 5)") || RK=""
  RB=""; [ -n "$RK" ] && [ -s "$RK" ] && RB=$(image_banner "$RK")
  if [ "$(entry_field "$RET" 2)" = "$(entry_field "$E" 2)" ]; then
    [ "$ONESHOT" = 1 ] && pf FAIL "the one-time entry is also the default: there is no way back"
  elif [ -z "$RK" ] || [ ! -s "$RK" ]; then pf FAIL "the way-back kernel $(entry_field "$RET" 6) is missing"
  elif is_known "$RB"; then pf PASS "the way-back kernel ($(banner_release "$RB")) has booted on this board"
  elif is_packaged "$RK"; then pf WARN "the way-back kernel ${RK#"$RD"} is a distribution package not yet seen booting by this check"
  elif fb=$(proven_fallback "$RET"); then
    # install.sh stage replaces /boot/sky1, so after staging a test kernel the Sky1 default runs it too. The way back
    # is then two steps: the Sky1 default, and if that boot never comes up, GRUB's own fallback to a known kernel.
    pf WARN "the way-back kernel ${RK#"$RD"} (${RB:-no version}) has not booted here, but its entry falls back to '$fb', which has: a hang costs up to two resets"
  else pf FAIL "the way-back kernel ${RK#"$RD"} (${RB:-no version}) has not been seen booting on this board, and nothing proven is behind it"; fi
  RA=$(entry_field "$RET" 7)
  pf_has_param "$RA" clk_ignore_unused || case "$(banner_release "$RB")" in *-sky1*|*cix*) pf FAIL "the way-back entry lacks clk_ignore_unused" ;; esac
fi

# UEFI variables (docs/UEFI-NVRAM.md): every entry, the fallbacks included, keeps runtime services off.
noefi=$(grubcfg_entries "$CFG" | awk -F'\t' '$6 != "" && (" " $7 " ") !~ / efi=noruntime / {print $3}' | paste -sd, -)
[ -z "$noefi" ] && pf PASS "every GRUB entry has efi=noruntime" || pf FAIL "GRUB entries without efi=noruntime (they can write UEFI variables): $noefi"
if [ "$SYSTEM" = 1 ]; then
  if dpkg -s grub-efi-arm64 >/dev/null 2>&1; then
    nv=$(debconf-show grub-efi-arm64 2>/dev/null | sed -n 's/^[* ]*grub2\/update_nvram: //p')
    [ "$nv" = false ] && pf PASS "GRUB package upgrades write no UEFI variables (grub2/update_nvram false)" \
      || pf FAIL "grub2/update_nvram is '${nv:-unset}': GRUB upgrades rewrite boot entries in the SPI flash (INSTALL.md, stop GRUB writing UEFI variables)"
  else pf INFO "grub-efi-arm64 is not installed; update_nvram not checked"; fi
fi

# ---- 5. logging ----
pf_section "logging: serial capture and netconsole"
case "${SERIAL_CAPTURE:-}" in
  on) pf PASS "serial capture of ttyAMA2 running (operator)" ;;
  none) pf WARN "no serial capture: a boot that hangs leaves nothing to read" ;;
  *) pf FAIL "SERIAL_CAPTURE not set: start the serial capture, check it logs, then run with SERIAL_CAPTURE=on" ;;
esac
if [ "$SYSTEM" = 1 ]; then
  svc=""; for u in sky1-netcon opi6-netcon; do systemctl is-enabled -q "$u" 2>/dev/null && svc+=" $u"; done
  live=0; for c in /sys/kernel/config/netconsole/*/enabled; do [ "$(cat "$c" 2>/dev/null)" = 1 ] && live=1; done
  if [ -n "$svc" ] && [ "$live" = 1 ]; then pf PASS "netconsole: enabled at boot ($svc ) and sending now"
  elif [ "${NETCONSOLE:-}" = none ]; then pf WARN "netconsole off (NETCONSOLE=none)"
  elif [ -n "$svc" ]; then pf FAIL "netconsole service enabled ($svc ) but no target is sending now"
  else pf FAIL "no netconsole service enabled (sky1-netcon or opi6-netcon); NETCONSOLE=none if there is no log host"; fi
fi
if [ -n "$KREL" ] && [ -d "$MODDIR" ]; then
  if builtin netconsole || [ -n "$(find "$MODDIR" -name 'netconsole.ko*' -print -quit 2>/dev/null)" ]; then pf PASS "$KREL has netconsole"
  else pf WARN "$KREL has no netconsole: only the serial capture will see this boot"; fi
fi

# ---- 6. the board right now ----
pf_section "the board right now"
UP=$(uptime_s)
[ "$UP" -ge 120 ] && pf PASS "up ${UP} s (120 s or more: no quick reboot cycle)" || pf FAIL "up only ${UP} s: wait until 120 s (quick reboots hung the firmware once, 2026-12-01)"
if [ -f "$RD/var/lib/sky1/reboot-cycle.conf" ]; then pf FAIL "a reboot cycle is running (tools/reboot-cycle.sh); stop it first: sudo tools/reboot-cycle.sh stop"
else pf PASS "no reboot cycle running"; fi
if [ "$SYSTEM" = 1 ]; then
  busy=$(pgrep -a -x 'make|cc1|cc1plus|ld|dpkg|apt|apt-get|mkinitramfs|stress-ng' 2>/dev/null | head -3 | paste -sd';' -)
  [ -z "$busy" ] && pf PASS "no build, package install or stress run in progress" || pf FAIL "still running (a reboot would kill it mid-run): $busy"
  sync; dirty=$(awk '/^Dirty:/ {print $2}' /proc/meminfo)
  [ "${dirty:-0}" -lt 10240 ] && pf PASS "sync done (${dirty} kB dirty)" || pf WARN "sync done but ${dirty} kB still dirty; wait and sync again"
  # the SMBIOS version string says nothing useful ("v1.0_for_opi6_linux"); the release date tells the builds apart
  bdate=$(cat /sys/class/dmi/id/bios_date 2>/dev/null); [ -n "$bdate" ] || bdate=$(dmidecode -s bios-release-date 2>/dev/null)
  case "$bdate" in 11/18/2026) pf PASS "firmware dated $bdate (20261118)" ;; *) pf WARN "firmware dated '${bdate:-unknown}', not 11/18/2026 (20261118, the tested firmware)" ;; esac
  np=$(find /sys/fs/pstore -type f 2>/dev/null | wc -l)
  [ "$np" = 0 ] || pf INFO "pstore holds $np crash records from an earlier boot; save them before rebooting"
fi
pf INFO "reminder: never cut power during POST; if the firmware hangs, wait at least a minute and note the last [UEFI] line"
pf INFO "reminder: the first boot of a new kernel is watched to the login prompt, and kept up 120 s or more"

# ---- verdict ----
pf_result boot; rc=$?
# record the running kernel as one that boots here (it has been up 120 s)
if [ "$UP" -ge 120 ] && { [ "$SYSTEM" = 1 ] || [ -n "${SKY1_PF_STATE:-}" ]; }; then
  mkdir -p "$STATE" 2>/dev/null && { known_kernels > "$STATE/booted-kernels.new" 2>/dev/null; mv -f "$STATE/booted-kernels.new" "$STATE/booted-kernels"; } 2>/dev/null
  rm -f "$STATE/booted-kernels.new" 2>/dev/null
fi
v="PASS"; [ "$rc" = 0 ] || v="FAIL"
if [ "$SYSTEM" = 1 ]; then
  # the report holds the root UUID: root and adm only
  ( umask 027; mkdir -p "$LOGDIR" && printf '%s' "$PF_REPORT" > "$LOGDIR/boot-$(date +%Y%m%d-%H%M%S).txt" ) 2>/dev/null
  echo "<5>sky1-preflight: boot $v entry='$(entry_field "$E" 3)' kernel=${KREL:-?} fails=$PF_FAILS warns=$PF_WARNS" > /dev/kmsg 2>/dev/null
fi
if [ "$REBOOT" = 1 ]; then
  if [ "$rc" != 0 ]; then echo "== NOT rebooting: fix the failures above and run this again"; exit 1; fi
  echo "== all checks passed; rebooting now ($(date '+%H:%M:%S %Z')) into '$(entry_field "$E" 3)'"
  sync; sleep 2; sync
  exec systemctl reboot
fi
exit "$rc"
