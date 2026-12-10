# shellcheck shell=bash disable=SC2034  # sourced: the PF_CMDLINE_* lists are used by preflight-boot.sh
# Shared parts of the pre-boot and pre-build checks (scripts/preflight-boot.sh, scripts/preflight-build.sh,
# docs/BOOT-PREFLIGHT.md). Every check prints one line the moment it is done, PASS, FAIL, WARN or INFO, numbered,
# so a run shows its progress live. Any FAIL makes the run fail; WARN never does.
#
# The rules here come from mistakes I made on this board. Each rule names where it came from, so nobody drops it
# as "probably not needed".

PF_FAILS=0 PF_WARNS=0 PF_N=0 PF_REPORT=""
# pf_mask: IPv4 addresses and MAC addresses out of a line (command lines can carry netconsole= or ip= with the
# board's and the log host's addresses; reports get posted).
pf_mask() {
  sed -E 's/(^|[^0-9.])([0-9]{1,3}\.){3}[0-9]{1,3}([^0-9.]|$)/\1<ip>\3/g; s/[0-9a-fA-F]{2}(:[0-9a-fA-F]{2}){5}/<mac>/g'
}
# pf <PASS|FAIL|WARN|INFO> <text>: print and record one result.
pf() {
  local st=$1; shift
  set -- "$(pf_mask <<<"$*")"
  PF_N=$((PF_N + 1))
  case "$st" in FAIL) PF_FAILS=$((PF_FAILS + 1)) ;; WARN) PF_WARNS=$((PF_WARNS + 1)) ;; esac
  printf '[%02d] %-4s %s\n' "$PF_N" "$st" "$*"
  PF_REPORT+=$(printf '[%02d] %-4s %s' "$PF_N" "$st" "$*")$'\n'
  return 0
}
# pf_section <title>: a heading, so a long run reads in groups.
pf_section() { printf -- '-- %s\n' "$*"; PF_REPORT+="-- $*"$'\n'; }
# pf_result <what>: the summary line; returns 1 when anything failed.
pf_result() {
  local r=PASS
  [ "$PF_FAILS" = 0 ] || r="FAIL ($PF_FAILS failed)"
  printf '== %s PREFLIGHT %s, %s warning(s), %s checks\n' "$1" "$r" "$PF_WARNS" "$PF_N"
  PF_REPORT+="== $1 PREFLIGHT $r, $PF_WARNS warning(s), $PF_N checks"$'\n'
  [ "$PF_FAILS" = 0 ]
}

# ---- kernel config ----
# Symbols every kernel this repository builds must have after 02-fetch-patch.sh configured it. "y" = built in,
# "my" = module or built in, "n" = must be off. Why each one:
#   ARCH_CIX ... PINCTRL_SKY1, CLK_SKY1_ACPI, CIX_MBOX, ARM_SCMI_*: the SoC, its clocks and its firmware mailbox in
#       ACPI mode; without them nothing past the CPUs works.
#   PCI_SKY1, PCIE_CADENCE_HOST, PHY_CIX_PCIE, BLK_DEV_NVME, NVME_CORE, EXT4_FS: the root disk, built in so the
#       boot never depends on the initramfs finding a module (install.sh verify checks the same in modules.builtin).
#   PCIEAER: the AER storm guard patches hook into it (2026-11-19 silent resets).
#   NVME_HWMON: the SSD temperature for the bench loggers (the NV3 needs cooling; 82 C in a closed case).
#   PSTORE_RAM, NETCONSOLE, NETCONSOLE_DYNAMIC, CONFIGFS_FS: crash records and the network kernel log; a test boot
#       that dies must leave evidence (sky1-netcon.service needs the dynamic configfs targets).
#   SERIAL_AMBA_PL011(_CONSOLE): the debug UART (ttyAMA2) is the serial capture.
#   BLK_DEV_INITRD: the boot logger and the NVMe probe retry run in the initramfs.
#   RTC_DRV_RX8900: the board's clock (no network time at early boot).
#   DRM_PANTHOR, ARMCHINA_NPU, ACPI_CPPC_CPUFREQ: GPU, NPU and CPU clocks.
#   EFI_VARS_PSTORE, EFI_CAPSULE_LOADER: off, they write the single-copy SPI flash (docs/UEFI-NVRAM.md).
PF_CONFIG_ALL="
y ARCH_CIX
y ACPI
y ARM_SCMI_PROTOCOL
y ARM_SCMI_TRANSPORT_MAILBOX
y MAILBOX
y CIX_MBOX
y CLK_SKY1_ACPI
y CIX_ACPI_RESOURCE_LOOKUP
y SKY1_PDC
y RESET_SKY1
y PINCTRL_SKY1
y ARM_SMMU_V3
y PCI_SKY1
y PCIE_CADENCE_HOST
y PHY_CIX_PCIE
y PCIEAER
y BLK_DEV_NVME
y NVME_CORE
y NVME_HWMON
y EXT4_FS
y BLK_DEV_INITRD
y SERIAL_AMBA_PL011
y SERIAL_AMBA_PL011_CONSOLE
y PSTORE_RAM
y NETCONSOLE
y NETCONSOLE_DYNAMIC
y CONFIGFS_FS
y RTC_DRV_RX8900
my DRM_PANTHOR
my ARMCHINA_NPU
my ACPI_CPPC_CPUFREQ
n EFI_VARS_PSTORE
n EFI_CAPSULE_LOADER
"
# 7.3 builds the display drivers in, so the HDMI console is up from boot (kernel.conf KCONFIG_EXTRA).
PF_CONFIG_7="
y DRM_CIX
y DRM_TRILIN_DP_CIX
"

