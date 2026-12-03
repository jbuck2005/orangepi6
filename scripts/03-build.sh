#!/bin/bash
# -j6 on purpose: a full 12-core build hard-crashed the board once.
set -euo pipefail
REPO=$(cd "$(dirname "$0")/.." && pwd)
# shellcheck disable=SC1091
. "$REPO/kernel.conf"; . "$REPO/scripts/lib-guard.sh"
WORK=${WORK:-$HOME/sky1-build}
guard_track_explicit "building the kernel"
# the tree must be the one 02-fetch-patch.sh made for this track from this checkout's patches
guard_check_tree "$WORK/linux-$KV" source
# the pre-build checklist (docs/BOOT-PREFLIGHT.md): config, patches kept on both tracks, -j6, one build at a time
bash "$REPO/scripts/preflight-build.sh" || guard_die "build preflight failed (above); nothing was built"
cd "$WORK/linux-$KV"
echo "== kernel track $KERNEL_TRACK: building Linux $KV in $WORK/linux-$KV"
# shellcheck disable=SC1091
. "$WORK/env.sh"
# fixed, neutral builder identity (kernel.conf) instead of this machine's user and host name
export KBUILD_BUILD_USER=$BUILD_USER KBUILD_BUILD_HOST=$BUILD_HOST
make HOSTCC="$HOSTCC" CC="$CC" -j"${JOBS:-6}" Image modules dtbs 2>&1 | tee "$WORK/build-$KV.log"
# a reset soon after a build once left every .ko zero-length (ext4 delayed allocation): flush now
sync
ls -la arch/arm64/boot/Image arch/arm64/boot/dts/cix/sky1-orangepi-6.dtb
# the Image must be the kernel this track asks for, and the modules must carry the same release
KREL=$(cat include/config/kernel.release)
[ "$KREL" = "$KV$LOCALVER" ] || guard_die "built kernel.release is $KREL, expected $KV$LOCALVER"
[ "$(guard_image_release arch/arm64/boot/Image)" = "$KREL" ] || guard_die "the Image's version string is not $KREL"
[ "$(guard_image_builder arch/arm64/boot/Image)" = "$BUILD_USER@$BUILD_HOST" ] \
  || guard_die "the Image says it was built by '$(guard_image_builder arch/arm64/boot/Image)', not $BUILD_USER@$BUILD_HOST (KBUILD_BUILD_USER/HOST not applied)"
m=$(sed -n '1{s/\.o$/.ko/;p}' modules.order)
if [ -z "$m" ] || ! LC_ALL=C grep -aq "vermagic=$KREL " "$m"; then guard_die "module ${m:-?} is not built for $KREL"; fi
guard_record_build "$WORK/linux-$KV"
guard_check_tree "$WORK/linux-$KV" built
sync
echo "== built $KREL (track $KERNEL_TRACK)"
