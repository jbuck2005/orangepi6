# PR text guard: no accidental closing of other issues or pull requests

GitHub closes an issue or pull request when a merged pull request's title or body, or a commit message that reaches
the default branch, puts a closing word (close, fix or resolve, in any form or case, with or without a colon) right
before a reference to it: a hash and number, owner/repo plus hash and number, GH- plus number, or an issue or pull
URL. It does this across repositories, under the name of whoever merges. On 2026-12-09 a docs pull request in this
repository mentioned an approved Armbian pull request (PR 11791) that way, and merging it closed that pull request.

Write references as "PR 11791" or "issue 9", and keep close/fix/resolve away from any reference. Four layers now
refuse the wording mechanically:

| Layer | What it checks | When |
|---|---|---|
| `scripts/check-closing-keywords.sh` | any text, file or local commit range | by hand, and inside the other three |
| `.githooks/commit-msg` | each commit message | at `git commit` (turn on once per clone) |
| `scripts/gh-pr.sh` | title, body, every commit, and GitHub's own list of issues the merge would close | before every create, edit and merge, and again on the live PR afterwards |
| `.github/workflows/pr-text-guard.yml` (check `closing-keywords`) | the live title, body, commits and closing list | on open, every edit of the title or body, and every push |

The checker is stricter than GitHub: it also matches across line breaks and through markdown such as backticks,
stars and brackets. A false alarm costs one reword; a miss closes someone else's work.

## Creating, editing and merging pull requests

Never call `gh pr create`, `gh pr edit` or `gh pr merge` directly. Use the wrapper from the repository root (in Git
Bash on Windows). It refuses on any hit and then calls nothing on GitHub:

```
bash scripts/gh-pr.sh create --title "..." --body-file pr-body.md --head my-branch
```

```
bash scripts/gh-pr.sh edit 203 --body-file pr-body.md
```

```
bash scripts/gh-pr.sh merge 203 --squash --delete-branch
```

```
bash scripts/gh-pr.sh check 203
```

Add `--repo armbian/build` (or any other repository) for pull requests elsewhere; the wrapper works the same there,
which matters because the required check below only guards this repository. It refuses `--fill`, `--web`,
`--editor` and `--template` (their text would reach GitHub unchecked) and `--admin` (it would skip the required
check). `merge` re-reads the pull request from GitHub first, so a body edited after review is still caught.

## Commit hook

Once per clone:

```
git config core.hooksPath .githooks
```

## Make the check required (one step, repository owner)

Until this is on, a failing `closing-keywords` check is only a red mark. This adds a ruleset on the default branch
that requires the check and has no bypass list, so nobody, including an admin, can merge a pull request that fails
it. Run it from the repository root after this change is merged and the check has run once:

```
gh api -X POST repos/jbuck2005/orangepi6/rulesets --input .github/rulesets/main-closing-keywords.json
```

The same in the web UI: Settings, Rules, Rulesets, New branch ruleset; name it, Enforcement status Active, leave the
bypass list empty, Target branches: Include default branch; tick "Require status checks to pass", Add checks,
`closing-keywords` (source GitHub Actions); Create.

The ruleset also blocks direct pushes to `main` that have not passed the check, so every change to `main` goes
through a pull request.
