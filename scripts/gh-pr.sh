#!/bin/bash
# The only way to create, edit or merge a pull request from this project: every call goes through
# scripts/check-closing-keywords.sh first, so a title, body or commit message that would make GitHub close another
# issue or pull request is refused before GitHub ever sees it. Works for any repository (--repo OWNER/REPO).
#
#   scripts/gh-pr.sh create [--repo O/R] --title T (--body-file F | --body B) [--base B] [--head H] [gh args...]
#   scripts/gh-pr.sh edit  N [--repo O/R] [--title T] [--body-file F | --body B] [gh args...]
#   scripts/gh-pr.sh merge N [--repo O/R] [--squash|--merge|--rebase] [--subject S] [--body-file F | --body B] ...
#   scripts/gh-pr.sh check N [--repo O/R]       check the live PR only (CI runs this)
#
# create: checks the title, the body and every commit between base and head, creates the PR, then re-checks it live.
# edit:   checks the new title/body, edits, then re-checks the live PR (title, body, all commits).
# merge:  re-checks the live PR (title, body, all commits), the merge subject/body if given, and GitHub's own list
#         of issues the merge would close; refuses --admin (it skips the required check). Then merges.
# Not allowed (their text is not checked first): --fill, --fill-first, --fill-verbose, --web, --editor, --template.
# Each step prints what it checked. Exit status: 0 done, 1 refused or a check failed, 2 usage error.
set -uo pipefail
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=scripts/check-closing-keywords.sh
. "$HERE/check-closing-keywords.sh"
GH=${GH:-gh}
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT

die() { echo "REFUSED: $*" >&2; exit 1; }
usage() { sed -n '2,17p' "$0" >&2; exit 2; }

# repo_from_origin: OWNER/REPO from the origin remote of the current checkout.
repo_from_origin() {
  local url
  url=$(git remote get-url origin 2>/dev/null) || return 1
  url=${url%.git}; url=${url#*github.com[:/]}
  case "$url" in */*) echo "$url" ;; *) return 1 ;; esac
}

# check_live N: title, body, every commit, and GitHub's closing list of the PR as it is on GitHub now.
check_live() {
  local n=$1 rc=0 page=1 count closing
  echo "== checking live PR $REPO PR $n"
  "$GH" api "repos/$REPO/pulls/$n" --jq '.title' > "$TMP/title" || die "could not read PR $n of $REPO"
  "$GH" api "repos/$REPO/pulls/$n" --jq '.body // ""' > "$TMP/body" || die "could not read PR $n of $REPO"
  check_text "PR $n title" < "$TMP/title" || rc=1
  check_text "PR $n body" < "$TMP/body" || rc=1
  : > "$TMP/commits"
  while :; do
    "$GH" api "repos/$REPO/pulls/$n/commits?per_page=100&page=$page" \
      --jq '.[] | "== commit \(.sha[0:12])\n\(.commit.message)\n"' > "$TMP/page" || die "could not list the commits of PR $n"
    count=$(grep -c '^== commit ' "$TMP/page" || true)
    cat "$TMP/page" >> "$TMP/commits"
    [ "$count" -lt 100 ] && break
    page=$((page + 1))
  done
  check_commit_file "$TMP/commits" || rc=1
  # GitHub's own answer: the issues this merge would close (also catches links set by hand in the sidebar).
  closing=$("$GH" api graphql -F owner="${REPO%/*}" -F name="${REPO#*/}" -F n="$n" -f query='
    query($owner:String!,$name:String!,$n:Int!){repository(owner:$owner,name:$name){pullRequest(number:$n){
      closingIssuesReferences(first:50){nodes{url}}}}}' \
    --jq '.data.repository.pullRequest.closingIssuesReferences.nodes[].url') \
    || die "could not read GitHub's list of issues PR $n would close (refusing rather than guessing)"
  if [ -n "$closing" ]; then
    echo "REFUSED: GitHub says merging PR $n would close:" >&2; printf '    %s\n' "$closing" >&2
    echo "  Unlink them in the PR's Development sidebar or reword the text, then run this again." >&2
    rc=1
  else
    echo "ok: GitHub lists no issues that PR $n would close"
  fi
  return $rc
}

# check_commit_file FILE: FILE holds "== commit SHA" headers, each followed by that commit's message.
check_commit_file() {
  local f=$1 rc=0 n=0 sha="" msg="$TMP/msg" line
  : > "$msg"
  while IFS= read -r line || [ -n "$line" ]; do
    if [[ $line == "== commit "* ]]; then
      [ -n "$sha" ] && { check_text "commit $sha" < "$msg" || rc=1; n=$((n + 1)); }
      sha=${line#== commit }; : > "$msg"
    else
      printf '%s\n' "$line" >> "$msg"
    fi
  done < "$f"
  [ -n "$sha" ] && { check_text "commit $sha" < "$msg" || rc=1; n=$((n + 1)); }
  echo "   ($n commit message(s) checked)"
  return $rc
}

# parse_text_args ARGS...: pull --title/--body/--body-file/--subject/--repo/--base/--head out of the gh arguments,
# keep the rest in PASS. --body becomes a --body-file so the exact checked bytes are what gh sends.
TITLE="" BODYFILE="" SUBJECT="" BASE="" HEAD="" REPO=""
PASS=()
parse_text_args() {
  while [ $# -gt 0 ]; do
    case "$1" in
      --repo|-R) REPO=$2; shift 2 ;;
      --title|-t) [ "$CMD" = merge ] && SUBJECT=$2 || TITLE=$2; shift 2 ;;
      --subject) SUBJECT=$2; shift 2 ;;
      --body|-b) printf '%s' "$2" > "$TMP/body-arg"; BODYFILE=$TMP/body-arg; shift 2 ;;
      --body-file|-F)
        if [ "$2" = - ]; then cat > "$TMP/body-arg"; BODYFILE=$TMP/body-arg
        else [ -r "$2" ] || die "cannot read body file $2"; BODYFILE=$2; fi
        shift 2 ;;
      --base|-B) BASE=$2; shift 2 ;;
      --head|-H) HEAD=$2; shift 2 ;;
      --fill|--fill-first|--fill-verbose|-f|--web|-w|--editor|-e|--template|-T)
        die "$1 is not allowed: its text would reach GitHub without being checked" ;;
      --admin) die "--admin is not allowed: it skips the required closing-keywords check" ;;
      --title=*|--body=*|--body-file=*|--subject=*|--repo=*|--base=*|--head=*)
        local k=${1%%=*} v=${1#*=}; shift; set -- "$k" "$v" "$@" ;;
      *) PASS+=("$1"); shift ;;
    esac
  done
}

