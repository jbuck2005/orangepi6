#!/bin/bash
# Check a folder of release assets before it is uploaded, or a published release after it is.
#
#   scripts/verify-release.sh <dir> <tag>          the folder that will be uploaded (from scripts/assemble-release.sh)
#   scripts/verify-release.sh --download <tag>     download the published release (exact asset list from GitHub) and
#                                                  check it the same way; run it right after publishing
#
# The folder must hold exactly the expected assets and SHA256SUMS, nothing else. Per track in TRACKS (default every
# track in kernel.conf) it expects, with KV from kernel.conf and REV = DEB_REVISION (default 1):
#   sky1-kernel-<KV>-sky1-<tag>-arm64.tar.xz
#   linux-<KV>-sky1-<tag>-source.tar.xz
#   orangepi6-kernel-<track>_<KV>-<tag without v>-<REV>_arm64.deb
# plus orangepi6-npu_<NPU_UMD_VERSION>-<tag without v>-<REV>_arm64.deb once (NPU=0: none). Then:
#   - SHA256SUMS lists exactly those files, once each, and every hash matches
#   - each kernel tarball: kernel.release = <KV>-sky1, the Image's "Linux version" is the same, the modules directory
#     is lib/modules/<KV>-sky1 and a module's vermagic matches, BUILDINFO names this track, tag, a clean commit;
#     the Image's builder is kernel.conf's neutral BUILD_USER@BUILD_HOST, not somebody's login and host name
#   - every member of both tarballs is owned by 0/0 with no user or group name
#     (these two identity checks only warn for releases up to v2026.12.01, published before they existed)
#   - each kernel .deb: Package, Version, Architecture; the same Image, BUILDINFO and .config as the tarball
#   - each source tarball: its Makefile is Linux <KV>, and its .config is the tarball's
#   - every asset comes from one commit (EXPECT_COMMIT, if given, must be it)
# Exits non-zero on the first failure. Needs tar, xz, dpkg-deb, sha256sum (curl for --download).
set -euo pipefail
REPO=$(cd "$(dirname "$0")/.." && pwd)
RELEASE_REPO=${RELEASE_REPO:-jbuck2005/orangepi6}
die() { echo "verify-release: FAIL: $*" >&2; exit 1; }
ok()  { echo "  ok: $*"; }
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT

conf() {  # $1 = track, $2 = variable: a value from kernel.conf for that track
  KERNEL_TRACK=$1 WORK=/nonexistent bash -c ". '$REPO/kernel.conf' && echo \"\$$2\""
}

if [ "${1:-}" = --download ]; then
  TAG=${2:?usage: $0 --download <tag>}
  command -v curl >/dev/null || die "curl not found"
  DIR=$TMP/download; mkdir -p "$DIR"
  api=https://api.github.com/repos/$RELEASE_REPO/releases/tags/$TAG
  curl -fsSL --retry 4 -o "$TMP/release.json" "$api" || die "cannot read $api (not published yet?)"
  grep -o '"browser_download_url": *"[^"]*"' "$TMP/release.json" | sed 's/.*"\(https[^"]*\)"$/\1/' > "$TMP/urls"
  [ -s "$TMP/urls" ] || die "release $TAG has no assets"
  while read -r u; do
    curl -fsSL --retry 4 -o "$DIR/${u##*/}" "$u" || die "cannot download $u"
  done < "$TMP/urls"
  ok "downloaded $(wc -l < "$TMP/urls") assets of $TAG"
else
  DIR=${1:?usage: $0 <dir> <tag> | --download <tag>}; TAG=${2:?release tag}
  [ -d "$DIR" ] || die "no folder $DIR"
