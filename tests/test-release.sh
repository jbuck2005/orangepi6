#!/bin/bash
# End to end on stub kernels, both tracks: package-release.sh -> assemble-release.sh -> verify-release.sh, then
# every way a wrong asset could slip into a release (wrong track, version, commit, extra or missing file, bad sums).
# make is stubbed (modules_install only) and the kernel.org tarballs are tiny stand-ins; everything else is the real
# scripts, kernel.conf and dpkg-deb.
. "$(dirname "$0")/lib.sh"
command -v dpkg-deb >/dev/null || { echo "  skip: dpkg-deb not installed"; exit 0; }
make_repo
TAG=v2026.12.02
# tiny patch sets in place of the real ones (the stand-in tarball has none of the kernel's files)
mkpatch() {  # $1 = file to write, $2 = name: a patch that adds the file <name>.c
  printf -- 'diff --git a/%s.c b/%s.c\nnew file mode 100644\n--- /dev/null\n+++ b/%s.c\n@@ -0,0 +1 @@\n+int %s;\n' "$2" "$2" "$2" "$2" > "$1"
}
# the folders as kernel.conf names them, so this test follows a move of either track to a new kernel version
P7=$(KERNEL_TRACK=7 WORK=/nonexistent bash -c ". '$R/kernel.conf' && echo \$LOCAL_PATCHES")
P618=$(KERNEL_TRACK=6.18 WORK=/nonexistent bash -c ". '$R/kernel.conf' && echo \$SKY1_REFRESHED")
rm -rf "${R:?}/$P7" "${R:?}/$P618"; mkdir -p "$R/$P7" "$R/$P618/post"
mkpatch "$R/$P7/0001-seven.patch" seven
mkpatch "$R/$P618/post/0001-post.patch" post618
commit_repo "stub patches"

