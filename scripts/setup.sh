#!/bin/bash
# One-command install of the open GPU stack on an Orange Pi 6 (non-Plus) running stock Armbian.
#
#   git clone https://github.com/jbuck2005/orangepi6 && cd orangepi6 && scripts/setup.sh
#
# Steps (each one is checked; the script stops with a clear message on the first failure):
#   1. preflight   board, firmware, OS, disk space, network
#   2. packages    build dependencies and Mesa/Vulkan userspace from the Ubuntu archive (apt)
#   3. source      kernel.org $KV from kernel.conf (signature checked) + Sky1 patches + this repo's DTS
#   4. build       Image, modules, DTBs (-j6, 20-60 min)
#   5. stage       /boot/sky1/*, modules, initramfs, NIC MAC pins; then install.sh verify
#   6. default     "Sky1 (acpi)" becomes the GRUB default; Armbian stays entry 0 and the
#                  automatic fallback if a sky1 boot never comes up
# Then reboot, and run `scripts/setup.sh check` to confirm the GPU.
# Optional, on the sky1 boot: `scripts/setup.sh npu` builds Arm China's open NPU library and npu-run (docs/npu.md).
#
#   scripts/setup.sh --prebuilt   skips steps 3-4: downloads the release kernel (same build process),
#                                 checks its SHA-256 against the release's SHA256SUMS, then steps 5-6.
#
# Re-running is safe: a step is skipped only when it is done for exactly the current inputs. source and build
# are redone when the patches, kernel.conf or DTS changed (the tree's stamp, scripts/lib-guard.sh); stage and
# default are redone when the kernel changed. `setup.sh <step>` runs one step; FORCE=1 redoes it anyway.
#
# Kernel track (kernel.conf): 7.3.5 by default. `KERNEL_TRACK=6.18 scripts/setup.sh [--prebuilt]` installs
# 6.18.64 LTS instead. Once a kernel is installed, every step that builds, fetches or installs one needs the track
# named again (KERNEL_TRACK=7 or 6.18): the track remembered in $WORK is only used by `check` and `npu`.
# To switch an installed board between tracks, boot Armbian's kernel and run
# `FORCE=1 KERNEL_TRACK=<track> scripts/setup.sh [--prebuilt]`.
set -euo pipefail
REPO=$(cd "$(dirname "$0")/.." && pwd)
WORK=${WORK:-$HOME/sky1-build}
export WORK
# shellcheck disable=SC1091
. "$REPO/kernel.conf"
# shellcheck disable=SC1091
. "$REPO/scripts/lib-guard.sh"
# the scripts this one runs must resolve the same track, never their own
export KERNEL_TRACK
RELEASE_TAG=${RELEASE_TAG:-$RELEASE_TAG_DEFAULT}
RELEASE_URL=${RELEASE_URL:-https://github.com/jbuck2005/orangepi6/releases/download/$RELEASE_TAG}
STEPS="preflight packages source build stage default"
if [ "${1:-}" = --prebuilt ]; then PREBUILT=1; shift; set -- "${1:-all}"; fi
PREBUILT=${PREBUILT:-0}
[ "$PREBUILT" = 1 ] && STEPS="preflight packages fetch stage default"

say()  { printf '\n== %s\n' "$*"; }
ok()   { echo "  ok: $*"; }
warn() { echo "  WARNING: $*"; }
die()  { echo "  FAIL: $*" >&2; exit 1; }
# The 6.18 track keeps the original marker names; other tracks add their kernel version.
MARK=$WORK/.setup; [ "$KERNEL_TRACK" = 6.18 ] || MARK=$WORK/.setup-$KV
TREE=$WORK/linux-$KV
image_sha() { sha256sum < "$TREE/arch/arm64/boot/Image" 2>/dev/null | cut -d' ' -f1; }
# A step's marker holds what it was done for; stage and default record the kernel Image they installed.
done_mark() {
  case "$1" in stage|default) image_sha > "$MARK-$1" ;; *) touch "$MARK-$1" ;; esac
}
# Done means done for the current inputs, not "ran once": the tree's stamp decides for source, build and fetch,
# so a checkout with new patches rebuilds and a different kernel is staged again. Prints why when not done.
is_done() {
  case "$1" in
    preflight|packages) [ -f "$MARK-$1" ] ;;
    source) ( guard_check_tree "$TREE" source ) 2>/dev/null ;;
    build)  ( guard_check_tree "$TREE" built ) 2>/dev/null ;;
    fetch)  [ "$(stamp_get "$TREE/$STAMP_NAME" origin)" = prebuilt ] && [ "$(stamp_get "$TREE/$STAMP_NAME" tag)" = "$RELEASE_TAG" ] \
              && ( guard_check_tree "$TREE" install ) 2>/dev/null ;;
    stage|default) [ -f "$MARK-$1" ] && [ -n "$(image_sha)" ] && [ "$(cat "$MARK-$1")" = "$(image_sha)" ] ;;
    *) return 1 ;;
  esac
}

