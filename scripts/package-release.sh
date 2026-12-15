#!/bin/bash
# Package a finished build (setup.sh source+build) as release assets in $WORK/release-<track>/:
#   sky1-kernel-<KREL>-<tag>-arm64.tar.xz   ready-to-run: Image, non-Plus DTB, .config, modules
#   linux-<KREL>-<tag>-source.tar.xz        the exact patched source (kernel.org + Sky1 patches + this repo's DTS + .config)
#   orangepi6-kernel-<track>_<KV>-<rel>_arm64.deb   the same kernel as a .deb (scripts/package-deb.sh)
#   orangepi6-npu_4.1.0-<rel>_arm64.deb    the open NPU library and npu-run as a .deb (NPU_DEB=0 skips it)
#   SHA256SUMS, MANIFEST (what scripts/assemble-release.sh needs to combine the tracks)
# Usage: KERNEL_TRACK=<7|6.18> WORK=... scripts/package-release.sh <tag>      e.g. v2026.11.29
#
# Hard checks (scripts/lib-guard.sh), any failure stops before anything is written:
#   - KERNEL_TRACK is given in the environment (never remembered, never the default)
#   - the tree was made by setup.sh source + build for that track from this checkout's patches, and is unchanged since
#   - the checkout is clean and is the commit the tree was made from (and EXPECT_COMMIT, if given)
# Afterwards scripts/verify-release.sh checks the assets themselves (names, versions, BUILDINFO, debs, SHA256SUMS).
set -euo pipefail
REPO=$(cd "$(dirname "$0")/.." && pwd)
WORK=${WORK:-$HOME/sky1-build}
# shellcheck disable=SC1091
. "$REPO/kernel.conf"; . "$REPO/scripts/lib-patch.sh"; . "$REPO/scripts/lib-guard.sh"
TAG=${1:?release tag}
guard_check_tag "$TAG"
guard_track_explicit "packaging a release" strict
guard_no_test_kernel "packaging a release"
# exploratory tracks (KERNEL_TRACK=7.4rc) build and boot, but are never released
case " $KERNEL_TRACKS " in *" $KERNEL_TRACK "*) ;; *) guard_die "track $KERNEL_TRACK is not a release track (KERNEL_TRACKS: $KERNEL_TRACKS)" ;; esac
SRC=$WORK/linux-$KV
guard_check_tree "$SRC" built
guard_check_release_commit "$SRC"
KREL=$(cat "$SRC/include/config/kernel.release")
COMMIT=$(stamp_get "$SRC/$STAMP_NAME" commit)
INPUTS=$(stamp_get "$SRC/$STAMP_NAME" inputs)
SKY1=$(stamp_get "$SRC/$STAMP_NAME" sky1)
[ "$(git -C "$WORK/linux-sky1" rev-parse HEAD)" = "$SKY1" ] || guard_die "$WORK/linux-sky1 moved since the source was made ($SKY1)"
echo "== packaging $KREL, track $KERNEL_TRACK, $TAG, commit $COMMIT"
OUT=$WORK/release-$KERNEL_TRACK; rm -rf "$OUT"; mkdir -p "$OUT"
# shellcheck disable=SC1091
. "$WORK/env.sh"

