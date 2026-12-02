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
grep -q '\[ "\$(git -C linux-sky1 rev-parse HEAD)" = "\$SKY1_COMMIT" \]' "$F" && ! grep -q '"\$SKY1_COMMIT"\*' "$F" \
  && pass "02-fetch-patch.sh compares the commit exactly, not by prefix" || fail "commit compared by prefix"
! grep -q 'Good signature from' "$F" && grep -q 'LC_ALL=C gpg --status-fd 1 --verify' "$F" && grep -q 'guard_check_sig "\$SIG" "\$KERNEL_SIGNING_KEY"' "$F" \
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
grep -q 'guard_fetch .*linux-\$KV.tar.xz' "$F" && ! grep -q 'curl -fsSLO' "$F" && pass "02-fetch-patch.sh downloads through guard_fetch" || fail "direct curl -O left"
grep -q 'delete it to download it afresh' "$F" && pass "a bad signature says that deleting the tarball forces a fresh download" || fail "no hint on a bad signature"
done_testing
