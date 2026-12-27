#!/bin/bash
# What the kernel is built from is pinned exactly: the linux-sky1 commit in full, and the key that must have
# signed the kernel.org tarball by fingerprint (scripts/02-fetch-patch.sh, guard_check_sig in scripts/lib-guard.sh).
. "$(dirname "$0")/lib.sh"
F="$SRC_REPO/scripts/02-fetch-patch.sh"
cf() { KERNEL_TRACK=$1 WORK=/nonexistent bash -c ". '$SRC_REPO/kernel.conf' && echo \"\$$2\""; }
for t in 7 6.18; do
  [[ "$(cf $t SKY1_COMMIT)" =~ ^[0-9a-f]{40}$ ]] && pass "$t: SKY1_COMMIT is a full 40-hex commit" || fail "$t: SKY1_COMMIT is '$(cf $t SKY1_COMMIT)'"
done
[ "$(cf 7 KERNEL_SIGNING_KEY)" = 647F28654894E3BD457199BE38DBBDC86092693E ] && pass "the kernel.org signing key is pinned by fingerprint" || fail "KERNEL_SIGNING_KEY"
# which tarball and which key: a stable release (X.Y.Z) is Greg Kroah-Hartman's linux-X.Y.Z, a mainline release
# (KV=X.Y.0) is Linus Torvalds' linux-X.Y
for t in 7 6.18; do
  kv=$(cf $t KV)
  if [[ "$kv" =~ ^([0-9]+\.[0-9]+)\.0$ ]]; then want="${BASH_REMATCH[1]} $(cf $t KERNEL_MAINLINE_SIGNING_KEY) torvalds@kernel.org" what=mainline
  else want="$kv $(cf $t KERNEL_SIGNING_KEY) gregkh@kernel.org" what=stable; fi
  [ "$(cf $t KSRC) $(cf $t KSRC_KEY) $(cf $t KSRC_SIGNER)" = "$want" ] \
    && pass "$t: $what $kv: tarball linux-$(cf $t KSRC), key $(cf $t KSRC_SIGNER)" || fail "$t: KSRC $(cf $t KSRC) $(cf $t KSRC_KEY)"
done
[ "$(cf 7 KERNEL_MAINLINE_SIGNING_KEY)" = ABAF11C65A2970B130ABE3C479BE3E4300411886 ] && pass "Linus Torvalds' key is pinned by fingerprint" || fail "KERNEL_MAINLINE_SIGNING_KEY"
make_repo
sed -i 's/^    KV=7\.[0-9.]*  /    KV=7.4.0  /' "$R/kernel.conf"
cr() { KERNEL_TRACK=$1 WORK=/nonexistent bash -c ". '$R/kernel.conf' && echo \"\$$2\""; }
[ "$(cr 7 KV)" = 7.4.0 ] || fail "test setup: KV is $(cr 7 KV)"
[ "$(cr 7 KSRC) $(cr 7 KSRC_KEY) $(cr 7 KSRC_SIGNER)" = "7.4 ABAF11C65A2970B130ABE3C479BE3E4300411886 torvalds@kernel.org" ] \
  && pass "mainline 7.4.0: tarball linux-7.4, Linus Torvalds' key, only his" || fail "7.4.0: $(cr 7 KSRC) $(cr 7 KSRC_KEY) $(cr 7 KSRC_SIGNER)"
sed -i 's/^    KV=7\.4\.0  /    KV=7.4.10 /' "$R/kernel.conf"
[ "$(cr 7 KSRC) $(cr 7 KSRC_SIGNER)" = "7.4.10 gregkh@kernel.org" ] && pass "7.4.10 is a stable release (not mistaken for X.Y.0)" || fail "7.4.10: $(cr 7 KSRC)"
grep -q '\[ "\$(git -C linux-sky1 rev-parse HEAD)" = "\$SKY1_COMMIT" \]' "$F" && ! grep -q '"\$SKY1_COMMIT"\*' "$F" \
  && pass "02-fetch-patch.sh compares the commit exactly, not by prefix" || fail "commit compared by prefix"
