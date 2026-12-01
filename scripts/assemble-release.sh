#!/bin/bash
# Combine the per-track outputs of scripts/package-release.sh into the one folder that is uploaded, and check it.
#
#   scripts/assemble-release.sh <tag> <outdir> <track dir>...
#   e.g. scripts/assemble-release.sh v2026.11.29 ~/release-v2026.11.29 ~/sky1-build-7/release-7 ~/sky1-build-6.18/release-6.18
#
# Refuses (and writes nothing) unless: every track dir has a MANIFEST from package-release.sh for this tag; they all
# come from one commit and one deb revision; together they cover every track in kernel.conf exactly once; exactly one
# of them carries the NPU package; and each dir's own SHA256SUMS matches its files. Copies only the files those
# SHA256SUMS list, writes a fresh SHA256SUMS, then runs scripts/verify-release.sh on the result.
set -euo pipefail
REPO=$(cd "$(dirname "$0")/.." && pwd)
die() { echo "assemble-release: FAIL: $*" >&2; exit 1; }
TAG=${1:?usage: $0 <tag> <outdir> <track dir>...}; OUT=${2:?outdir}; shift 2
[ $# -ge 1 ] || die "no track dirs given"
[[ "$TAG" =~ ^v[0-9]{4}\.[0-9]{2}\.[0-9]{2}(\.[0-9]+)?$ ]] || die "release tag '$TAG' is not vYYYY.MM.DD or vYYYY.MM.DD.N"
m() { sed -n "s/^$2=//p" "$1/MANIFEST" | tail -1; }
ALL=$(KERNEL_TRACK=7 WORK=/nonexistent bash -c ". '$REPO/kernel.conf' && echo \$KERNEL_TRACKS")
commit='' rev='' tracks='' npu=0
for d in "$@"; do
  [ -f "$d/MANIFEST" ] || die "$d has no MANIFEST (not made by package-release.sh)"
  [ "$(m "$d" tag)" = "$TAG" ] || die "$d was packaged for $(m "$d" tag), not $TAG"
  t=$(m "$d" track)
  case " $tracks " in *" $t "*) die "track $t given twice" ;; esac
  tracks="$tracks $t"
  [ -z "$commit" ] || [ "$(m "$d" commit)" = "$commit" ] || die "$d is from commit $(m "$d" commit), the others from $commit"
  commit=$(m "$d" commit)
  [ -z "$rev" ] || [ "$(m "$d" deb_revision)" = "$rev" ] || die "$d has deb revision $(m "$d" deb_revision), the others $rev"
  rev=$(m "$d" deb_revision)
  [ "$(m "$d" npu)" = 1 ] && npu=$((npu + 1))
  ( cd "$d" && sha256sum -c --quiet SHA256SUMS ) || die "$d: its files do not match its SHA256SUMS"
done
for t in $ALL; do case " $tracks " in *" $t "*) ;; *) die "no build of track $t given (need every track: $ALL)" ;; esac; done
for t in $tracks; do case " $ALL " in *" $t "*) ;; *) die "unknown track $t" ;; esac; done
[ "$npu" = 1 ] || die "$npu of the track dirs carry the NPU package; exactly one must (NPU_DEB=0 for the others)"
if [ -e "$OUT" ] && [ -n "$(ls -A "$OUT")" ]; then die "$OUT is not empty"; fi
mkdir -p "$OUT"
for d in "$@"; do
  sed 's/^[0-9a-f]*  //' "$d/SHA256SUMS" | while read -r f; do
    [ ! -e "$OUT/$f" ] || die "$f is in two track dirs"
    cp -p "$d/$f" "$OUT/$f"
  done
done
( cd "$OUT" && sha256sum -- *.tar.xz *.deb > SHA256SUMS )
cat "$OUT/SHA256SUMS"
EXPECT_COMMIT=$commit DEB_REVISION=$rev NPU=1 TRACKS=$ALL "$REPO/scripts/verify-release.sh" "$OUT" "$TAG"