CMD=${1:-}; [ -n "$CMD" ] || usage; shift
case "$CMD" in
  create)
    parse_text_args "$@"
    REPO=${REPO:-$(repo_from_origin)} || die "no --repo and no GitHub origin remote"
    [ -n "$TITLE" ] || die "create needs --title"
    [ -n "$BODYFILE" ] || die "create needs --body-file or --body"
    BASE=${BASE:-$("$GH" api "repos/$REPO" --jq .default_branch)} || die "could not read the default branch of $REPO"
    HEAD=${HEAD:-$(git rev-parse --abbrev-ref HEAD)} || die "no --head and no current branch"
    echo "== checking new PR text for $REPO ($BASE <- $HEAD)"
    rc=0
    printf '%s' "$TITLE" | check_text "title" || rc=1
    check_text "body" < "$BODYFILE" || rc=1
    "$GH" api "repos/$REPO/compare/$BASE...$HEAD?per_page=250" \
      --jq '.commits[] | "== commit \(.sha[0:12])\n\(.commit.message)\n"' > "$TMP/commits" \
      || die "could not compare $BASE...$HEAD in $REPO (push the branch first)"
    check_commit_file "$TMP/commits" || rc=1
    [ "$rc" = 0 ] || die "nothing was created"
    out=$("$GH" pr create --repo "$REPO" --title "$TITLE" --body-file "$BODYFILE" --base "$BASE" --head "$HEAD" \
      ${PASS[@]+"${PASS[@]}"}) || die "gh pr create failed"
    echo "$out"
    n=$(printf '%s\n' "$out" | grep -oE '/pull/[0-9]+' | tail -1); n=${n#/pull/}
    [ -n "$n" ] || die "created, but could not read the new PR number to re-check it: check it by hand now"
    check_live "$n" || die "PR $n was created but now fails the check: fix its text before anything else"
    echo "DONE: PR $n created and checked clean"
    ;;
  edit)
    n=${1:-}; [[ $n =~ ^[0-9]+$ ]] || usage; shift
    parse_text_args "$@"
    REPO=${REPO:-$(repo_from_origin)} || die "no --repo and no GitHub origin remote"
    rc=0
    if [ -n "$TITLE" ]; then printf '%s' "$TITLE" | check_text "new title" || rc=1; fi
    if [ -n "$BODYFILE" ]; then check_text "new body" < "$BODYFILE" || rc=1; fi
    [ "$rc" = 0 ] || die "PR $n was not edited"
    args=(--repo "$REPO")
    [ -n "$TITLE" ] && args+=(--title "$TITLE")
    [ -n "$BODYFILE" ] && args+=(--body-file "$BODYFILE")
    "$GH" pr edit "$n" "${args[@]}" ${PASS[@]+"${PASS[@]}"} || die "gh pr edit failed"
    check_live "$n" || die "PR $n was edited but now fails the check: fix its text before anything else"
    echo "DONE: PR $n edited and checked clean"
    ;;
  merge)
    n=${1:-}; [[ $n =~ ^[0-9]+$ ]] || usage; shift
    parse_text_args "$@"
    REPO=${REPO:-$(repo_from_origin)} || die "no --repo and no GitHub origin remote"
    rc=0
    check_live "$n" || rc=1
    if [ -n "$SUBJECT" ]; then printf '%s' "$SUBJECT" | check_text "merge subject" || rc=1; fi
    if [ -n "$BODYFILE" ]; then check_text "merge body" < "$BODYFILE" || rc=1; fi
    [ "$rc" = 0 ] || die "PR $n was not merged"
    args=(--repo "$REPO")
    [ -n "$SUBJECT" ] && args+=(--subject "$SUBJECT")
    [ -n "$BODYFILE" ] && args+=(--body-file "$BODYFILE")
    "$GH" pr merge "$n" "${args[@]}" ${PASS[@]+"${PASS[@]}"} || die "gh pr merge failed"
    echo "DONE: PR $n merged after a clean check"
    ;;
  check)
    n=${1:-}; [[ $n =~ ^[0-9]+$ ]] || usage; shift
    parse_text_args "$@"
    REPO=${REPO:-$(repo_from_origin)} || die "no --repo and no GitHub origin remote"
    check_live "$n" || die "PR $n has closing wording or closing links (see above)"
    echo "DONE: PR $n is clean"
    ;;
  -h|--help) usage ;;
  *) echo "unknown command $CMD" >&2; usage ;;
esac
