#!/bin/bash
# Run every test: tests/run.sh [test-name ...]. Exit status is non-zero if any test fails. Also run by CI.
cd "$(dirname "$0")" || exit 1
rc=0
[ $# -gt 0 ] || set -- test-*.sh
# Under pipefail, "producer | grep -q" fails at random: grep -q exits at the first match and the producer can die of
# SIGPIPE (status 141). Tests write "| grep >/dev/null PATTERN" instead, which reads all its input.
if grep -n '| *grep -[a-zA-Z]*q' test-*.sh lib.sh; then echo "FAIL: a test pipes into grep -q (see above)"; rc=1; fi
for t in "$@"; do
  t=${t%.sh}.sh; echo "== ${t%.sh}"
  bash "./$t" || rc=1
done
[ "$rc" = 0 ] && echo "ALL TESTS PASSED" || echo "SOME TESTS FAILED"
exit $rc