preflight() {
  say "preflight"
  [ "$(id -u)" -ne 0 ] || die "run as your normal user (it uses sudo where needed)"
  sudo true || die "sudo is required"
  [ "$(uname -m)" = aarch64 ] || die "not an arm64 system"
  local why; why=$(board_problem) || die "$why. $BOARD_OVERRIDE_HINT"
  local bios; bios=$(cat /sys/class/dmi/id/bios_version 2>/dev/null || true)
  case "$bios" in
    OPI6BiosV0.*) warn "firmware $bios is the early release. Its default memory speed (6400 MT/s) produced
           DDR ECC errors and resets on our board. Update to opi6_bios_image_20261019 or later first
           (see INSTALL.md), or set Memory Data Rate to 5500 MT/s in setup." ;;
    *) ok "firmware $bios" ;;
  esac
  # non-Plus: two RTL8125 NICs and no PCIe x4 port in use. The Plus needs a different DTB (board_problem checked it).
  ok "Orange Pi 6 (non-Plus): $(grep -l 0x8125 /sys/bus/pci/devices/*/device 2>/dev/null | wc -l) RTL8125 port(s)"
  [ -f /etc/armbian-release ] || warn "not Armbian; only tested on Armbian 26.x (Ubuntu 26.04)"
  grep -q '^ID=ubuntu' /etc/os-release && grep -q 'VERSION_ID="26' /etc/os-release || warn "tested on Ubuntu 26.04 userspace only"

  local free; free=$(df --output=avail -BG "$HOME" | tail -1 | tr -dc 0-9)
  [ "$free" -ge 20 ] || die "need about 20 GB free in $HOME (have ${free} GB)"
  ok "${free} GB free"
  curl -fsI https://cdn.kernel.org >/dev/null || die "no internet access (cdn.kernel.org)"
  ok "internet"
  case "$WORK" in "$REPO"*) die "WORK must not be inside the repo (kernel would become -sky1+)";; esac
  if git -C "$WORK" rev-parse >/dev/null 2>&1; then die "WORK=$WORK is inside a git repository"; fi
}

# install.sh (as root) sources $WORK/env.sh and refuses a file that group or others can write. With umask 002, the
# Armbian and Ubuntu default, a new file is 664, so take that write bit off our own file: after writing it, and
# before each install.sh call for build folders made by an older setup.sh.
# The same goes for a hand-made $WORK/netconsole.conf.
env_mode() { local f; for f in "$WORK/env.sh" "$WORK/netconsole.conf"; do [ ! -O "$f" ] || chmod go-w "$f"; done; }

packages() {
  say "packages (apt)"
  sudo apt-get update -q
  sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -q \
    build-essential flex bison bc cpio kmod xz-utils zstd libssl-dev libelf-dev patch \
    git curl gnupg ca-certificates device-tree-compiler dosfstools busybox \
    mesa-vulkan-drivers mesa-utils vulkan-tools
  ls /lib/firmware/arm/mali/arch12.8/mali_csffw.bin >/dev/null || die "Mali CSF firmware missing (linux-firmware)"
  ok "build tools, Mesa, Mali firmware"
  # The build scripts read $WORK/env.sh; with system gcc it only has to exist.
  mkdir -p "$WORK"
  printf '# system toolchain (setup.sh)\nexport CC=gcc\nexport HOSTCC=gcc\n' > "$WORK/env.sh"
  env_mode
  ok "$WORK/env.sh (system gcc $(gcc -dumpversion))"
}

