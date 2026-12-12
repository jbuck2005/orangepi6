# Security

## Reporting a problem
Please report a security problem in this repo (its scripts, packaging or kernel patches) privately, with GitHub's
private vulnerability reporting: the **Security** tab, then **Report a vulnerability**. Don't open a public issue
for it. I'll reply there.

A problem in a vendor driver that this repo only carries (the CIX drivers from the Sky1 patch set) also affects
other kernels built from the same code, so report it here privately as well and I'll pass it on to the vendor.

## Coordinated disclosure in progress
I've found security problems in CIX vendor kernel code that this repo carries. I reported them privately to CIX in
December 2026, and CVE IDs have been requested.

- The fixes stay private until the disclosure window ends (mid-January 2027) or CIX releases its own fixes,
  whichever comes first. They'll then go into this repo, with the CVE IDs, in [HISTORY.md](HISTORY.md)
  and a release.
- Until then I won't publish any details, patches or test programs. Please don't ask for them in public issues.

This section will be replaced with the advisory once the disclosure is complete.