# stub make: only what package-release.sh calls (modules_install)
mkdir -p "$T/bin"
cat > "$T/bin/make" <<'MK'
#!/bin/bash
dir= mp=
for a in "$@"; do case "$a" in INSTALL_MOD_PATH=*) mp=${a#*=} ;; esac; done
while [ $# -gt 0 ]; do [ "$1" = -C ] && dir=$2; shift; done
krel=$(cat "$dir/include/config/kernel.release"); m=$mp/lib/modules/$krel
mkdir -p "$m/kernel/drivers"; printf 'kernel/drivers/x.ko\n' > "$m/modules.order"; echo kernel/drivers/y.ko > "$m/modules.builtin"
printf 'x\0vermagic=%s SMP preempt mod_unload aarch64\0' "$krel" > "$m/kernel/drivers/x.ko"
MK
chmod +x "$T/bin/make"; export PATH=$T/bin:$PATH

# build_track <work> <track>: the stand-in kernel.org tarball, a patched + stamped tree, a recorded build
build_track() {
  # KV and the tarball's name (KSRC: linux-X.Y for a mainline X.Y.0) from the repository under test
  local w=$1 t=$2 kv ks; read -r kv ks < <(KERNEL_TRACK=$t WORK=/nonexistent bash -c ". '$R/kernel.conf' && echo \$KV \$KSRC")
  local L=linux-$kv
  mkdir -p "$w/x/$L/arch/arm64/boot/dts/cix" "$w/x/$L/drivers/gpu/drm/panthor" "$w/x/$L/drivers/net/ethernet/realtek/r8125"
  IFS=. read -r a b c <<<"$kv"
  printf 'VERSION = %s\nPATCHLEVEL = %s\nSUBLEVEL = %s\n' "$a" "$b" "$c" > "$w/x/$L/Makefile"
  echo "int x;" > "$w/x/$L/hello.c"; : > "$w/x/$L/arch/arm64/boot/dts/cix/Makefile"
  echo p > "$w/x/$L/drivers/gpu/drm/panthor/panthor_device.c"; echo r > "$w/x/$L/drivers/net/ethernet/realtek/r8125/r8125_n.c"
  [ "$ks" = "$kv" ] || mv "$w/x/$L" "$w/x/linux-$ks"
  tar -C "$w/x" -cJf "$w/linux-$ks.tar.xz" "linux-$ks"; mv "$w/x/linux-$ks" "$w/$L"; rmdir "$w/x"
  make_linux_sky1 "$w"; mkpatch "$w/linux-sky1/patches/0001-sky1.patch" sky1
  git -C "$w/linux-sky1" add -A; git -C "$w/linux-sky1" -c user.name=t -c user.email=t@t commit -qm p
  printf '# system toolchain\nexport CC=gcc\nexport HOSTCC=gcc\n' > "$w/env.sh"
  ( cd "$w/$L" && REPO=$R WORK=$w KERNEL_TRACK=$t bash -c "
      set -e; . '$R/kernel.conf'; . '$R/scripts/lib-patch.sh'; . '$R/scripts/lib-guard.sh'
      apply_sky1_patches '$w/linux-sky1' '$w/patch.log' >/dev/null
      cp '$R/dts/sky1-orangepi-6.dts' arch/arm64/boot/dts/cix/
      echo 'dtb-\$(CONFIG_ARCH_CIX) += sky1-orangepi-6.dtb' >> arch/arm64/boot/dts/cix/Makefile
      echo 'CONFIG_LOCALVERSION=\"-sky1\"' > .config
      mkdir -p include/config; echo $kv-sky1 > include/config/kernel.release
      guard_write_source_stamp '$w/$L' '$w/linux-sky1'
      printf 'MZ\0Linux version %s ($(builder)) #1 SMP\0' $kv-sky1 > arch/arm64/boot/Image
      echo dtb > arch/arm64/boot/dts/cix/sky1-orangepi-6.dtb
      guard_record_build '$w/$L'" ) || return 1
  [ "$t" != 7 ] || [ -f "$w/$L/seven.c" ] || return 1
}
W7=$T/b7; W6=$T/b6; mkdir -p "$W7" "$W6"
build_track "$W7" 7 && build_track "$W6" 6.18 && pass "stub builds for both tracks" || { fail "stub build"; exit 1; }

expect_ok "package-release.sh, track 7" env KERNEL_TRACK=7 WORK="$W7" NPU_DEB=0 bash "$R/scripts/package-release.sh" "$TAG"
grep -q "VERIFIED $TAG" "$T/out" && pass "  ... and it verified its own assets" || fail "package-release did not verify"
expect_ok "package-release.sh, track 6.18" env KERNEL_TRACK=6.18 WORK="$W6" NPU_DEB=0 bash "$R/scripts/package-release.sh" "$TAG"
D7=$W7/release-7; D6=$W6/release-6.18
[ "$(sed -n 's/^track: //p' <(tar -xJOf "$D7/sky1-kernel-$(kv_of 7)-sky1-$TAG-arm64.tar.xz" "linux-$(kv_of 7)/BUILDINFO"))" = 7 ] \
  && pass "BUILDINFO records the track" || fail "BUILDINFO track"
[ "$(tar -xJOf "$D7/sky1-kernel-$(kv_of 7)-sky1-$TAG-arm64.tar.xz" "linux-$(kv_of 7)/BUILDINFO" | sed -n 's/^commit: //p')" = "$(git -C "$R" rev-parse HEAD)" ] \
  && pass "BUILDINFO records the full commit" || fail "BUILDINFO commit"

# the NPU package needs the board; a stand-in with the right control fields goes in the 7 folder
nv=$(KERNEL_TRACK=7 WORK=/nonexistent bash -c ". '$R/kernel.conf'; echo \$NPU_UMD_VERSION")-${TAG#v}-1
mkdir -p "$T/npu/DEBIAN" "$T/npu/usr/bin"; echo x > "$T/npu/usr/bin/npu-run"
printf 'Package: orangepi6-npu\nVersion: %s\nArchitecture: arm64\nMaintainer: t <t@t>\nDescription: t\n' "$nv" > "$T/npu/DEBIAN/control"
dpkg-deb --root-owner-group --build "$T/npu" "$D7/orangepi6-npu_${nv}_arm64.deb" >/dev/null
( cd "$D7" && sha256sum -- *.tar.xz *.deb > SHA256SUMS ); sed -i 's/^npu=0/npu=1/' "$D7/MANIFEST"

OUT=$T/rel
expect_ok "assemble-release.sh combines and verifies both tracks" bash "$R/scripts/assemble-release.sh" "$TAG" "$OUT" "$D7" "$D6"
[ "$(ls "$OUT" | wc -l)" = 8 ] && pass "7 assets + SHA256SUMS" || fail "asset count $(ls "$OUT" | wc -l)"
expect_ok "verify-release.sh passes on the combined folder" bash "$R/scripts/verify-release.sh" "$OUT" "$TAG"

# assembly refusals
expect_fail "assemble: one track only" "no build of track" bash "$R/scripts/assemble-release.sh" "$TAG" "$T/a1" "$D7"
expect_fail "assemble: the same track twice" "given twice" bash "$R/scripts/assemble-release.sh" "$TAG" "$T/a2" "$D7" "$D7"
expect_fail "assemble: wrong tag" "was packaged for" bash "$R/scripts/assemble-release.sh" v2026.12.03 "$T/a3" "$D7" "$D6"
expect_fail "assemble: not into a full folder" "is not empty" bash "$R/scripts/assemble-release.sh" "$TAG" "$OUT" "$D7" "$D6"
cp -a "$D6" "$T/d6c"; sed -i 's/^commit=.*/commit=0000000000000000000000000000000000000000/' "$T/d6c/MANIFEST"
expect_fail "assemble: tracks from different commits" "from commit" bash "$R/scripts/assemble-release.sh" "$TAG" "$T/a4" "$D7" "$T/d6c"
cp -a "$D6" "$T/d6n"; sed -i 's/^npu=0/npu=1/' "$T/d6n/MANIFEST"
expect_fail "assemble: two NPU packages" "exactly one must" bash "$R/scripts/assemble-release.sh" "$TAG" "$T/a5" "$D7" "$T/d6n"

# verify refusals, each on a fresh copy of the good folder
V() { rm -rf "$T/v"; cp -a "$OUT" "$T/v"; }
resum() { ( cd "$T/v" && sha256sum -- *.tar.xz *.deb > SHA256SUMS ); }
k7=sky1-kernel-$(kv_of 7)-sky1-$TAG-arm64.tar.xz; k6=sky1-kernel-$(kv_of 6.18)-sky1-$TAG-arm64.tar.xz
V; rm "$T/v/$k6"; resum
expect_fail "verify: a missing asset" "not hold exactly" bash "$R/scripts/verify-release.sh" "$T/v" "$TAG"
V; echo x > "$T/v/notes.txt"
expect_fail "verify: an extra file" "not hold exactly" bash "$R/scripts/verify-release.sh" "$T/v" "$TAG"
V; printf '\0' | dd of="$T/v/$k7" bs=1 seek=100 conv=notrunc 2>/dev/null
expect_fail "verify: a corrupted asset" "does not match" bash "$R/scripts/verify-release.sh" "$T/v" "$TAG"
V; sed -i '1d' "$T/v/SHA256SUMS"
expect_fail "verify: SHA256SUMS missing a line" "does not list exactly" bash "$R/scripts/verify-release.sh" "$T/v" "$TAG"
V; echo "$(sha256sum < "$T/v/$k7" | cut -d' ' -f1)  extra.bin" >> "$T/v/SHA256SUMS"
expect_fail "verify: SHA256SUMS with an extra line" "does not list exactly" bash "$R/scripts/verify-release.sh" "$T/v" "$TAG"
# the incident: a 6.18 kernel under the kernel 7 name
retar() {  # $1 = asset, $2 = sed on BUILDINFO or "" , $3 = file to replace with $4 contents
  local a=$1 L; L=$(tar -tJf "$T/v/$a" | head -1 | cut -d/ -f1)
  rm -rf "$T/x"; mkdir "$T/x"; tar -C "$T/x" -xJf "$T/v/$a"
  [ -z "$2" ] || sed -i "$2" "$T/x/$L/BUILDINFO"
  [ -z "${3:-}" ] || printf '%s' "$4" > "$T/x/$L/$3"
  tar -C "$T/x" ${RETAR_OWNER---owner=0 --group=0 --numeric-owner} -cJf "$T/v/$a" "$L"; resum
}
V; rm "$T/v/$k7"; cp "$OUT/$k6" "$T/v/$k7"; resum
expect_fail "verify: a 6.18 kernel under the kernel 7 name" "missing files|kernel.release is" bash "$R/scripts/verify-release.sh" "$T/v" "$TAG"
V; retar "$k7" "" include/config/kernel.release "$(kv_of 6.18)-sky1"
expect_fail "verify: wrong kernel.release in a tarball" "kernel.release is" bash "$R/scripts/verify-release.sh" "$T/v" "$TAG"
V; retar "$k7" "" arch/arm64/boot/Image "Linux version $(kv_of 6.18)-sky1 ($(builder))"
expect_fail "verify: wrong Image version string" "the Image says" bash "$R/scripts/verify-release.sh" "$T/v" "$TAG"
# privacy: the builder's user@host in the Image, the builder's uid or login name on tar members
V; retar "$k7" "" arch/arm64/boot/Image "Linux version $(kv_of 7)-sky1 (alice@workstation) #1 SMP"
expect_fail "verify: an Image with a builder's user@host" "built by 'alice@workstation'" bash "$R/scripts/verify-release.sh" "$T/v" "$TAG"
V; RETAR_OWNER="--owner=1000 --group=1000 --numeric-owner" retar "$k7" ""
expect_fail "verify: tar members owned by a user id" "not owned by 0/0" bash "$R/scripts/verify-release.sh" "$T/v" "$TAG"
# a release published before the identity checks existed only gets a warning for them
identity_fail_fn() { sed -n '/^LAST_NAMED_BUILDER=/,/^}/p' "$R/scripts/verify-release.sh"; }
old_tag() { ( die() { echo "FAIL: $*"; exit 1; }; eval "$(identity_fail_fn)"; TAG=$1; identity_fail "named builder" ) 2>&1; }
expect_ok "verify: v2026.12.01 only warns about a named builder" old_tag v2026.12.01
expect_ok "verify: an older release only warns too" old_tag v2026.11.24
expect_fail "verify: a newer release fails on a named builder" "FAIL: named builder" old_tag v2026.12.01.1
V; RETAR_OWNER="--owner=alice:0 --group=alice:0" retar "linux-$(kv_of 6.18)-sky1-$TAG-source.tar.xz" ""
expect_fail "verify: tar members carrying a login name" "carries a user or group name" bash "$R/scripts/verify-release.sh" "$T/v" "$TAG"
V; retar "$k7" 's/^track: .*/track: 6.18/'
expect_fail "verify: BUILDINFO names the wrong track" "BUILDINFO track is" bash "$R/scripts/verify-release.sh" "$T/v" "$TAG"
V; retar "$k6" 's/^commit: .*/commit: 1111111111111111111111111111111111111111/'
expect_fail "verify: assets from two commits" "other assets from|built from" bash "$R/scripts/verify-release.sh" "$T/v" "$TAG"
V; retar "$k7" 's/^dirty: .*/dirty: yes/'
expect_fail "verify: built from a dirty tree" "local changes" bash "$R/scripts/verify-release.sh" "$T/v" "$TAG"
V; retar "$k7" 's/^tag: .*/tag: v2026.11.25/'
expect_fail "verify: BUILDINFO from another tag" "BUILDINFO tag is" bash "$R/scripts/verify-release.sh" "$T/v" "$TAG"
V
expect_fail "verify: EXPECT_COMMIT not the build commit" "expected deadbeef" env EXPECT_COMMIT=deadbeef bash "$R/scripts/verify-release.sh" "$T/v" "$TAG"
expect_ok "verify: EXPECT_COMMIT = the build commit (short)" env EXPECT_COMMIT="$(git -C "$R" rev-parse --short HEAD)" bash "$R/scripts/verify-release.sh" "$T/v" "$TAG"
expect_fail "verify: deb revision 2 expected, 1 present" "not hold exactly" env DEB_REVISION=2 bash "$R/scripts/verify-release.sh" "$T/v" "$TAG"
expect_fail "verify: wrong tag" "not hold exactly" bash "$R/scripts/verify-release.sh" "$T/v" v2026.12.03
# a kernel .deb whose contents are the other track's kernel
d7=orangepi6-kernel-7_$(kv_of 7)-${TAG#v}-1_arm64.deb; d6=orangepi6-kernel-6.18_$(kv_of 6.18)-${TAG#v}-1_arm64.deb
V; cp "$OUT/$d6" "$T/v/$d7"; resum
expect_fail "verify: the 6.18 .deb under the kernel 7 name" "Package is|Version is" bash "$R/scripts/verify-release.sh" "$T/v" "$TAG"

[ "$(dpkg-deb -c "$OUT/$d7" | grep -c '\./usr/lib/udev/rules.d/60-sky1-npu.rules$')" = 1 ] && pass "the kernel .deb ships the NPU udev rule" || fail "no udev rule in the kernel .deb"
# the kernel .deb's preinst carries the shared board check (it runs before the package's files exist)
rm -rf "$T/ctl"; dpkg-deb -e "$OUT/$d7" "$T/ctl"
mkdir -p "$T/dmi" "$T/pc" "$T/pci/0000:61:00.0" "$T/nopci" "$T/gbin"; echo "CIX Board" > "$T/dmi/board_name"; echo "Some PC" > "$T/pc/board_name"
echo 0x8125 > "$T/pci/0000:61:00.0/device"; printf '#!/bin/sh\n' > "$T/gbin/grub-mkconfig"; chmod +x "$T/gbin/grub-mkconfig"
pre() { env PATH="$T/gbin:$PATH" "$@" bash "$T/ctl/preinst" install; }
! grep -q '@BOARD_CHECK@' "$T/ctl/preinst" && bash -n "$T/ctl/preinst" && pass "preinst: the board check is filled in" || fail "preinst template not filled"
expect_ok "preinst: an Orange Pi 6 passes" pre SKY1_DMI_DIR="$T/dmi" SKY1_PCI_DIR="$T/pci"
expect_fail "preinst: another machine is refused" "not a CIX Sky1 board" pre SKY1_DMI_DIR="$T/pc" SKY1_PCI_DIR="$T/pci"
expect_fail "preinst: a CIX board without RTL8125 (the Plus) is refused" "non-Plus" pre SKY1_DMI_DIR="$T/dmi" SKY1_PCI_DIR="$T/nopci"
expect_ok "preinst: SKY1_FORCE=1 overrides" pre SKY1_FORCE=1 SKY1_DMI_DIR="$T/pc" SKY1_PCI_DIR="$T/nopci"

# the shipped source must be the built one in every file the patches touch (not only a fixed handful)
grep -q 'the source matches the built tree in the 2 files the patches touch' <(env KERNEL_TRACK=6.18 WORK="$W6" NPU_DEB=0 bash "$R/scripts/package-release.sh" "$TAG" 2>&1) \
  && pass "package-release compares the files the series touches (6.18: the linux-sky1 series and the post patches)" || fail "no comparison of the series' files"
f7=$W7/linux-$(kv_of 7)/seven.c; cp -p "$f7" "$T/seven.c"; echo "int changed;" >> "$f7"
expect_fail "package-release: a patched file changed in the built tree after the build" "source differs from the built tree: seven.c" \
  env KERNEL_TRACK=7 WORK="$W7" NPU_DEB=0 bash "$R/scripts/package-release.sh" "$TAG"
cp -p "$T/seven.c" "$f7"
# package-deb's template fill: a value with & in it (bash 5.2 patsub_replacement) stays as it is
# shellcheck disable=SC2034  # KREL is read by fill
( eval "$(sed -n '/^fill() {/p' "$R/scripts/package-deb.sh")"; printf 'x=@KREL@\n' > "$T/fill.in"; KREL='a&b'; fill "$T/fill.in" "$T/fill.out" )
[ "$(cat "$T/fill.out")" = 'x=a&b' ] && pass "package-deb fill keeps an & in a value" || fail "fill: $(cat "$T/fill.out")"
mkdir -p "$T/ubin"; printf '#!/bin/bash\nfor a; do case "$a" in http*) echo "curl $a" >&2 ;; esac; done\nexit 22\n' > "$T/ubin/curl"; chmod +x "$T/ubin/curl"
expect_fail "package-deb from-release downloads from RELEASE_URL" "curl https://mirror.example.invalid/rel/SHA256SUMS" \
  env PATH="$T/ubin:$PATH" RELEASE_URL=https://mirror.example.invalid/rel KERNEL_TRACK=7 bash "$R/scripts/package-deb.sh" from-release "$TAG" "$T/debout"

# package-release refusals on a real stub tree
expect_fail "package-release: tree from another commit" "was made from commit" \
  bash -c "echo '# doc' >> '$R/README.md' && git -C '$R' -c user.name=t -c user.email=t@t commit -qam doc && KERNEL_TRACK=7 WORK='$W7' NPU_DEB=0 bash '$R/scripts/package-release.sh' $TAG"
git -C "$R" reset -q --hard HEAD~1
echo "# local" >> "$R/README.md"
expect_fail "package-release: dirty checkout" "local changes" env KERNEL_TRACK=7 WORK="$W7" NPU_DEB=0 bash "$R/scripts/package-release.sh" "$TAG"
git -C "$R" checkout -q -- README.md
expect_fail "package-release: EXPECT_COMMIT mismatch" "not EXPECT_COMMIT" env EXPECT_COMMIT=deadbeef KERNEL_TRACK=7 WORK="$W7" NPU_DEB=0 bash "$R/scripts/package-release.sh" "$TAG"
expect_fail "package-release: KERNEL_TRACK=7 in a folder with only 6.18" "no kernel tree" env KERNEL_TRACK=7 WORK="$W6" NPU_DEB=0 bash "$R/scripts/package-release.sh" "$TAG"
printf 'MZ\0Linux version %s-sky1 (%s) #2\0' "$(kv_of 7)" "$(builder)" > "$W7/linux-$(kv_of 7)/arch/arm64/boot/Image"
expect_fail "package-release: Image rebuilt outside setup.sh" "Image changed after" env KERNEL_TRACK=7 WORK="$W7" NPU_DEB=0 bash "$R/scripts/package-release.sh" "$TAG"
expect_fail "package-deb: KERNEL_TRACK disagrees with the tree" "but .* is $(kv_of 6.18)-sky1" \
  env KERNEL_TRACK=7 bash "$R/scripts/package-deb.sh" kernel "$W6/linux-$(kv_of 6.18)" "$TAG" "$T/debout"
expect_fail "package-deb from-release needs a track" "needs the track" env -u KERNEL_TRACK bash "$R/scripts/package-deb.sh" from-release "$TAG" "$T/debout"

# Kernel 7 on a mainline release (the day Linus Torvalds tags X.Y): KV=X.Y.0, but kernel.org's tarball is linux-X.Y
# and unpacks to linux-X.Y/. The release is built and packaged as X.Y.0 all the same.
git -C "$R" reset -q --hard; git -C "$R" clean -qfd
sed -i 's/^    KV=7\.[0-9.]*  /    KV=7.4.0  /' "$R/kernel.conf"; commit_repo "kernel 7 on mainline 7.4"
W74=$T/b74; mkdir -p "$W74"
build_track "$W74" 7 && pass "stub build for kernel 7 on mainline 7.4.0" || fail "stub build 7.4.0"
[ -f "$W74/linux-7.4.tar.xz" ] && [ -d "$W74/linux-7.4.0" ] && pass "  tarball linux-7.4.tar.xz, tree linux-7.4.0" || fail "7.4.0 stub layout: $(ls "$W74")"
expect_ok "package-release.sh, track 7 on 7.4.0" env KERNEL_TRACK=7 WORK="$W74" NPU_DEB=0 bash "$R/scripts/package-release.sh" "$TAG"
grep -q "VERIFIED $TAG" "$T/out" && pass "  ... and it verified its own assets" || fail "7.4.0: package-release did not verify"
D74=$W74/release-7
[ -f "$D74/sky1-kernel-7.4.0-sky1-$TAG-arm64.tar.xz" ] && [ -f "$D74/linux-7.4.0-sky1-$TAG-source.tar.xz" ] \
  && pass "  assets are named 7.4.0-sky1" || fail "7.4.0 assets: $(ls "$D74")"
tar -tJf "$D74/linux-7.4.0-sky1-$TAG-source.tar.xz" | grep >/dev/null '^linux-7\.4\.0/seven\.c$' \
  && pass "  the source tarball holds the patched tree as linux-7.4.0/" || fail "7.4.0 source tarball layout"
done_testing