! grep -q 'Good signature from' "$F" && grep -q 'LC_ALL=C gpg --status-fd 1 --verify' "$F" && grep -q 'guard_check_sig "\$SIG" "\$KSRC_KEY"' "$F" \
  && pass "the signature is judged from gpg's status output, not from the signer's name" || fail "signature check"

# guard_check_sig on gpg status text
K=647F28654894E3BD457199BE38DBBDC86092693E; O=0123456789ABCDEF0123456789ABCDEF01234567
sig() { REPO=$SRC_REPO KERNEL_TRACK=7 WORK=/nonexistent bash -c ". '$SRC_REPO/kernel.conf'; . '$SRC_REPO/scripts/lib-guard.sh'; guard_check_sig \"\$1\" \"\$2\"" _ "$1" "${2:-$K}"; }
good() { printf '[GNUPG:] NEWSIG\n[GNUPG:] GOODSIG 38DBBDC86092693E Greg Kroah-Hartman <gregkh@kernel.org>\n[GNUPG:] VALIDSIG %s 2026-11-20 1795000000 0 4 0 1 10 00 %s\n[GNUPG:] TRUST_UNDEFINED 0 pgp\n' "$1" "$2"; }
expect_ok "a valid signature by the pinned key" sig "$(good $K $K)"
expect_ok "  also by a signing subkey of the pinned primary key" sig "$(good $O $K)"
expect_ok "  the pinned fingerprint may be written in lower case" sig "$(good $K $K)" "$(tr 'A-F' 'a-f' <<<$K)"
sigfail() { local n=$1; shift; if sig "$@" 2>/dev/null; then fail "$n (accepted)"; else pass "$n"; fi; }
sigfail "another key with the same name is refused" "$(good $O $O)" $K
sigfail "the pinned key only as the subkey field is refused" "$(good $K $O)" $K
sigfail "a bad signature is refused" "$(printf '[GNUPG:] BADSIG 38DBBDC86092693E Greg Kroah-Hartman <gregkh@kernel.org>\n')" $K
sigfail "an expired key's signature is refused" "$(good $K $K | sed 's/GOODSIG/EXPKEYSIG/')" $K
sigfail "a revoked key's signature is refused" "$(good $K $K; echo '[GNUPG:] REVKEYSIG 38DBBDC86092693E x')" $K
sigfail "no public key is refused" "$(printf '[GNUPG:] ERRSIG 38DBBDC86092693E 1 10 00 1795000000 9 -\n[GNUPG:] NO_PUBKEY 38DBBDC86092693E\n')" $K
sigfail "two signatures are refused" "$(good $K $K; good $K $K)" $K
sigfail "empty status is refused" "" $K
sigfail "the human-readable message alone is refused" 'gpg: Good signature from "Greg Kroah-Hartman <gregkh@kernel.org>"' $K
sigfail "a short pin is refused" "$(good $K $K)" 38DBBDC86092693E

# with real gpg: a throw-away key named like the real signer, in its own keyring
if ! command -v gpg >/dev/null; then echo "  skip: gpg not installed"; else
  export GNUPGHOME=$T/gnupg; mkdir -p "$GNUPGHOME"; chmod 700 "$GNUPGHOME"
  if ! gpg -q --batch --pinentry-mode loopback --passphrase '' --quick-gen-key 'Greg Kroah-Hartman <gregkh@kernel.org>' ed25519 sign never >/dev/null 2>&1; then
    echo "  skip: gpg cannot make a test key here"
  else
    fpr=$(gpg --batch --with-colons --list-keys 2>/dev/null | awk -F: '$1 == "fpr" { print $10; exit }')
    echo payload > "$T/tar"; gpg -q --batch --pinentry-mode loopback --passphrase '' --detach-sign -o "$T/tar.sign" "$T/tar" 2>/dev/null
    st=$(LC_ALL=C gpg --status-fd 1 --verify "$T/tar.sign" - < "$T/tar" 2>/dev/null)
    expect_ok "gpg: a signature by the pinned test key passes" sig "$st" "$fpr"
    sigfail "gpg: the same valid signature, from a key that is only NAMED Greg Kroah-Hartman, fails the real pin" "$st" $K
    st=$(LANG=de_DE.UTF-8 LANGUAGE=de LC_ALL=C gpg --status-fd 1 --verify "$T/tar.sign" - < "$T/tar" 2>/dev/null)
    expect_ok "gpg: the status output does not depend on the locale" sig "$st" "$fpr"
    echo tampered > "$T/tar2"; st=$(LC_ALL=C gpg --status-fd 1 --verify "$T/tar.sign" - < "$T/tar2" 2>/dev/null)
    sigfail "gpg: a changed tarball fails" "$st" "$fpr"
    gpgconf --kill gpg-agent 2>/dev/null || true
  fi
