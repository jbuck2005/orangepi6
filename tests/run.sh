#!/bin/bash
# Run every test: tests/run.sh [test-name ...]. Exit status is non-zero if any test fails. Also run by CI.
cd "$(dirname "$0")" || exit 1
rc=0
[ $# -gt 0 ] || set -- test-*.sh
for t in "$@"; do
  t=${t%.sh}.sh; echo "== ${t%.sh}"
  bash "./$t" || rc=1
done
[ "$rc" = 0 ] && echo "ALL TESTS PASSED" || echo "SOME TESTS FAILED"
exit $rc