# series_files: every file the patch series touches, as a path in the kernel tree, one per line. Taken from all the
# patch files this track can apply (this repo's port; or linux-sky1's series, its refreshed copies here and the post
# patches): "diff --git a/X b/Y" lines, and "--- a/X" / "+++ b/Y" for plain diffs (any first path component).
series_files() {
  local p
  {
    if [ -n "${LOCAL_PATCHES:-}" ]; then
      for p in "$REPO/$LOCAL_PATCHES"/*.patch; do [ -f "$p" ] && cat "$p"; done
    else
      for p in "$WORK/linux-sky1/$SKY1_PATCHES"/*.patch; do [ -f "$p" ] && cat "$p"; done
      if [ -n "${SKY1_REFRESHED:-}" ]; then
        for p in "$REPO/$SKY1_REFRESHED"/*.patch "$REPO/$SKY1_REFRESHED"/post/*.patch; do [ -f "$p" ] && cat "$p"; done
      fi
    fi
    true
  } | sed -n -e 's|^diff --git a/\([^ ]*\) b/\([^ ]*\)$|\1\n\2|p' -e 's|^[-+][-+][-+] [^/ ]*/\([^\t ]*\).*$|\1|p' \
    | { grep -v '^dev/null$' || true; } | LC_ALL=C sort -u
}

echo "== modules"
STAGE=$OUT/stage/linux-$KV
mkdir -p "$STAGE/include/config" "$STAGE/arch/arm64/boot/dts/cix"
make -C "$SRC" HOSTCC="$HOSTCC" CC="$CC" -s INSTALL_MOD_PATH="$STAGE/modinst" modules_install
rm -f "$STAGE/modinst/lib/modules/$KREL/build" "$STAGE/modinst/lib/modules/$KREL/source"
cp -p "$SRC/.config" "$STAGE/.config"
cp -p "$SRC/include/config/kernel.release" "$STAGE/include/config/"
cp -p "$SRC/arch/arm64/boot/dts/cix/sky1-orangepi-6.dtb" "$STAGE/arch/arm64/boot/dts/cix/"
cp -p "$SRC/arch/arm64/boot/Image" "$STAGE/arch/arm64/boot/Image"   # last, so it stays newer than .config
cat > "$STAGE/BUILDINFO" <<EOF
kernel: $KREL (kernel.org $KV, signature verified at fetch time)
track: $KERNEL_TRACK
tag: $TAG
commit: $COMMIT
dirty: $(stamp_get "$SRC/$STAMP_NAME" dirty)
inputs: $INPUTS
patches: ${LOCAL_PATCHES:+jbuck2005/orangepi6 $LOCAL_PATCHES/ (port of }Sky1-Linux/linux-sky1 ${SKY1:0:7} ($SKY1_PATCHES/${LOCAL_PATCHES:+)}, config/$SKY1_CONFIG)${SKY1_REFRESHED:+, refreshed for $KV: $SKY1_REFRESHED/ in this repo}${KCONFIG_EXTRA:+, config changes: $KCONFIG_EXTRA}
dts/scripts: jbuck2005/orangepi6 ${COMMIT:0:7}
compiler: $(${CC%% *} --version | head -1)
built: $(date -Is) on $(uname -r)
EOF
# Members are stored as 0/0 with no user or group name: the builder's login name stays out of the archive, and
# a tarball unpacked by root does not hand files to whatever uid the builder had.
TAR_OWNER=(--owner=0 --group=0 --numeric-owner)
tar -C "$OUT/stage" "${TAR_OWNER[@]}" -cJf "$OUT/sky1-kernel-$KREL-$TAG-arm64.tar.xz" "linux-$KV"

echo "== .deb packages"
"$REPO/scripts/package-deb.sh" kernel "$STAGE" "$TAG" "$OUT"
rm -rf "$OUT/stage"
if [ "${NPU_DEB:-1}" = 1 ]; then "$REPO/scripts/package-deb.sh" npu "$TAG" "$OUT"; fi

echo "== patched source"
P=$OUT/src; mkdir -p "$P"
guard_unpack_kernel "$WORK/linux-$KSRC.tar.xz" "$P" || guard_die "cannot unpack $WORK/linux-$KSRC.tar.xz"
( cd "$P/linux-$KV"
  apply_sky1_patches "$WORK/linux-sky1" "$OUT/patch.log" >/dev/null || guard_die "the patches no longer apply (see $OUT/patch.log)"
  cp "$REPO/dts/sky1-orangepi-6.dts" arch/arm64/boot/dts/cix/
  # shellcheck disable=SC2016  # literal make syntax
  grep -q sky1-orangepi-6.dtb arch/arm64/boot/dts/cix/Makefile || echo 'dtb-$(CONFIG_ARCH_CIX) += sky1-orangepi-6.dtb' >> arch/arm64/boot/dts/cix/Makefile
  cp "$SRC/.config" .config )
# the shipped source must be the one that was built: same DTS, same config, and every file the patches touch the same
cmp -s "$P/linux-$KV/arch/arm64/boot/dts/cix/sky1-orangepi-6.dts" "$SRC/arch/arm64/boot/dts/cix/sky1-orangepi-6.dts" || { echo "DTS differs"; exit 1; }
cmp -s "$P/linux-$KV/.config" "$SRC/.config" || { echo ".config differs"; exit 1; }
cmp -s "$P/linux-$KV/arch/arm64/boot/dts/cix/Makefile" "$SRC/arch/arm64/boot/dts/cix/Makefile" || { echo "source differs from the built tree: arch/arm64/boot/dts/cix/Makefile"; exit 1; }
n=0
while read -r f; do
  # a file the series deletes is in neither tree
  if [ -e "$P/linux-$KV/$f" ] || [ -e "$SRC/$f" ]; then
    cmp -s "$P/linux-$KV/$f" "$SRC/$f" || { echo "source differs from the built tree: $f"; exit 1; }
  fi
  n=$((n + 1))
done < <(series_files)
[ "$n" -gt 0 ] || guard_die "found no file names in the patch series (series_files)"
echo "  the source matches the built tree in the $n files the patches touch, the DTS, its Makefile and .config"
tar -C "$P" "${TAR_OWNER[@]}" -cJf "$OUT/linux-$KREL-$TAG-source.tar.xz" "linux-$KV"
rm -rf "$P"

rm -f "$OUT/patch.log"
( cd "$OUT" && sha256sum ./*.tar.xz ./*.deb | sed 's| \./| |' > SHA256SUMS && cat SHA256SUMS )
{
  echo "tag=$TAG"
  echo "track=$KERNEL_TRACK"
  echo "kv=$KV"
  echo "commit=$COMMIT"
  echo "inputs=$INPUTS"
  echo "deb_revision=${DEB_REVISION:-1}"
  echo "npu=${NPU_DEB:-1}"
} > "$OUT/MANIFEST"
# the assets of this one track, checked like a release (the full release check runs on the combined folder)
ALLOW_EXTRA=MANIFEST NPU=${NPU_DEB:-1} TRACKS=$KERNEL_TRACK EXPECT_COMMIT=$COMMIT DEB_REVISION=${DEB_REVISION:-1} \
  "$REPO/scripts/verify-release.sh" "$OUT" "$TAG"
ls -la "$OUT"
