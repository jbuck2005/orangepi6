#!/bin/bash
# Refuse text that would make GitHub close an issue or pull request on merge or push.
#
# GitHub closes the target when a pull request title or body, or a commit message that reaches the default branch,
# has a closing word (close, closes, closed, fix, fixes, fixed, resolve, resolves, resolved, any case, optional
# colon) followed by a reference: a bare number with a hash, owner/repo plus hash and number, GH- plus number, or a
# github.com issue or pull URL. It does this even across repositories, under the name of whoever merges. This check
# is stricter than GitHub: it also matches across line breaks and through markdown (backticks, stars, brackets), so
# anything GitHub could read as a closing reference is refused. Write "PR 123" or "issue 123" instead.
#
# Usage:
#   scripts/check-closing-keywords.sh [--label NAME] [FILE|- ...]   check files (or stdin); exit 1 on any hit
#   scripts/check-closing-keywords.sh --commit-msg FILE              commit-msg hook mode (skips git comment lines)
#   scripts/check-closing-keywords.sh --range BASE..HEAD             check every commit message in a local range
# Exit status: 0 clean, 1 a closing reference was found, 2 usage error.
set -uo pipefail

# One space-collapsed line in, one match per line out. Kept as one ERE so the wrapper and CI use the same rule.
CLOSING_RE='(^|[^[:alnum:]_])(close[sd]?|fix(e[sd])?|resolve[sd]?)[][:space:]:*_`(<>"'"'"'~|[-]*(#[0-9]+|[[:alnum:]_.-]+/[[:alnum:]_.-]+#[0-9]+|gh-[0-9]+|(https?://)?(www\.)?github\.com/[^/[:space:]]+/[^/[:space:]]+/(issues|pull|pulls)/[0-9]+)'

# closing_hits: read text on stdin, print each offending phrase (trimmed), exit 0 if any were found.
closing_hits() {
  tr '\r\n\t\f\v' '     ' | tr -s ' ' | grep -oiE -- "$CLOSING_RE" | sed -E 's/^[^[:alnum:]]//'
}

# check_text LABEL: read text on stdin; print a refusal and return 1 on any hit.
check_text() {
  local label=$1 hits
  hits=$(closing_hits) || true
  if [ -n "$hits" ]; then
    echo "REFUSED: $label has GitHub closing wording that would close another issue or pull request:" >&2
    printf '%s\n' "$hits" | sed 's/^/    /' >&2
    echo "  Reword it, e.g. write \"PR 123\" or \"issue 123\", and keep close/fix/resolve away from the reference." >&2
    return 1
  fi
  echo "ok: $label has no closing wording"
}

main() {
  local label="" rc=0 f
  case "${1:-}" in
    --commit-msg)
      [ $# -eq 2 ] || { echo "usage: $0 --commit-msg FILE" >&2; return 2; }
      # Drop git's comment lines and everything below the scissors line, as git itself does.
      sed -e '/^# -* >8 -*$/,$d' -e '/^#/d' "$2" | check_text "commit message" >/dev/null
      return
      ;;
    --range)
      [ $# -eq 2 ] || { echo "usage: $0 --range BASE..HEAD" >&2; return 2; }
      local c
      for c in $(git rev-list "$2"); do
        git log -1 --format=%B "$c" | check_text "commit $(git log -1 --format='%h %s' "$c")" || rc=1
      done
      return $rc
      ;;
    --label) [ $# -ge 2 ] || { echo "usage: $0 --label NAME [FILE ...]" >&2; return 2; }; label=$2; shift 2 ;;
    -h|--help) sed -n '2,17p' "$0"; return 0 ;;
  esac
  [ $# -gt 0 ] || set -- -
  for f in "$@"; do
    if [ "$f" = - ]; then check_text "${label:-stdin}" || rc=1
    elif [ -r "$f" ]; then check_text "${label:-$f}" < "$f" || rc=1
    else echo "cannot read $f" >&2; return 2; fi
  done
  return $rc
}

# Sourced by scripts/gh-pr.sh for check_text; run directly otherwise.
if [ "${BASH_SOURCE[0]}" = "$0" ]; then main "$@"; exit $?; fi
