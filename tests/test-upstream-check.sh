#!/bin/bash
# scripts/upstream-check.py on a stand-in kernel tree: one patch still needed, one already upstream as sent, one
# upstream with other comments (as Chen Yu's SIS_UTIL fix landed), one half upstream, one that conflicts, and a
# stable-queue subject list.
. "$(dirname "$0")/lib.sh"
command -v python3 >/dev/null || { echo "  skip: python3 not installed"; done_testing; exit; }
U="$SRC_REPO/scripts/upstream-check.py"
K=$T/linux; P=$T/patches; mkdir -p "$K/drivers" "$P"
g() { git -C "$K" -c user.name=t -c user.email=t@t "$@"; }
# mkpatch <n> <subject> <file>...: a patch file from the working-tree change to the given files, then undo it
mkpatch() {
  local n=$1 s=$2; shift 2
  { printf 'From: Someone <s@example.org>\nSubject: [PATCH] %s\n\nbody\n---\n' "$s"; g diff -- "$@"; } > "$P/$n.patch"
  g checkout -q -- "$@"
}
printf 'int a(void)\n{\n\treturn compute_alpha_value();\n}\n' > "$K/drivers/a.c"
printf 'int b(void)\n{\n\t/* old comment */\n\tlong y = scale_beta_value(x);\n\treturn y;\n}\n' > "$K/drivers/b.c"
printf 'int c(void)\n{\n\treturn compute_gamma_value();\n}\n' > "$K/drivers/c.c"
printf 'int d(void)\n{\n\treturn compute_delta_value();\n}\n' > "$K/drivers/d.c"
g init -q && g add -A && g commit -qm v1.0 && g tag v1.0
# 0001: still needed
sed -i 's/compute_alpha_value()/compute_alpha_value() + 1/' "$K/drivers/a.c"; mkpatch 0001 "a: still needed" drivers/a.c
# 0002: lands as sent
sed -i 's/compute_gamma_value()/compute_gamma_value_safely()/' "$K/drivers/c.c"; mkpatch 0002 "c: lands as sent" drivers/c.c
# 0003: lands with another comment
sed -i 's|/\* old comment \*/|/* my comment */|; s/scale_beta_value(x)/scale_beta_value(max(x, 32))/' "$K/drivers/b.c"
mkpatch 0003 "b: lands with other comments" drivers/b.c
# 0004: two files, only d.c lands
sed -i 's/compute_delta_value()/compute_delta_value_fixed()/' "$K/drivers/d.c"
sed -i 's/compute_alpha_value()/compute_alpha_value_v2()/' "$K/drivers/a.c"; mkpatch 0004 "d: half lands" drivers/a.c drivers/d.c
# the "new release": 0002 as sent, 0003 with another comment, d.c of 0004; and a.c changed under 0001's context? no
sed -i 's/compute_gamma_value()/compute_gamma_value_safely()/' "$K/drivers/c.c"
sed -i 's|/\* old comment \*/|/* upstream wording */|; s/scale_beta_value(x)/scale_beta_value(max(x, 32))/' "$K/drivers/b.c"
sed -i 's/compute_delta_value()/compute_delta_value_fixed()/' "$K/drivers/d.c"
g commit -qam v1.1 && g tag v1.1
# 0005: conflicts (context gone upstream, code not there)
printf 'From: Someone <s@example.org>\nSubject: [PATCH] e: conflicts\n\n---\n--- a/drivers/a.c\n+++ b/drivers/a.c\n@@ -1,4 +1,4 @@\n int a(void)\n {\n-\treturn removed_upstream();\n+\treturn replaced_by_me();\n }\n' > "$P/0005.patch"
echo "b: lands with other comments" > "$T/queue"

