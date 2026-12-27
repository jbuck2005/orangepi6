# Untested 6.18 ports of kernel 7 fixes

**Compile-checked only, not board-tested, use at your own risk.**

The 6.18 track is on 6.18.71 with the patches in [`patches/6.18.71/`](../6.18.71/). Kernel 7 is the main track;
its fixes are ported to 6.18 and board-tested one at a time, and each port moves into `patches/6.18.71/post/` once
its own test passes on the board.

This folder holds 6.18 ports of kernel 7 fixes that have not passed on the board on 6.18 yet. **No script
applies them:** the build, `setup.sh`, the packages and the releases only read `patches/6.18.71/` and its `post/`
folder (`tests/test-untested-patches.sh` checks that). To use one, apply it yourself on top of the 6.18.71 series
and build:

```bash
cd ~/sky1-build-6.18/linux-6.18.71        # $WORK/linux-$KV, the patched tree from KERNEL_TRACK=6.18 scripts/setup.sh source
patch -p1 < ~/orangepi6/patches/6.18-untested/<port>.patch
```

A kernel built that way is your own: the repo's build guards, checks and releases know nothing about these patches.

## Fixes that would apply to 6.18

None at the moment. The 59 ports that were here or in test batches are now in
`patches/6.18.71/post/`, numbered from `0093` to `0153`, and six more are `0154` and `0171`-`0175` (see HISTORY.md). The
ports of other kernel 7 fixes from 7.3 `0223` on wait for their board tests and are not in this repo yet.

## Kernel 7 fixes not ported, on purpose

| Kernel 7 patch | Why not |
|---|---|
| 7.3 `0148` | It only changes log levels: chatty CIX driver messages go from info to debug, and the mailbox base is printed with `%p` instead of `%px` |
| 7.3 `0143` | In 6.18.71 already: the mainline form of the SBSA watchdog resume fix (WOR set again at resume) came in as a stable backport |
| 7.3 `0182` | In 6.18.71 already: mainline `e78236a3cada` (Cadence GPIO irqsave locking) came in as a stable backport |
| 7.3 `0157` | The NULL pointer in the linlon-dp plane check came with the Sky1-Linux kernel 7 forward port (7.3 `0012`); the 6.18 series uses CIX's own form of that check and is not affected |