fi

# downloads: a failed or cut-off download must not leave a file under its final name
mkdir -p "$T/cbin" "$T/dl"
cat > "$T/cbin/curl" <<'STUB'
#!/bin/bash
# writes half a file, then fails or succeeds as $CURL_RC says
while [ $# -gt 0 ]; do [ "$1" = -o ] && out=$2; shift; done
printf 'partial' > "$out"; exit "${CURL_RC:-0}"
STUB
chmod +x "$T/cbin/curl"
gf() { ( cd "$T/dl" && PATH=$T/cbin:$PATH REPO=$SRC_REPO KERNEL_TRACK=7 WORK=/nonexistent bash -c ". '$SRC_REPO/kernel.conf'; . '$SRC_REPO/scripts/lib-guard.sh'; guard_fetch https://example.invalid/x.tar.xz x.tar.xz" ); }
CURL_RC=18 expect_fail "a download that fails part way stops the script" "download failed" gf
[ -z "$(ls -A "$T/dl")" ] && pass "  and leaves neither the file nor a partial one" || fail "left behind: $(ls -A "$T/dl")"
expect_ok "a finished download" gf
[ "$(ls -A "$T/dl")" = x.tar.xz ] && pass "  is renamed to its final name" || fail "after success: $(ls -A "$T/dl")"
grep -q 'guard_fetch .*linux-\$KSRC.tar.xz' "$F" && ! grep -q 'curl -fsSLO' "$F" && pass "02-fetch-patch.sh downloads through guard_fetch" || fail "direct curl -O left"
grep -q 'delete it to download it afresh' "$F" && pass "a bad signature says that deleting the tarball forces a fresh download" || fail "no hint on a bad signature"
echo "-- a linux-sky1 clone made for an earlier SKY1_COMMIT is fetched"
make_repo
O=$T/sky1-origin; mkdir -p "$O"; git -C "$O" init -q; echo one > "$O/f"; git -C "$O" add -A; git -C "$O" -c user.name=t -c user.email=t@t commit -qm one
FW=$T/fw; mkdir -p "$FW"; git clone -q "$O" "$FW/linux-sky1"
echo two > "$O/f"; git -C "$O" -c user.name=t -c user.email=t@t commit -qam two; new=$(git -C "$O" rev-parse HEAD)
sed -i "s/^SKY1_COMMIT=.*/SKY1_COMMIT=$new/" "$R/kernel.conf"; commit_repo "newer linux-sky1"
! git -C "$FW/linux-sky1" cat-file -e "$new^{commit}" 2>/dev/null && pass "  (the clone does not have the new commit)" || fail "test setup: the clone has $new"
# the script stops at the kernel.org download (curl stub fails); by then linux-sky1 is checked out
expect_fail "02-fetch-patch.sh with the old clone" "download failed" env PATH="$T/cbin:$PATH" CURL_RC=22 KERNEL_TRACK=7 WORK="$FW" bash "$R/scripts/02-fetch-patch.sh"
grep -q 'is not in .*linux-sky1 yet; fetching' "$T/out" && [ "$(git -C "$FW/linux-sky1" rev-parse HEAD)" = "$new" ] \
  && pass "  fetches, then checks out the new commit" || { fail "clone not updated"; sed 's/^/      | /' "$T/out"; }
expect_fail "  run again: no fetch when the commit is there" "download failed" env PATH="$T/cbin:$PATH" CURL_RC=22 KERNEL_TRACK=7 WORK="$FW" bash "$R/scripts/02-fetch-patch.sh"
! grep -q 'fetching' "$T/out" && pass "  (nothing fetched)" || fail "fetched although the commit was there"
sed -i "s/^SKY1_COMMIT=.*/SKY1_COMMIT=$(printf '%040d' 7)/" "$R/kernel.conf"; commit_repo "unknown commit"
expect_fail "a commit the remote does not have either stops" "has no commit 0000000000000000000000000000000000000007" env PATH="$T/cbin:$PATH" KERNEL_TRACK=7 WORK="$FW" bash "$R/scripts/02-fetch-patch.sh"

echo "-- a refreshed 6.18 patch must replace an upstream patch"
RP=$T/rp; mkdir -p "$RP/patches/6.18.71" "$T/rs/patches" "$T/rk"
mkp() { printf -- 'diff --git a/%s.c b/%s.c\nnew file mode 100644\n--- /dev/null\n+++ b/%s.c\n@@ -0,0 +1 @@\n+int %s;\n' "$2" "$2" "$2" "$2" > "$1"; }
mkp "$T/rs/patches/0001-up.patch" up; mkp "$RP/patches/6.18.71/0001-up.patch" upfixed
ap() { rm -rf "$T/rk"; mkdir -p "$T/rk"; ( cd "$T/rk" && REPO=$RP KERNEL_TRACK=6.18 WORK=/nonexistent bash -c ". '$SRC_REPO/kernel.conf'; . '$SRC_REPO/scripts/lib-patch.sh'; apply_sky1_patches '$T/rs' '$T/rk.log'" ); }
expect_ok "a refreshed patch with an upstream name is applied in its place" ap
[ -f "$T/rk/upfixed.c" ] && [ ! -f "$T/rk/up.c" ] && pass "  (the refreshed one, not upstream's)" || fail "refreshed patch not used: $(ls "$T/rk")"
mkp "$RP/patches/6.18.71/0002-renamed-upstream.patch" lost
expect_fail "a refreshed patch whose name upstream no longer has stops the build" "0002-renamed-upstream.patch matches no patch" ap
[ -z "$(ls -A "$T/rk")" ] && pass "  before any patch is applied" || fail "applied: $(ls "$T/rk")"
rm "$RP/patches/6.18.71/0002-renamed-upstream.patch" "$RP/patches/6.18.71/0001-up.patch"

echo "-- upstream.txt: a Sky1 patch the kernel.org release already has"
mkp "$T/rs/patches/0002-in-stable.patch" stable
echo 0002-in-stable.patch > "$RP/patches/6.18.71/upstream.txt"
ap2() { rm -rf "$T/rk"; mkdir -p "$T/rk"; ( cd "$T/rk" && git init -q && printf 'int stable;\n' > stable.c && REPO=$RP KERNEL_TRACK=6.18 WORK=/nonexistent bash -c ". '$SRC_REPO/kernel.conf'; . '$SRC_REPO/scripts/lib-patch.sh'; apply_sky1_patches '$T/rs' '$T/rk.log'" ); }
expect_ok "a listed patch whose change is already in the tree is skipped" ap2
grep -q "1 already in" "$T/out" && [ -f "$T/rk/up.c" ] && pass "  (counted, and the rest applied)" || { fail "not skipped"; sed 's/^/      | /' "$T/out"; }
expect_fail "a listed patch whose change is not in the tree stops the build" "is listed in upstream.txt but is not in the tree" ap
echo 0009-gone.patch > "$RP/patches/6.18.71/upstream.txt"
expect_fail "upstream.txt naming a patch the series lacks stops the build" "upstream.txt names 0009-gone.patch" ap
done_testing