fi
[[ "$TAG" =~ ^v[0-9]{4}\.[0-9]{2}\.[0-9]{2}(\.[0-9]+)?$ ]] || die "release tag '$TAG' is not vYYYY.MM.DD or vYYYY.MM.DD.N"
REL=${TAG#v}
REV=${DEB_REVISION:-1}
[[ "$REV" =~ ^[1-9][0-9]*$ ]] || die "DEB_REVISION must be a number"
TRACKS=${TRACKS:-$(conf 7 KERNEL_TRACKS)}
NPU=${NPU:-1}
echo "== verify $TAG in $DIR: tracks $TRACKS, NPU package $([ "$NPU" = 1 ] && echo yes || echo no), deb revision $REV"

# 1. exactly the expected files
expected=()
for t in $TRACKS; do
  kv=$(conf "$t" KV) || die "unknown track $t"
  expected+=("sky1-kernel-$kv-sky1-$TAG-arm64.tar.xz" "linux-$kv-sky1-$TAG-source.tar.xz" "orangepi6-kernel-${t}_$kv-$REL-${REV}_arm64.deb")
done
[ "$NPU" = 1 ] && expected+=("orangepi6-npu_$(conf 7 NPU_UMD_VERSION)-$REL-${REV}_arm64.deb")
printf '%s\n' "${expected[@]}" | LC_ALL=C sort > "$TMP/expected"
[ "$(sort -u "$TMP/expected" | wc -l)" = "${#expected[@]}" ] || die "TRACKS lists a track twice"
( cd "$DIR" && find . -mindepth 1 -maxdepth 1 -printf '%f\n' ) | LC_ALL=C sort > "$TMP/present"
for x in ${ALLOW_EXTRA:-}; do grep -vxF "$x" "$TMP/present" > "$TMP/p2" || true; mv "$TMP/p2" "$TMP/present"; done
{ cat "$TMP/expected"; echo SHA256SUMS; } | LC_ALL=C sort > "$TMP/want"
if ! cmp -s "$TMP/want" "$TMP/present"; then
  echo "  expected | present:" >&2; diff "$TMP/want" "$TMP/present" | sed -n 's/^[<>]/    &/p' >&2 || true
  die "the folder does not hold exactly the expected assets (< missing, > unexpected)"
fi
ok "${#expected[@]} assets + SHA256SUMS, nothing missing or extra"

# 2. SHA256SUMS: exactly the assets, well formed, every hash right
grep -Evq '^[0-9a-f]{64}  [^ /]+$' "$DIR/SHA256SUMS" && die "SHA256SUMS has a line that is not '<sha256>  <file name>'"
sed 's/^[0-9a-f]*  //' "$DIR/SHA256SUMS" | LC_ALL=C sort > "$TMP/summed"
cmp -s "$TMP/summed" "$TMP/expected" || { diff "$TMP/expected" "$TMP/summed" >&2 || true; die "SHA256SUMS does not list exactly the assets (< missing, > extra)"; }
( cd "$DIR" && sha256sum -c --quiet SHA256SUMS ) || die "a hash in SHA256SUMS does not match its file"
ok "SHA256SUMS lists exactly the assets and every hash matches"

field() { sed -n "s/^$2: //p" "$1" | head -1; }   # $1 = BUILDINFO, $2 = key
image_release() { LC_ALL=C grep -aom1 'Linux version [^ ]*' "$1" | sed 's/^Linux version //'; }
image_builder() { LC_ALL=C grep -aom1 'Linux version [^ ]* ([^)]*)' "$1" | sed 's/^.* (\(.*\))$/\1/'; }
sha() { sha256sum < "$1" | cut -d' ' -f1; }
BUILDER=$(conf 7 BUILD_USER)@$(conf 7 BUILD_HOST)
# every member 0/0, and no user or group name stored (tar -tv prints the name when there is one)
# Releases up to LAST_NAMED_BUILDER were published before the builder's name and ids were kept out; for those the
# two identity checks only warn, so that --download still checks everything else. Newer tags fail.
LAST_NAMED_BUILDER=v2026.12.01
identity_fail() {  # $1 = message
  if [ "$(printf '%s\n%s\n' "$TAG" "$LAST_NAMED_BUILDER" | sort -V | tail -1)" = "$LAST_NAMED_BUILDER" ]; then
    echo "  WARNING: $1 (accepted for $TAG: published before this check existed)" >&2
  else
    die "$1"
  fi
}
check_owner() {  # $1 = tarball
  # awk reads to the end: an early exit would end the pipe, and pipefail would call tar's SIGPIPE a failure
  local bad; bad=$(tar --numeric-owner -tvJf "$DIR/$1" | awk '$2 != "0/0" && !f {print $2 " " $NF; f=1}')
  [ -z "$bad" ] || { identity_fail "$1: a member is not owned by 0/0 ($bad); pack with --owner=0 --group=0 --numeric-owner"; return 0; }
  bad=$(tar -tvJf "$DIR/$1" | awk '$2 != "0/0" && $2 != "root/root" && !f {print $2 " " $NF; f=1}')
  [ -z "$bad" ] || identity_fail "$1: a member carries a user or group name ($bad); pack with --numeric-owner"
}
COMMIT=
check_buildinfo() {  # $1 = BUILDINFO, $2 = track, $3 = what
  local b=$1 c
  [ "$(field "$b" track)" = "$2" ] || die "$3: BUILDINFO track is '$(field "$b" track)', expected $2"
  [ "$(field "$b" tag)" = "$TAG" ] || die "$3: BUILDINFO tag is '$(field "$b" tag)', expected $TAG"
  [ "$(field "$b" dirty)" = no ] || die "$3: built from a work tree with local changes (BUILDINFO dirty: $(field "$b" dirty))"
  c=$(field "$b" commit)
  [[ "$c" =~ ^[0-9a-f]{40}$ ]] || die "$3: BUILDINFO has no full commit"
  [ -z "$COMMIT" ] || [ "$c" = "$COMMIT" ] || die "$3: built from $c, other assets from $COMMIT"
  COMMIT=$c
  if [ -n "${EXPECT_COMMIT:-}" ]; then case "$c" in "$EXPECT_COMMIT"*) ;; *) die "$3: built from $c, expected $EXPECT_COMMIT" ;; esac; fi
}