fetch() {
  say "fetch prebuilt kernel ($RELEASE_TAG)"
  local name="sky1-kernel-$KV-sky1-$RELEASE_TAG-arm64.tar.xz" d="$WORK/download"
  mkdir -p "$d"
  curl -fL --retry 4 -o "$d/SHA256SUMS" "$RELEASE_URL/SHA256SUMS" || die "cannot download SHA256SUMS from $RELEASE_URL"
  curl -fL --retry 4 -o "$d/$name" "$RELEASE_URL/$name" || die "cannot download $name"
  ( cd "$d" && grep " $name\$" SHA256SUMS | sha256sum -c - ) || die "checksum mismatch for $name"
  ok "sha256 matches SHA256SUMS"
  rm -rf "$WORK/linux-$KV"
  tar -C "$WORK" -xJf "$d/$name"
  [ "$(cat "$WORK/linux-$KV/include/config/kernel.release")" = "$KV-sky1" ] || die "unexpected kernel release in tarball"
  local bt; bt=$(sed -n 's/^track: //p' "$WORK/linux-$KV/BUILDINFO")
  [ -z "$bt" ] || [ "$bt" = "$KERNEL_TRACK" ] || die "the tarball's BUILDINFO says track $bt, not $KERNEL_TRACK"
  sed 's/^/  | /' "$WORK/linux-$KV/BUILDINFO"
  printf 'origin=prebuilt\ntrack=%s\nkv=%s\ntag=%s\nimage_sha256=%s\n' "$KERNEL_TRACK" "$KV" "$RELEASE_TAG" "$(image_sha)" \
    > "$WORK/linux-$KV/$STAMP_NAME"
  guard_check_tree "$WORK/linux-$KV" install
  ok "kernel unpacked to $WORK/linux-$KV"
}

source_() {
  say "source"
  "$REPO/scripts/02-fetch-patch.sh"
}

build() {
  say "build (-j${JOBS:-6}, 20-60 min)"
  "$REPO/scripts/03-build.sh" > "$WORK/build.log.tail" 2>&1 || { tail -30 "$WORK/build.log.tail"; die "build failed (see $WORK/build.log.tail and $WORK/build-$KV.log)"; }
  guard_check_tree "$TREE" built
  ok "kernel $KV-sky1 built for track $KERNEL_TRACK (03-build.sh checked and synced it)"
}