# pf_config_rules <track> <nic driver>: the rules for one build, one "want SYMBOL" per line.
pf_config_rules() {
  printf '%s\n' "$PF_CONFIG_ALL"
  [ "$1" != 7 ] || printf '%s\n' "$PF_CONFIG_7"
  case "${2:-r8169}" in
    r8125) printf 'y R8125\n' ;;
    *) printf 'y R8169\n' ;;
  esac
}

# pf_config_value <.config> <SYMBOL>: y, m, a string, or n (not set or missing).
pf_config_value() {
  local v
  v=$(sed -n "s/^CONFIG_$2=//p" "$1" | tail -1)
  echo "${v:-n}"
}

# pf_check_config <.config> <track> <nic driver>: one result line per rule group; prints each bad symbol.
# Returns 1 if any rule failed (for callers that only want the verdict).
pf_check_config() {
  local cfg=$1 want sym v bad="" n=0
  [ -f "$cfg" ] || { pf FAIL "kernel config $cfg missing"; return 1; }
  while read -r want sym; do
    [ -n "$sym" ] || continue
    n=$((n + 1)); v=$(pf_config_value "$cfg" "$sym")
    case "$want" in
      y)  [ "$v" = y ] || bad+=" $sym=$v(want y)" ;;
      my) [ "$v" = y ] || [ "$v" = m ] || bad+=" $sym=$v(want m or y)" ;;
      n)  [ "$v" = n ] || bad+=" $sym=$v(want off)" ;;
    esac
  done < <(pf_config_rules "$2" "$3")
  if [ -z "$bad" ]; then pf PASS "kernel config: all $n required symbols as they must be"; return 0; fi
  pf FAIL "kernel config:$bad"
  return 1
}

# ---- patches that must stay on both tracks ----
# File names without their number. Each must exist in patches/7.3/ and in patches/$KV(6.18)/ or its post/ folder:
# every fix goes to both tracks, and the NVMe diagnostics stay until the fix is fully in mainline Linux
# (decision 2026-12-02; docs/nvme-warm-reboot.md).
PF_KEEP_PATCHES="
PCI-sky1-stop-AER-interrupt-storms
PCI-sky1-clear-latched-local-errors-on-AER-interrupts
nvme-pci-let-max_host_mem_size_mb-be-changed-at-run-time
nvme-pci-log-how-the-shutdown-at-reboot-poweroff-ended
PCI-sky1-shut-down-the-firmware-s-NVMe-controller-before-resetting-it
PCI-sky1-keep-the-slot-powered-across-a-failed-probe-trace-the-link
PCI-sky1-poll-the-firmware-s-link-state-from-the-ACPI-scan-to-the-probe
PCI-sky1-hand-the-firmware-s-NVMe-off-at-the-ACPI-scan-while-its-link-is-up
PCI-sky1-fix-a-use-after-free-of-the-link-poll-thread
PCI-sky1-disable-the-drive-and-stop-its-bus-mastering-after-the-hand-off
PCI-sky1-tighten-the-resource-and-status-checks-of-the-NVMe-hand-off
PCI-sky1-return-the-kthread-error-from-probe-check-for-a-missing-bus
nvme-pci-only-warn-when-the-shutdown-did-not-complete
"
# Kernel 7 only: Chen Yu's SIS_UTIL scan-depth fix stays until a stable kernel that contains it is out AND the
# kernel 7 track is built on it (decision 2026-12-10). Dropping it is a deliberate change of this list.
PF_KEEP_PATCHES_7="
sched-fair-Expand-SIS_UTIL-scan-depth-for-small-LLC-system
"
# pf_patch_dirs <repo> <track>: the folders a track's own patches are in, as kernel.conf names them (LOCAL_PATCHES
# for kernel 7, so moving track 7 to a new kernel version is a kernel.conf change only).
pf_patch_dirs() {
  local lp kv
  if [ "$2" = 7 ]; then
    lp=$(KERNEL_TRACK=7 WORK=/nonexistent bash -c ". '$1/kernel.conf' && echo \$LOCAL_PATCHES")
    echo "$1/$lp"; return
  fi
  kv=$(KERNEL_TRACK=6.18 WORK=/nonexistent bash -c ". '$1/kernel.conf' && echo \$KV")
  echo "$1/patches/$kv $1/patches/$kv/post"
}
# pf_check_keep_patches <repo>: one line per track.
pf_check_keep_patches() {
  local repo=$1 t d slug missing found n keep
  for t in 7 6.18; do
    missing=""; n=0; keep=$PF_KEEP_PATCHES
    [ "$t" = 7 ] && keep="$keep $PF_KEEP_PATCHES_7"
    for slug in $keep; do
      n=$((n + 1)); found=0
      for d in $(pf_patch_dirs "$repo" "$t"); do
        compgen -G "$d/[0-9]*-$slug.patch" >/dev/null && found=1
      done
      [ "$found" = 1 ] || missing+=" $slug"
    done
    if [ -z "$missing" ]; then pf PASS "track $t keeps all $n patches it must keep (AER/NVMe fixes and debug${PF_KEEP_PATCHES_7:+, kernel 7 SIS_UTIL})"
    else pf FAIL "track $t is missing patches it must keep:$missing"; fi
  done
}

