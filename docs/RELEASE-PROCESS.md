# Release process

How every release is built, checked and published, and what stops a wrong kernel getting into one. A release holds
one kernel per track (7 and 6.18), all built on the board from one commit of this repository.

## Why it is strict
During the v2026.11.29 release build, a build meant to be kernel 7 built 6.18.64. The build commands didn't name a
track, so `kernel.conf` took the one remembered in the build folder (last installed with 6.18). The only check was
a person reading the log. It was caught before packaging and cost 25 minutes. Since then (see HISTORY.md,
2026-11-29), the scripts fail hard instead of trusting the operator:

| Hazard | Guard (`scripts/lib-guard.sh` unless noted) | Where |
|---|---|---|
| Track taken from `$WORK/.kernel-track` | building, fetching, staging and packaging need `KERNEL_TRACK` in the environment; only `setup.sh check` and `npu` use the remembered one | `setup.sh`, `02-fetch-patch.sh`, `03-build.sh` |
| Release packaged on the default track | `package-release.sh` refuses unless `KERNEL_TRACK` is given (even the default is refused) | `package-release.sh` |
| Tree made for another track, or another kernel version | each tree has a stamp (`.orangepi6-stamp`: track, version, commit, inputs hash, linux-sky1 commit); its track and version must match | build, stage, package |
| Kernel.org tarball of another version | the tree's Makefile version must equal the track's `KV` | `02-fetch-patch.sh` |
| Patches, `kernel.conf` or the DTS changed after the source was made | the inputs hash (contents of every file that goes into the kernel, untracked patches too) must match the checkout | build, package; `setup.sh` redoes `source` and `build` itself |
| A step skipped because it once ran | `setup.sh` skips a step only when it is done for the current inputs; `stage` and `default` record the Image they installed | `setup.sh` |
| Image or `.config` changed after the build | `03-build.sh` records both hashes; packaging refuses a tree that differs | package |
| Wrong version in the binary | `03-build.sh` checks `kernel.release`, the Image's `Linux version` string and a module's `vermagic` | build |
| Packaged from another commit or a dirty checkout | `package-release.sh` needs a clean checkout at the commit the tree was made from (and `EXPECT_COMMIT`, if given) | package |
| linux-sky1 moved or edited | `02-fetch-patch.sh` refuses local changes; packaging refuses a linux-sky1 that moved since the source | source, package |
| Switching the installed track by accident | `setup.sh stage` with another track than the installed one needs `FORCE=1` | stage |
| Wrong, missing or extra assets | `assemble-release.sh` + `verify-release.sh`: the exact asset list per track, `SHA256SUMS`, BUILDINFO track/tag/commit, deb fields, same Image in the tarball and the .deb | before upload, after publishing |
| The builder's login, host name or uid in a published asset | `03-build.sh` builds with `KBUILD_BUILD_USER`/`KBUILD_BUILD_HOST` from `kernel.conf` (`build@orangepi6` in `/proc/version`) and checks the Image; the tarballs are packed with `--owner=0 --group=0 --numeric-owner`; `verify-release.sh` refuses any other builder string or member owner | build, package, before upload |
| Tracks overwriting each other's output | each track packages into `$WORK/release-<track>/`; build logs are `$WORK/build-<KV>.log`, `patch-<KV>.log` | package, build |

`tests/run.sh` checks each of these on stub build folders (no board, no network), and GitHub Actions runs it and
`shellcheck` on every pull request (`.github/workflows/ci.yml`). A change to the build scripts needs a passing CI run.

## Steps
One build at a time on the board, `-j6`. `C` is the commit the release is built from.

0. On the board, a clean checkout of C (it stays checked out until the release is assembled):
   ```
   cd ~/orangepi6 && git fetch origin && git checkout --detach <C> && git status --short   # must print nothing
   ```
1. Kernel 7, in its own folder:
   ```
   export KERNEL_TRACK=7 WORK=~/sky1-build-7 EXPECT_COMMIT=<C>
   scripts/setup.sh preflight && scripts/setup.sh packages && scripts/setup.sh source && scripts/setup.sh build
   scripts/package-release.sh <tag>          # ends with "VERIFIED <tag>: ... tracks 7"
   ```
2. Kernel 6.18, in its own folder (the NPU package comes from the kernel 7 step only):
   ```
   export KERNEL_TRACK=6.18 WORK=~/sky1-build-6.18 EXPECT_COMMIT=<C>
   scripts/setup.sh preflight && scripts/setup.sh packages && scripts/setup.sh source && scripts/setup.sh build
   NPU_DEB=0 scripts/package-release.sh <tag>
   ```
   `source` and `build` redo themselves whenever the inputs differ from the tree's; `FORCE=1` forces a fresh tree
   and a full build anyway.
3. Combine and check:
   ```
   scripts/assemble-release.sh <tag> ~/release-<tag> ~/sky1-build-7/release-7 ~/sky1-build-6.18/release-6.18
   ```
   It refuses mixed commits, mixed tags, a missing or doubled track and anything other than one NPU package, then
   runs `scripts/verify-release.sh` and ends with `VERIFIED <tag>: 7 assets, tracks 7 6.18, commit <C>, SHA256SUMS
   <hash>`. Record that line in the release notes' build section.
4. Release board test (both kernel packages, as in the release notes' "Tested on our board" section).
5. Upload exactly the files in `~/release-<tag>/` (copied unchanged) as a draft:
   `gh release create <tag> --target <C> --draft ... <the 7 assets> SHA256SUMS`. Check that the body has no
   "Generated by" footer and no host names, then publish.
6. Right after publishing, on the board: `scripts/verify-release.sh --download <tag>`. It reads the release's asset
   list from GitHub, so an extra or missing upload fails too. Its `SHA256SUMS` hash must equal the one from step 3.
   If it fails, mark the release as a draft again and fix it before anything else.
7. Then merge the PR that points `RELEASE_TAG_DEFAULT` in `kernel.conf` at the new tag (merging it earlier would
   make `setup.sh --prebuilt` download a release that doesn't exist yet).