stage() {
  say "stage"
  # stage reads the NICs' real MAC addresses through Armbian's r8169 driver (sky1 can't, see install.sh)
  [ "$(uname -r)" != "$KV-sky1" ] || die "running $KV-sky1: boot Armbian's kernel for this step
         (sudo grub-reboot \"\$(grep -m1 -oP \"menuentry '\\KArmbian[^']*\" /boot/grub/grub.cfg)\" && sudo reboot)"
  # only a tree made for this track (built here or unpacked from a release) is installed
  guard_check_tree "$TREE" install
  local was; was=$(cat "$WORK/.kernel-track" 2>/dev/null || true)
  if [ -n "$was" ] && [ "$was" != "$KERNEL_TRACK" ] && [ "${FORCE:-0}" != 1 ]; then
    die "track $was is installed from $WORK; switching to $KERNEL_TRACK needs FORCE=1 (see the top of this script)"
  fi
  env_mode
  sudo WORK="$WORK" KERNEL_TRACK="$KERNEL_TRACK" SKY1_FORCE="${SKY1_FORCE:-0}" bash "$REPO/scripts/install.sh" stage
  echo "$KERNEL_TRACK" > "$WORK/.kernel-track"
  sync
}

default_() {
  say "make sky1 the default boot"
  guard_check_tree "$TREE" install
  env_mode
  sudo WORK="$WORK" KERNEL_TRACK="$KERNEL_TRACK" SKY1_FORCE="${SKY1_FORCE:-0}" bash "$REPO/scripts/install.sh" default
  echo
  echo "Done. Reboot now:  sudo reboot"
  echo "Afterwards:        $REPO/scripts/setup.sh check"
}

check() {
  say "check (after rebooting into sky1)"
  [ "$(uname -r)" = "$KV-sky1" ] || die "running $(uname -r), not $KV-sky1. If GRUB fell back to Armbian,
         see: sudo $REPO/scripts/install.sh bootlog"
  ok "kernel $(uname -r)"
  [ "$(sudo grub-editenv list | sed -n 's/^sky1_pending=//p')" = 0 ] || warn "boot not confirmed yet (sky1-boot-report runs at boot)"
  local km; km=$(sudo dmesg 2>/dev/null || true); grep -q 'Initialized panthor' <<<"$km" || die "panthor did not initialize"
  [ -e /dev/dri/renderD128 ] || die "no /dev/dri/renderD128"
  ok "panthor + render node"
  local vk; vk=$(vulkaninfo --summary 2>/dev/null || true); grep -qE 'driverName *= panvk' <<<"$vk" || die "Vulkan does not list panvk"
  ok "Vulkan: $(sed -n 's/.*deviceName *= //p' <<<"$vk" | head -1) (panvk)"
  local egl; egl=$(eglinfo -B -p surfaceless 2>/dev/null || true); grep -q 'Panfrost' <<<"$egl" || die "EGL/GLES does not use Panfrost"
  ok "GLES: Panfrost"
  if grep -q 'AIPU KMD (v6.2.0)' <<<"$km"; then ok "NPU driver 6.2.0 (optional user space: setup.sh npu)"
  else warn "NPU driver is not 6.2.0 (only matters for the NPU; see docs/npu.md)"; fi
  [ -n "$(ip -4 route show default)" ] || warn "no default route (see INSTALL.md: NIC link training quirk)"
  # only now is the new kernel known good: drop module trees of older sky1 releases
  if [ "$(sudo grub-editenv list | sed -n 's/^sky1_pending=//p')" = 0 ]; then
    sudo WORK="$WORK" KERNEL_TRACK="$KERNEL_TRACK" bash "$REPO/scripts/install.sh" prune
  else
    warn "keeping older sky1 modules until the boot is confirmed (re-run check later)"
  fi
  echo; echo "All good. Benchmarks: $REPO/scripts/gpu-test.sh"
}

npu() {
  say "npu (optional: Arm China's open NPU library and npu-run)"
  [ "$(uname -r)" = "$KV-sky1" ] || die "running $(uname -r), not $KV-sky1: boot the sky1 kernel first"
  [ -e /dev/aipu ] || die "no /dev/aipu (is the armchina_npu module loaded? sudo modprobe armchina_npu)"
  # /dev/aipu is root:render 0660 (udev/60-sky1-npu.rules). Nobody is added to a group for you.
  if ! [ -r /dev/aipu ] || ! [ -w /dev/aipu ]; then
    die "/dev/aipu is not accessible for $(id -un) ($(stat -c '%U:%G mode %a' /dev/aipu)). The NPU is for the render group:
         sudo usermod -aG render $(id -un)    then log out and in again (or: newgrp render), and run this again.
         One-off alternative: sudo npu-run ... (see docs/npu.md)"
  fi
  local kmd; kmd=$(sudo dmesg 2>/dev/null | sed -n 's/.*AIPU KMD (v\([0-9.]*\)).*/\1/p' | tail -1)
  [ "$kmd" = 6.2.0 ] || die "the NPU driver is ${kmd:-unknown}, not 6.2.0: this kernel predates the driver update
         (patches/6.18.64/post/0012, patches/7.3/0056); build one from this repo"
  ok "NPU driver 6.2.0"
  "$REPO/scripts/npu-umd.sh" install > "$WORK/npu-umd.log" 2>&1 || { tail -20 "$WORK/npu-umd.log"; die "libaipudrv build failed"; }
  ok "libaipudrv 4.1.0 in /usr/local/lib"
  g++ -std=c++14 -O2 -I/usr/local/include/aipu -o "$WORK/npu-run" "$REPO/tools/npu-run.cpp" -laipudrv \
    || die "npu-run build failed"
  sudo install -m 755 "$WORK/npu-run" /usr/local/bin/npu-run
  npu-run info | sed 's/^/  | /'
  echo; echo "NPU ready. Models and examples: $REPO/docs/npu.md"
}

run() {  # $1 = step
  local fn=$1; [ "$1" = source ] && fn=source_; [ "$1" = default ] && fn=default_
  if [ "${FORCE:-0}" != 1 ] && is_done "$1"; then echo "== $1: already done for track $KERNEL_TRACK ($KV), current inputs (FORCE=1 to redo)"; return; fi
  "$fn"; [ "$1" = preflight ] || done_mark "$1"
}

# Every step that makes or installs a kernel needs the track named once a track is remembered in $WORK.
case "${1:-all}" in
  all|fetch|source|build|stage|default) guard_track_explicit "setup.sh ${1:-all}"
    echo "== kernel track $KERNEL_TRACK (Linux $KV, $KERNEL_TRACK_FROM), WORK=$WORK" ;;
esac
mkdir -p "$WORK"
case "${1:-all}" in
  all) for s in $STEPS; do run "$s"; done ;;
  preflight|packages|fetch|source|build|stage|default) run "$1" ;;
  npu) npu ;;
  check) check ;;
  *) echo "usage: $0 [--prebuilt] [all|preflight|packages|fetch|source|build|stage|default|check|npu]"; exit 2 ;;
esac