expect_ok "runs" python3 -I "$U" --tree "$K" --queue "$T/queue" --out "$T/r" "$P"
v() { awk -F'\t' -v p="$1" '$1 ~ p {print $2 "|" $3}' "$T/r.tsv"; }
[ "$(v 0001)" = "APPLIES|" ] && pass "needed patch applies" || fail "0001: $(v 0001)"
[ "$(v 0002)" = "UPSTREAM|" ] && pass "patch upstream as sent" || fail "0002: $(v 0002)"
[ "$(v 0003)" = "UPSTREAM?|QUEUED" ] && pass "upstream with other comments, queued" || fail "0003: $(v 0003)"
case "$(v 0004)" in PARTIAL*) pass "half upstream";; *) fail "0004: $(v 0004)";; esac
[ "$(v 0005)" = "CONFLICT|" ] && pass "conflict is not a drop" || fail "0005: $(v 0005)"
grep -q "Drop candidates" "$T/r.md" && pass "summary written" || fail "no summary"
[ -z "$(git -C "$K" status --porcelain)" ] && pass "tree left clean" || fail "tree changed"
[ "$(git -C "$K" worktree list | wc -l)" = 1 ] && pass "worktree removed" || fail "worktree left behind"

# A later fix to an earlier patch's hunk (as 6.18 post/0073 fixes a Sky1 Kconfig hunk): when the earlier patch is
# skipped, the fix reverse-applies on the bare tree. It must carry "after-skip", not pass as a plain drop.
printf 'A line one\nB line two\nC line three\n' > "$K/drivers/k.c"; g add drivers/k.c && g commit -qm k
printf 'From: Someone <s@example.org>\nSubject: [PATCH] k: add foo\n\n---\ndiff --git a/drivers/k.c b/drivers/k.c\n--- a/drivers/k.c\n+++ b/drivers/k.c\n@@ -1,3 +1,4 @@\n A line one\n+FOO line added\n B line two\n-gone upstream\n+C line three\n' > "$P/0006.patch"
printf 'From: Someone <s@example.org>\nSubject: [PATCH] k: drop foo again\n\n---\ndiff --git a/drivers/k.c b/drivers/k.c\n--- a/drivers/k.c\n+++ b/drivers/k.c\n@@ -1,3 +1,2 @@\n A line one\n-FOO line added\n B line two\n' > "$P/0007.patch"
expect_ok "runs with a fix to a skipped patch" python3 -I "$U" --tree "$K" --out "$T/r2" "$P"
v2() { awk -F'\t' -v p="$1" '$1 ~ p {print $2 "|" $3}' "$T/r2.tsv"; }
[ "$(v2 0006)" = "CONFLICT|" ] && pass "the earlier patch is skipped" || fail "0006: $(v2 0006)"
case "$(v2 0007)" in *after-skip*) pass "the fix to it is marked after-skip";; *) fail "0007: $(v2 0007)";; esac
rm -f "$P/0006.patch" "$P/0007.patch"

# --track 6.18 with a relative --sky1 path: the patches are applied inside a temporary worktree, so a relative
# path must be made absolute first (it used to make every Sky1 patch look like a CONFLICT).
S1=$T/sky1/patches; mkdir -p "$S1"
sed -i 's/compute_gamma_value_safely()/compute_gamma_value_safely() + 2/' "$K/drivers/c.c"
{ printf 'From: Someone <s@example.org>\nSubject: [PATCH] toy: sky1 patch\n\n---\n'; g diff -- drivers/c.c; } > "$S1/0001-toy-sky1-patch-still-needed.patch"
g checkout -q -- drivers/c.c
expect_ok "runs --track 6.18 with relative paths" bash -c "cd '$T' && python3 -I '$U' --tree linux --track 6.18 --sky1 sky1 --out r3"
[ "$(awk -F'\t' '$1 ~ /toy-sky1-patch/ {print $2}' "$T/r3.tsv")" = APPLIES ] && pass "Sky1 patch from a relative --sky1 applies" \
  || fail "Sky1 patch: $(awk -F'\t' '$1 ~ /toy-sky1-patch/' "$T/r3.tsv")"
expect_fail "a patch file that cannot be read stops the run" "cannot read" python3 -I "$U" --tree "$K" "$T/no-such.patch"
done_testing
