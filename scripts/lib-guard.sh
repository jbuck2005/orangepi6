# shellcheck shell=bash
# Build guardrails shared by setup.sh, 02-fetch-patch.sh, 03-build.sh, package-release.sh, package-deb.sh,
# assemble-release.sh and verify-release.sh. Source it after kernel.conf. Every check here fails hard: a kernel built
# for the wrong track, from the wrong commit or from changed patches must never be staged, packaged or published.
#
# A kernel tree carries a stamp, $SRC/.orangepi6-stamp (key=value lines, never sourced), written by
# 02-fetch-patch.sh when the source is ready and completed by 03-build.sh after a build:
#   origin   source (built here) or prebuilt (unpacked from a release tarball by setup.sh --prebuilt)
#   track    KERNEL_TRACK the tree was made for (7 or 6.18)
#   kv       kernel.org version (kernel.conf KV for that track)
#   commit   full commit of this repository at source time; dirty = yes when the work tree had changes
#   inputs   hash of every repository file and setting that goes into the kernel for this track (guard_inputs_hash)
#   sky1     full commit of the linux-sky1 checkout
#   image_sha256, config_sha256   after a build: the Image and .config it produced
#   tag      prebuilt only: the release tag it came from

STAMP_NAME=.orangepi6-stamp

guard_die() { echo "GUARD: $*" >&2; exit 1; }