for t in $TRACKS; do
  kv=$(conf "$t" KV); krel=$kv-sky1; d=$TMP/$t; mkdir -p "$d/tar" "$d/deb" "$d/src"
  # 3. kernel tarball
  a=sky1-kernel-$krel-$TAG-arm64.tar.xz; L=linux-$kv
  tar -C "$d/tar" -xJf "$DIR/$a" "$L/include/config/kernel.release" "$L/BUILDINFO" "$L/arch/arm64/boot/Image" \
    "$L/.config" "$L/arch/arm64/boot/dts/cix/sky1-orangepi-6.dtb" "$L/modinst/lib/modules/$krel/modules.order" \
    2>"$d/err" || die "$a: missing files ($(head -3 "$d/err" | tr '\n' ' '))"
  T=$d/tar/$L
  [ "$(cat "$T/include/config/kernel.release")" = "$krel" ] || die "$a: kernel.release is $(cat "$T/include/config/kernel.release"), expected $krel"
  [ "$(image_release "$T/arch/arm64/boot/Image")" = "$krel" ] || die "$a: the Image says 'Linux version $(image_release "$T/arch/arm64/boot/Image")', expected $krel"
  check_buildinfo "$T/BUILDINFO" "$t" "$a"
  [ "$(image_builder "$T/arch/arm64/boot/Image")" = "$BUILDER" ] \
    || identity_fail "$a: the Image says it was built by '$(image_builder "$T/arch/arm64/boot/Image")', expected $BUILDER (a builder's user@host must not be published)"
  m=$(head -1 "$T/modinst/lib/modules/$krel/modules.order")
  [ -n "$m" ] || die "$a: empty modules.order"
  tar -C "$d/tar" -xJf "$DIR/$a" "$L/modinst/lib/modules/$krel/$m" 2>/dev/null || die "$a: module $m listed but missing"
  mf=$d/tar/$L/modinst/lib/modules/$krel/$m
  case "$m" in *.zst) cat_m=(zstd -dc) ;; *.xz) cat_m=(xz -dc) ;; *.gz) cat_m=(gzip -dc) ;; *) cat_m=(cat) ;; esac
  # grep -c reads to the end (grep -q would end the pipe early, and pipefail would call that a failure)
  [ "$("${cat_m[@]}" "$mf" | LC_ALL=C grep -ac "vermagic=$krel ")" -gt 0 ] || die "$a: module $m is not built for $krel"
  check_owner "$a"
  ok "$a: $krel, Image and modules match, built by $BUILDER, members 0/0, track $t, commit ${COMMIT:0:12}"
  # 4. kernel .deb
  p=orangepi6-kernel-$t; v=$kv-$REL-$REV; a=${p}_${v}_arm64.deb
  [ "$(dpkg-deb -f "$DIR/$a" Package)" = "$p" ] || die "$a: Package is $(dpkg-deb -f "$DIR/$a" Package), expected $p"
  [ "$(dpkg-deb -f "$DIR/$a" Version)" = "$v" ] || die "$a: Version is $(dpkg-deb -f "$DIR/$a" Version), expected $v"
  [ "$(dpkg-deb -f "$DIR/$a" Architecture)" = arm64 ] || die "$a: not arm64"
  K=./usr/lib/orangepi6/$krel/$L
  dpkg-deb --fsys-tarfile "$DIR/$a" | tar -C "$d/deb" -x "$K/arch/arm64/boot/Image" "$K/BUILDINFO" "$K/.config" \
    "$K/include/config/kernel.release" "./usr/lib/modules/$krel/modules.order" "./usr/share/orangepi6/kernel.conf" 2>"$d/err" \
    || die "$a: missing files ($(head -3 "$d/err" | tr '\n' ' '))"
  [ "$(sha "$d/deb/$K/arch/arm64/boot/Image")" = "$(sha "$T/arch/arm64/boot/Image")" ] || die "$a: its Image is not the tarball's"
  cmp -s "$d/deb/$K/BUILDINFO" "$T/BUILDINFO" || die "$a: its BUILDINFO is not the tarball's"
  cmp -s "$d/deb/$K/.config" "$T/.config" || die "$a: its .config is not the tarball's"
  [ "$(cat "$d/deb/$K/include/config/kernel.release")" = "$krel" ] || die "$a: kernel.release is not $krel"
  # read, never run: a downloaded package is not trusted code
  grep -Eq "^ *KV=$kv( |$)" "$d/deb/usr/share/orangepi6/kernel.conf" || die "$a: its kernel.conf does not name $kv"
  ok "$a: $p $v, same kernel as the tarball"
  # 5. source tarball
  a=linux-$krel-$TAG-source.tar.xz
  tar -C "$d/src" -xJf "$DIR/$a" "$L/Makefile" "$L/.config" "$L/arch/arm64/boot/dts/cix/sky1-orangepi-6.dts" 2>"$d/err" \
    || die "$a: missing files ($(head -3 "$d/err" | tr '\n' ' '))"
  mk=$(awk -F' *= *' '$1=="VERSION"{v=$2} $1=="PATCHLEVEL"{p=$2} $1=="SUBLEVEL"{s=$2} END{print v"."p"."s}' "$d/src/$L/Makefile")
  [ "$mk" = "$kv" ] || die "$a: its Makefile is Linux $mk, expected $kv"
  cmp -s "$d/src/$L/.config" "$T/.config" || die "$a: its .config is not the built kernel's"
  check_owner "$a"
  ok "$a: Linux $kv source with the built .config, members 0/0"
  rm -rf "$d"
done

# 6. NPU package
if [ "$NPU" = 1 ]; then
  nv=$(conf 7 NPU_UMD_VERSION)-$REL-$REV; a=orangepi6-npu_${nv}_arm64.deb
  [ "$(dpkg-deb -f "$DIR/$a" Package)" = orangepi6-npu ] || die "$a: wrong Package"
  [ "$(dpkg-deb -f "$DIR/$a" Version)" = "$nv" ] || die "$a: Version is $(dpkg-deb -f "$DIR/$a" Version), expected $nv"
  [ "$(dpkg-deb -f "$DIR/$a" Architecture)" = arm64 ] || die "$a: not arm64"
  [ "$(dpkg-deb -c "$DIR/$a" | grep -c '\./usr/bin/npu-run$')" -gt 0 ] || die "$a: no /usr/bin/npu-run"
  ok "$a"
fi
echo "VERIFIED $TAG: ${#expected[@]} assets, tracks $TRACKS, commit $COMMIT, SHA256SUMS $(sha "$DIR/SHA256SUMS")"
