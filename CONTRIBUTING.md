# Contributing

## Keep HISTORY.md up to date
[HISTORY.md](HISTORY.md) is the running record of every patch, change, release and finding. Update it in the same
commit or pull request as the change itself:

- a new or changed patch: its file name, what it does, and why
- a script or tooling change: the commit and what it changes for users
- a release: tag, kernel, the commit it is built from, and when it was published
- a finding from testing (a cause found, a test passed or failed, a dead end): what was seen and what it means

Add entries in date order (both kernel tracks are on `main`: kernel 7, the default, and 6.18, frozen at 6.18.66),
and update the "Open items" list when something is done or found.

## Board tests
Every test on the board follows [bench/TEST-PROCESS.md](bench/TEST-PROCESS.md): boot-persistent loggers,
temperatures on the serial console, pre-flight before every set and after every reboot, one log per run that is
never overwritten, logs copied off the board while the test runs, a record per run, and a status at most 15 minutes
apart.

## Before every kernel build and boot
Run the checklist in [docs/BOOT-PREFLIGHT.md](docs/BOOT-PREFLIGHT.md): `scripts/03-build.sh` runs the build half
itself, and `sudo SERIAL_CAPTURE=on scripts/preflight-boot.sh --reboot` replaces a plain `reboot` for a new or test
kernel. Post its verdict line with the boot. A new kind of mistake gets a rule there and a test.

## Build scripts
Changes to `kernel.conf`, `scripts/` or `packaging/` need a passing CI run (shellcheck, actionlint and `tests/run.sh`, see
`.github/workflows/ci.yml`); run `tests/run.sh` locally first. A new way for a build to go wrong gets a guard in
`scripts/lib-guard.sh` that fails hard, and a test. Releases follow [docs/RELEASE-PROCESS.md](docs/RELEASE-PROCESS.md).

## Pull request and commit text
Create, edit and merge pull requests only through `scripts/gh-pr.sh`, and turn on the commit hook once per clone
(`git config core.hooksPath .githooks`). Never put close/fix/resolve in front of an issue or pull request reference;
write "PR 123" instead ([docs/PR-TEXT-GUARD.md](docs/PR-TEXT-GUARD.md)).

## Other rules
- Commits are authored and committed by jbuck2005. No `Co-Authored-By` or other attribution trailers, in commits,
  pull requests or docs.
- Don't put LAN addresses, hostnames, tokens or other private details in commits, docs or logs. Boot logs and
  boot reports carry MAC addresses, UUIDs, IPs and serial numbers: redact them before posting
  ([INSTALL.md](INSTALL.md#posting-logs)).
- Patching is strict (no fuzz); refresh a patch rather than relying on fuzz.