# >>> board-check
# One board check for every way a kernel gets installed: setup.sh preflight, install.sh stage and default (also
# when run as single steps or by hand), and the .deb's preinst. scripts/package-deb.sh copies the lines between
# the >>> and <<< marks into the preinst, because dpkg runs it before any file of the package is on disk.
# board_problem prints why this machine is not an Orange Pi 6 (non-Plus, CIX Sky1) and returns 1; on the right
# board it prints nothing and returns 0. The kernel here carries the non-Plus device tree and is installed as the
# default boot, so on another machine it must not be installed at all.
#   - DMI board_name "CIX Board": a CIX Sky1 board
#   - at least one RTL8125 on PCI: the non-Plus (the Plus has other network chips and needs another device tree)
# SKY1_FORCE=1 skips the check, for people who know what they are doing: an image build in a chroot (the DMI is
# the build machine's), or a board whose network ports are missing after a failed PCIe link training.
# SKY1_DMI_DIR and SKY1_PCI_DIR are test hooks.
board_problem() {
  local dmi=${SKY1_DMI_DIR:-/sys/class/dmi/id} pci=${SKY1_PCI_DIR:-/sys/bus/pci/devices} name nics
  [ "${SKY1_FORCE:-0}" != 1 ] || return 0
  name=$(cat "$dmi/board_name" 2>/dev/null || true)
  if [ "$name" != "CIX Board" ]; then
    echo "this is not a CIX Sky1 board (DMI board_name is '${name:-unknown}', expected 'CIX Board')"; return 1
  fi
  nics=$(grep -l 0x8125 "$pci"/*/device 2>/dev/null | wc -l)
  if [ "$nics" -lt 1 ]; then
    echo "no RTL8125 network port on PCI: this is not the Orange Pi 6 (non-Plus). The Plus needs another device tree"; return 1
  fi
  return 0
}
# <<< board-check
# shellcheck disable=SC2034  # used by setup.sh and install.sh
BOARD_OVERRIDE_HINT="SKY1_FORCE=1 overrides this check (image builds in a chroot, or network ports missing after a failed link training; see INSTALL.md)"

# The track must come from the environment (KERNEL_TRACK=7 or 6.18), never from state remembered in $WORK.
# $1 = what is being done, for the message. Used by every step that builds, stages or packages a kernel.
# With $2 = strict, the built-in default (no KERNEL_TRACK and nothing in $WORK) is refused too: releases always name it.
guard_track_explicit() {
  case "${KERNEL_TRACK_FROM:-}" in
    env) return 0 ;;
    default) [ "${2:-}" != strict ] && return 0 ;;
  esac
  guard_die "$1 needs the kernel track named: KERNEL_TRACK=7 or KERNEL_TRACK=6.18 (it would be $KERNEL_TRACK, ${KERNEL_TRACK_FROM:-unknown} from ${WORK:-?}/.kernel-track).
       The track remembered in a build folder is only used to check an installed kernel, never to build one."
}

# Repository files that decide what kernel this track builds. Their contents are hashed, so a tree made before any of
# them changed is detected even when the commit is the same (an uncommitted edit) or different (a docs-only commit
# is fine, a patch change is not).
guard_input_files() {
  local d
  ( cd "${REPO:?}" || exit 1
    printf '%s\n' kernel.conf dts/sky1-orangepi-6.dts scripts/02-fetch-patch.sh scripts/lib-patch.sh
    for d in ${LOCAL_PATCHES:-} ${SKY1_REFRESHED:-}; do [ -d "$d" ] && find "$d" -type f \( -name '*.patch' -o -name upstream.txt \); done
  ) | LC_ALL=C sort -u
}
guard_inputs_hash() {
  local f
  ( cd "${REPO:?}" || exit 1
    guard_input_files | while read -r f; do
      [ -f "$f" ] || { echo "missing $f"; continue; }
      printf '%s  %s\n' "$(sha256sum < "$f" | cut -d' ' -f1)" "$f"
    done
    printf 'track=%s kv=%s sky1=%s config=%s extra=%s\n' "$KERNEL_TRACK" "$KV" "$SKY1_COMMIT" "$SKY1_CONFIG" "${KCONFIG_EXTRA:-}"
    # a test kernel's tree is never taken for a release tree (only added for tests: release stamps stay as they were)
    [ "${LOCALVER:--sky1}" = -sky1 ] || printf 'localversion=%s\n' "$LOCALVER"
    # a baseline build without the hardening options (KERNEL_HARDENING=0) is a different kernel (only added then)
    [ "${KERNEL_HARDENING:-1}" = 1 ] || printf 'hardening=%s\n' "$KERNEL_HARDENING"
    # so is one with Realtek's r8125 NIC driver instead of r8169 (02-fetch-patch.sh; only added then)
    [ "${NIC_DRIVER:-r8169}" = r8169 ] || printf 'nic=%s\n' "$NIC_DRIVER"
  ) | sha256sum | cut -c1-16
}
guard_repo_commit() { git -C "${REPO:?}" rev-parse HEAD 2>/dev/null || echo unknown; }
guard_repo_dirty() {
  # untracked files count: a stray .patch in a patch folder would be applied
  if [ -n "$(git -C "${REPO:?}" status --porcelain 2>/dev/null)" ]; then echo yes; else echo no; fi
}

stamp_get() {  # $1 = stamp file, $2 = key; prints the value (empty if missing)
  [ -f "$1" ] || return 0
  sed -n "s/^$2=//p" "$1" | tail -1
}
stamp_set() {  # $1 = stamp file, $2 = key, $3 = value; replaces the key
  # the new stamp is made beside the old one (same filesystem, same mode as the rest of the tree), then renamed
  local t=$1.new
  { [ -f "$1" ] && grep -v "^$2=" "$1"; printf '%s=%s\n' "$2" "$3"; } > "$t" || true
  mv -f "$t" "$1"
}

# 02-fetch-patch.sh, inside the configured tree: record what it was made from.
guard_write_source_stamp() {  # $1 = tree, $2 = linux-sky1 dir
  local s=$1/$STAMP_NAME
  {
    echo "origin=source"
    echo "track=$KERNEL_TRACK"
    echo "kv=$KV"
    echo "commit=$(guard_repo_commit)"
    echo "dirty=$(guard_repo_dirty)"
    echo "inputs=$(guard_inputs_hash)"
    echo "sky1=$(git -C "$2" rev-parse HEAD 2>/dev/null || echo unknown)"
    echo "made=$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  } > "$s"
}

# The kernel version string compiled into an arm64 Image ("Linux version 7.3.7-sky1 (...)").
guard_image_release() {  # $1 = Image
  LC_ALL=C grep -aom1 'Linux version [^ ]*' "$1" 2>/dev/null | sed 's/^Linux version //'
}

# The builder identity compiled into an Image: the "user@host" of "Linux version 7.3.5-sky1 (user@host) ...".
guard_image_builder() {  # $1 = Image
  LC_ALL=C grep -aom1 'Linux version [^ ]* ([^)]*)' "$1" 2>/dev/null | sed 's/^.* (\(.*\))$/\1/'
}

# Check a kernel tree against the current track and repository.
#   $1 = tree, $2 = phase:
#     source   made by 02-fetch-patch.sh for this track from the current repository inputs (before a build)
#     built    the same, plus a finished build whose Image and .config are the ones 03-build.sh recorded
#     install  any tree setup.sh stage may install: right track and release, Image matches (source or prebuilt)
guard_check_tree() {
  local t=$1 phase=$2 s=$1/$STAMP_NAME v want krel
  [ -d "$t" ] || guard_die "no kernel tree $t"
  [ -f "$s" ] || guard_die "$t has no $STAMP_NAME: it was not made by this repository's scripts (or predates the guardrails).
       Rebuild it: KERNEL_TRACK=$KERNEL_TRACK FORCE=1 scripts/setup.sh source && KERNEL_TRACK=$KERNEL_TRACK FORCE=1 scripts/setup.sh build"
  v=$(stamp_get "$s" track); [ "$v" = "$KERNEL_TRACK" ] || guard_die "$t was made for track '$v', not $KERNEL_TRACK"
  v=$(stamp_get "$s" kv);    [ "$v" = "$KV" ]           || guard_die "$t is kernel $v, track $KERNEL_TRACK is $KV"
  want=$KV$LOCALVER
  if [ -f "$t/include/config/kernel.release" ]; then
    krel=$(cat "$t/include/config/kernel.release")
    [ "$krel" = "$want" ] || guard_die "$t/include/config/kernel.release is $krel, expected $want"
  elif [ "$phase" != source ]; then
    guard_die "$t has no include/config/kernel.release"
  fi
  if [ "$phase" = source ] || [ "$phase" = built ]; then
    [ "$(stamp_get "$s" origin)" = source ] || guard_die "$t is a prebuilt kernel; only a tree made by 'setup.sh source' can be built or packaged"
    v=$(stamp_get "$s" inputs); want=$(guard_inputs_hash)
    [ "$v" = "$want" ] || guard_die "$t was made from other kernel inputs (patches, kernel.conf, DTS) than this checkout has
       (tree $v, checkout $want). Remake it: KERNEL_TRACK=$KERNEL_TRACK FORCE=1 scripts/setup.sh source"
  fi
  [ "$phase" = source ] && return 0
  [ -f "$t/arch/arm64/boot/Image" ] || guard_die "$t: no arch/arm64/boot/Image"
  v=$(guard_image_release "$t/arch/arm64/boot/Image")
  [ "$v" = "$KV$LOCALVER" ] || guard_die "$t/arch/arm64/boot/Image says 'Linux version ${v:-?}', expected $KV$LOCALVER"
  [ -f "$t/arch/arm64/boot/dts/cix/sky1-orangepi-6.dtb" ] || guard_die "$t: non-Plus DTB missing"
  if [ "$phase" = built ]; then
    v=$(stamp_get "$s" image_sha256)
    [ -n "$v" ] || guard_die "$t: no finished build recorded (run: KERNEL_TRACK=$KERNEL_TRACK FORCE=1 scripts/setup.sh build)"
    [ "$v" = "$(sha256sum < "$t/arch/arm64/boot/Image" | cut -d' ' -f1)" ] \
      || guard_die "$t: the Image changed after 03-build.sh recorded it (rebuilt by hand?); rebuild with setup.sh build"
    [ "$(stamp_get "$s" config_sha256)" = "$(sha256sum < "$t/.config" | cut -d' ' -f1)" ] \
      || guard_die "$t: .config changed after the build; rebuild with setup.sh build"
  fi
}

# 03-build.sh, after a successful make: record the result.
guard_record_build() {  # $1 = tree
  local s=$1/$STAMP_NAME
  stamp_set "$s" image_sha256 "$(sha256sum < "$1/arch/arm64/boot/Image" | cut -d' ' -f1)"
  stamp_set "$s" config_sha256 "$(sha256sum < "$1/.config" | cut -d' ' -f1)"
  stamp_set "$s" built "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
}

# guard_fetch <url> <file>: download to <file>.part and rename when curl succeeded. An interrupted or failed
# download leaves no <file>: a partial kernel tarball used to stay under its final name, was taken as already
# downloaded by the next run, and failed the signature check every time.
guard_fetch() {
  rm -f "$2.part"
  curl -fsSL -o "$2.part" "$1" || { rm -f "$2.part"; guard_die "download failed: $1 (nothing was kept; run again)"; }
  mv -f "$2.part" "$2"
}

# A detached signature is accepted only when gpg's status output ($1, from --status-fd with LC_ALL=C) has
# exactly one VALIDSIG whose primary-key fingerprint (its last field) is $2, a GOODSIG, and nothing that says
# bad, expired or revoked. The signer's name is never looked at.
guard_check_sig() {  # $1 = status text, $2 = pinned primary-key fingerprint (40 hex)
  local st=$1 want=${2^^} n primary
  [[ "$want" =~ ^[0-9A-F]{40}$ ]] || return 1
  ! grep -qE '^\[GNUPG:\] (BADSIG|ERRSIG|EXPSIG|EXPKEYSIG|REVKEYSIG|NO_PUBKEY) ' <<<"$st" || return 1
  grep -q '^\[GNUPG:\] GOODSIG ' <<<"$st" || return 1
  n=$(grep -c '^\[GNUPG:\] VALIDSIG ' <<<"$st") || true
  [ "$n" = 1 ] || return 1
  primary=$(awk '$1 == "[GNUPG:]" && $2 == "VALIDSIG" { print $NF }' <<<"$st")
  [ "${primary^^}" = "$want" ]
}

# guard_unpack_kernel <tarball> <dir>: unpack the kernel.org tarball (kernel.conf: linux-$KSRC.tar.xz) into <dir>
# as <dir>/linux-$KV. A mainline release (KV=X.Y.0) unpacks to linux-X.Y/ and is renamed; a stable one is already
# linux-$KV. Any old linux-$KV or linux-$KSRC in <dir> is removed first.
guard_unpack_kernel() {
  local tb=$1 d=$2
  rm -rf "${d:?}/linux-$KV" "${d:?}/linux-$KSRC"
  tar xf "$tb" -C "$d" || return 1
  [ -d "$d/linux-$KSRC" ] || { echo "$tb did not unpack to linux-$KSRC/" >&2; return 1; }
  [ "$KSRC" = "$KV" ] || mv "$d/linux-$KSRC" "$d/linux-$KV"
}

# Releases, packages and the default boot carry release kernels only, never a SKY1_TEST=1 one.
guard_no_test_kernel() {  # $1 = what is being done
  [ "${SKY1_TEST:-0}" = 0 ] || guard_die "$1 with SKY1_TEST=1: a test kernel ($KV$LOCALVER) is only ever booted once (install.sh arm), never released or made the default"
}

# Release tags look like v2026.11.29 or v2026.11.29.1.
guard_check_tag() {
  [[ "${1:-}" =~ ^v[0-9]{4}\.[0-9]{2}\.[0-9]{2}(\.[0-9]+)?$ ]] || guard_die "release tag '${1:-}' is not vYYYY.MM.DD or vYYYY.MM.DD.N"
}

# For packaging a release: the checkout must be exactly the commit the tree was made from, with no local changes,
# and EXPECT_COMMIT (if set) must name that commit.
guard_check_release_commit() {  # $1 = tree
  local s=$1/$STAMP_NAME c head
  c=$(stamp_get "$s" commit); head=$(guard_repo_commit)
  [ "$(stamp_get "$s" dirty)" = no ] || [ "${ALLOW_DIRTY:-0}" = 1 ] || guard_die "$1 was made from a work tree with local changes; release builds need a clean checkout"
  [ "$(guard_repo_dirty)" = no ] || [ "${ALLOW_DIRTY:-0}" = 1 ] || guard_die "this checkout has local changes (git status); release packaging needs a clean checkout"
  [ "$c" = "$head" ] || guard_die "$1 was made from commit $c, but the checkout is $head; check out $c or rebuild"
  if [ -n "${EXPECT_COMMIT:-}" ]; then
    case "$c" in "$EXPECT_COMMIT"*) ;; *) guard_die "$1 was made from $c, not EXPECT_COMMIT=$EXPECT_COMMIT" ;; esac
  fi
}