# ---- kernel command line ----
# Parameters every boot of a CIX Sky1 kernel on this board needs, with why:
#   clk_ignore_unused   without it clk_disable_unused() gates ~250 firmware-owned SCMI clocks (DDR, interconnect, CPU
#                       PLLs, UART/I2C) and the SoC hard-locks a few seconds into the boot, with no backtrace. It
#                       looked like a PCIe or NVMe bug twice (2026-11-29 #11597 review, 2026-12-03 Armbian GPU test).
#   efi=noruntime       no UEFI variable writes from Linux; the SPI flash is single-copy with no recovery
#                       (docs/UEFI-NVRAM.md).
#   console=ttyAMA2,115200   the debug UART on the DEBUG header: a boot that dies leaves its messages in the serial
#                       capture. Armbian's cix-p1.conf says ttyAMA0, which is not this board's debug port.
#   root=UUID=<this root>, ro, rootwait   the root disk, by UUID, and wait for the NVMe.
PF_CMDLINE_REQUIRED="clk_ignore_unused efi=noruntime console=ttyAMA2,115200 ro rootwait"
# Armbian's cix-p1 family (kernels named *-cix-p1*) sets these too (config/sources/families/cix-p1.conf); a hand-made
# entry must keep the family's whole command line.
PF_CMDLINE_CIXP1="nowatchdog watchdog_dev.handle_boot_enabled=0"
# This repository's own kernels (*-sky1): the NVMe probe retry needs the initramfs to wait that long.
PF_CMDLINE_SKY1="rootdelay=180"
# One-time test boots must leave evidence on the serial capture (2026-12-03: an Armbian edge 7.3.7 test entry had
# console=tty1 last; "legacy console [tty1] enabled", "bootconsole [pl11] disabled" at 0.0176 s, then silence and a
# hang with no log). The last console= must be the debug UART, and the early console must be kept.
PF_SERIAL_CONSOLE=console=ttyAMA2,115200
PF_EARLYCON=earlycon=pl011,mmio32,0x040d0000
# pf_last_console <cmdline>: the last console= word (the kernel's primary console, /dev/console).
pf_last_console() {
  local w l=""
  for w in $1; do case "$w" in console=*) l=$w ;; esac; done
  printf '%s' "$l"
}
# Parameters that may differ from the known-good entry without a warning (debug and console noise).
PF_CMDLINE_FREE='^(BOOT_IMAGE=.*|panic=.*|sky1test=.*|earlycon(=.*)?|keep_bootcon|efi=debug|ignore_loglevel|printk\.devkmsg=.*|initcall_debug|loglevel=.*|quiet|splash|plymouth\..*|console=tty[0-9]*|acpi=.*|rootdelay=.*|root=.*)$'

# pf_has_param <cmdline> <param>: exact word, or for "key=" forms the same key with that value.
pf_has_param() {
  local w
  for w in $1; do [ "$w" = "$2" ] && return 0; done
  return 1
}
# pf_param_value <cmdline> <key>: the value of the last key=value (the one the kernel uses).
pf_param_value() {
  local w v=""
  for w in $1; do case "$w" in "$2="*) v=${w#"$2="} ;; esac; done
  printf '%s' "$v"
}
