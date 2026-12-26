#!/bin/bash
# scripts/check-closing-keywords.sh, the commit-msg hook and scripts/gh-pr.sh (with a stub gh): text that would make
# GitHub close another issue or pull request is refused, ordinary references pass, and gh-pr.sh never calls
# create/edit/merge after a refusal. The trigger phrases are built from parts so this file reads clean itself.
. "$(dirname "$0")/lib.sh"
CK=$SRC_REPO/scripts/check-closing-keywords.sh
W=$SRC_REPO/scripts/gh-pr.sh
H='#'
refused() { printf '%s' "$2" | "$CK" > "$T/out" 2>&1 && fail "$1 (passed: $2)" || pass "$1"; }
clean() { printf '%s' "$2" | "$CK" > "$T/out" 2>&1 && pass "$1" || { fail "$1 (refused: $2)"; sed 's/^/      | /' "$T/out"; }; }

echo "-- the checker"
refused "the PR 11791 incident wording" "the PCIe PHY fix armbian/build${H}11791"
for k in close closes closed fix fixes fixed resolve resolves resolved CLOSES Fixed ReSoLvEd; do
  refused "keyword $k + hash" "this $k ${H}12"
done
refused "colon after the keyword" "Fixes: ${H}12"
refused "owner/repo reference" "closes cixtech/cix-linux-main${H}114"
refused "issue URL" "resolves https://github.com/armbian/build/issues/9"
refused "pull URL without scheme" "fixed github.com/armbian/build/pull/11791"
refused "GH- reference" "fixes GH-9"
refused "across a line break" "$(printf 'this will fix\n%s3' "$H")"
refused "markdown around it" "**Fixes** [${H}5](x)"
refused "backticks" "fix \`${H}7\`"
refused "start of text" "Closes ${H}1"
clean "PR N wording" "the PCIe PHY fix, armbian/build PR 11791, is approved"
clean "reference without a keyword" "armbian/build${H}11775 and ${H}11776 are merged"
clean "keyword not next to the reference" "the fix for armbian/build${H}11791 is approved"
clean "keyword inside a word" "prefix ${H}3 and hotfix ${H}4"
clean "keyword then a version" "fixed in 7.3.11"
clean "empty text" ""

echo "-- the commit-msg hook"
printf 'subject\n\nThis will fix %s3\n' "$H" > "$T/msg"
expect_fail "hook refuses a closing commit message" "REFUSED" "$SRC_REPO/.githooks/commit-msg" "$T/msg"
printf 'subject\n\nmentions PR 3\n# fix %s3 in a git comment line\n' "$H" > "$T/msg"
expect_ok "hook ignores git comment lines" "$SRC_REPO/.githooks/commit-msg" "$T/msg"
make_repo
git -C "$R" config core.hooksPath .githooks
echo x > "$R/x"; git -C "$R" add x
expect_fail "git commit is blocked by the hook" "REFUSED" git -C "$R" -c user.name=t -c user.email=t@t commit -qm "fixes ${H}9"
expect_ok "a clean git commit goes through" git -C "$R" -c user.name=t -c user.email=t@t commit -qm "see PR 9"
expect_fail "--range finds a bad commit" "REFUSED" bash -c "cd '$R' && git -c core.hooksPath=/dev/null -c user.name=t -c user.email=t@t commit -q --allow-empty -m 'closes ${H}4' && '$CK' --range HEAD~2..HEAD"

echo "-- gh-pr.sh with a stub gh"
S=$T/stub; mkdir -p "$S" "$T/bin"
cat > "$T/bin/gh" <<'STUB'
#!/bin/bash
S=${STUB:?}; echo "gh $*" >> "$S/log"
case "$1 $2" in
  "pr create") echo "https://github.com/o/r/pull/7"; exit 0 ;;
  "pr edit"|"pr merge") exit 0 ;;
esac
case "$*" in
  *graphql*) cat "$S/closing" ;;
  *"/compare/"*|*"/commits"*) cat "$S/commits" ;;
  *".title"*) cat "$S/title" ;;
  *".body"*) cat "$S/body" ;;
  *default_branch*) echo main ;;
  *) echo "stub: unexpected $*" >&2; exit 9 ;;
esac
STUB
chmod +x "$T/bin/gh"
export STUB=$S GH=$T/bin/gh
reset_stub() {
  : > "$S/log"; : > "$S/closing"
  echo "a clean title" > "$S/title"; echo "a clean body, see PR 11791" > "$S/body"
  printf '== commit aaaa\nfirst commit\n\n== commit bbbb\nsecond commit\n\n' > "$S/commits"
  echo "clean body, PR 5" > "$T/body.md"
}
acted() { grep -qE "^gh pr $1" "$S/log"; }

reset_stub
expect_ok "create with clean text" "$W" create --repo o/r --title "t" --body-file "$T/body.md" --head b
acted create && pass "create reached gh" || fail "create did not reach gh"

reset_stub; echo "the fix armbian/build${H}11791" > "$T/body.md"
expect_fail "create refuses a closing body" "REFUSED.*body" "$W" create --repo o/r --title "t" --body-file "$T/body.md" --head b
acted create && fail "create reached gh after a refusal" || pass "nothing created after the refusal"

reset_stub
expect_fail "create refuses a closing title" "REFUSED.*title" "$W" create --repo o/r --title "Fixes ${H}3" --body "ok" --head b
reset_stub; printf '== commit aaaa\nresolves %s8\n\n' "$H" > "$S/commits"
expect_fail "create refuses a closing commit" "REFUSED.*commit aaaa" "$W" create --repo o/r --title t --body-file "$T/body.md" --head b
acted create && fail "create reached gh after a commit refusal" || pass "nothing created after the commit refusal"
reset_stub
expect_fail "create refuses --fill" "not allowed" "$W" create --repo o/r --fill

reset_stub
expect_ok "edit with a clean body" "$W" edit 7 --repo o/r --body-file "$T/body.md"
reset_stub; echo "closes ${H}2" > "$T/body.md"
expect_fail "edit refuses a closing body" "REFUSED" "$W" edit 7 --repo o/r --body-file "$T/body.md"
acted edit && fail "edit reached gh after a refusal" || pass "nothing edited after the refusal"

reset_stub
expect_ok "merge a clean PR" "$W" merge 7 --repo o/r --squash
acted merge && pass "merge reached gh" || fail "merge did not reach gh"
reset_stub; echo "the fix armbian/build${H}11791" > "$S/body"
expect_fail "merge refuses when the live body has closing wording" "REFUSED.*PR 7 body" "$W" merge 7 --repo o/r --squash
acted merge && fail "merge reached gh after a refusal" || pass "nothing merged after the refusal"
reset_stub; echo "https://github.com/x/y/issues/4" > "$S/closing"
expect_fail "merge refuses when GitHub lists issues it would close" "would close" "$W" merge 7 --repo o/r
reset_stub
expect_fail "merge refuses a closing merge subject" "REFUSED.*merge subject" "$W" merge 7 --repo o/r --subject "fix ${H}9"
reset_stub
expect_fail "merge refuses --admin" "not allowed" "$W" merge 7 --repo o/r --admin
acted merge && fail "merge reached gh with --admin" || pass "nothing merged with --admin"

reset_stub
expect_ok "check: clean live PR" "$W" check 7 --repo o/r
reset_stub; echo "Fixes ${H}1" > "$S/title"
expect_fail "check: closing live title" "REFUSED.*PR 7 title" "$W" check 7 --repo o/r
done_testing
