#!/usr/bin/env python3
"""Which of my carried kernel patches has upstream taken? Run at every stable or mainline release.

Usage:
  scripts/upstream-check.py --tree DIR [--track 7|6.18|7.4rc] [--sky1 DIR] [--queue FILE]... [--out PREFIX]
                            [PATCH_DIR_OR_FILE ...]

--tree   a clean git checkout of the NEW kernel tag (a depth-1 clone is enough). It is not changed: the
         patches are applied in a temporary worktree that is removed at the end.
--track  picks the patch set from kernel.conf the way the build does:
           7      patches/7.3 (LOCAL_PATCHES)
           7.4rc  patches/7.4-rc7 (on branch kernel/7.4-rc-explore)
           6.18   the linux-sky1 series at SKY1_COMMIT (give --sky1 DIR), with a patches/6.18.66 file
                  replacing the Sky1 file of the same name, then patches/6.18.66/post
         Patch directories or files given as well are applied after the track's set, in the order given
         (for example the 6.18 compile-only port folder); without --track only they are checked.
--queue  a text file with one patch subject or file name per line, for example the "series" file of
         stable-queue's queue-7.3/ or a list of subjects copied from lore. Repeatable. Matching subjects are
         reported as QUEUED.
--out    write PREFIX.tsv (one row per patch) and PREFIX.md (summary); default: print the summary only.

Each patch is applied in order, as the build does (no fuzz). A patch that does not apply is tested in reverse:
  APPLIES    still needed: applies as is.
  UPSTREAM   the whole patch is already in the tree (reverse-applies): drop it after a board pass.
  PARTIAL    some files reverse-apply, the rest does not: the upstream half landed; refresh to the rest.
  UPSTREAM?  does not reverse-apply, but the code every hunk adds is already in the files (upstream took it with
             other comments or context, as Chen Yu's SIS_UTIL fix did): check by eye, then as UPSTREAM.
  PARTIAL?   the code of some hunks is already in: check by eye which part landed.
  CONFLICT   neither: upstream changed the code around it; refresh or port it by hand (not a drop).
  QUEUED     (extra flag) the subject is in a --queue file: drop it at the first release that has it.
A patch that touches a file an earlier skipped patch created, or that an earlier skipped patch not found
upstream changed, is marked "after-skip": its verdict depends on that earlier patch (a later fix to an earlier
patch's hunk can even reverse-apply on the bare tree), so recheck it once the earlier one is resolved.
Patch paths are made absolute before the run, since the patches are applied inside a temporary worktree; a patch
file that cannot be read stops the run. The verdict is a hint for a person: every drop still needs a board pass
on that kernel.
"""
import argparse
import os
import re
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(HERE)


def run(cmd, cwd, inp=None):
    p = subprocess.run(cmd, cwd=cwd, input=inp, capture_output=True, text=True)
    return p.returncode, p.stdout + p.stderr


def conf(name):
    """Value of NAME= from kernel.conf (first plain assignment)."""
    with open(os.path.join(REPO, 'kernel.conf')) as f:
        for line in f:
            m = re.match(r'\s*%s=([^\s#]+)' % re.escape(name), line)
            if m:
                return m.group(1).strip('"')
    return None


def norm(s):
    s = re.sub(r'^\[PATCH[^\]]*\]\s*', '', s.strip())
    s = re.sub(r'^\d{4}-', '', os.path.basename(s))  # a series file name
    s = re.sub(r'\.patch$', '', s)
    return re.sub(r'[^a-z0-9]+', '', s.lower())


def header(path):
    txt = open(path, errors='replace').read()
    m = re.search(r'^From: (.*)$', txt, re.M)
    author = m.group(1) if m else ''
    m = re.search(r'^Subject: (.*(?:\n [^\n]+)*)', txt, re.M)
    subj = re.sub(r'\s+', ' ', m.group(1)) if m else os.path.basename(path)
    subj = re.sub(r'^\[PATCH[^\]]*\]\s*', '', subj)
    files = re.findall(r'^diff --git a/(\S+) b/', txt, re.M)
    created = re.findall(r'^diff --git a/\S+ b/(\S+)\nnew file mode', txt, re.M)
    return author, subj, files, created


COMMENT = re.compile(r'^(/\*|\*|//|#\s|;|\*/)')


def hunks(path):
    """[(file, [added code lines])] per hunk; comment, blank and very short lines left out."""
    out, cur, f = [], None, None
    for line in open(path, errors='replace'):
        if line.startswith('diff --git '):
            m = re.match(r'diff --git a/\S+ b/(\S+)', line)
            f = m.group(1) if m else None
            cur = None
        elif line.startswith('@@') and f:
            cur = (f, [])
            out.append(cur)
        elif cur is not None and line.startswith('+') and not line.startswith('+++'):
            t = line[1:].strip()
            if len(t) >= 8 and not COMMENT.match(t):
                cur[1].append(t)
    return [h for h in out if h[1]]


def content_check(path, wt):
    """Share of hunks whose added code lines are all in the tree already (comments and context ignored).
    Catches a fix that landed with other comments or context, which git apply -R misses."""
    hs = hunks(path)
    if not hs:
        return 0, 0, []
    hs = [h for h in hs if run(['git', 'cat-file', '-e', 'HEAD:' + h[0]], wt)[0] == 0]
    if not hs:
        return 0, 0, []
    cache, found, files = {}, 0, set()
    for f, lines in hs:
        if f not in cache:
            try:
                cache[f] = {x.strip() for x in open(os.path.join(wt, f), errors='replace')}
            except OSError:
                cache[f] = set()
        have = sum(1 for x in lines if x in cache[f])
        if have >= max(1, int(0.9 * len(lines) + 0.999)):
            found += 1
            files.add(f)
    return found, len(hs), sorted(files)


def series(args):
    extra = []
    for p in args.paths:
        if os.path.isdir(p):
            extra += sorted(os.path.abspath(os.path.join(p, f)) for f in os.listdir(p) if f.endswith('.patch'))
        else:
            extra.append(os.path.abspath(p))
    if not args.track:
        if not extra:
            sys.exit('give --track or patch paths')
        return extra
    return track_series(args) + extra


def track_series(args):
    if args.track == '7':
        d = os.path.join(REPO, 'patches', '7.3')
        return sorted(os.path.join(d, f) for f in os.listdir(d) if f.endswith('.patch'))
    if args.track == '7.4rc':
        d = os.path.join(REPO, 'patches', '7.4-rc7')
        return sorted(os.path.join(d, f) for f in os.listdir(d) if f.endswith('.patch'))
    if args.track == '6.18':
        if not args.sky1:
            sys.exit('--track 6.18 needs --sky1 <linux-sky1 checkout at SKY1_COMMIT>')
        # absolute: the patches are applied from inside a temporary worktree, where a relative path finds nothing
        sd = os.path.join(os.path.abspath(args.sky1), conf('SKY1_PATCHES') or 'patches')
        rd = os.path.join(REPO, 'patches', '6.18.66')
        out = []
        for f in sorted(x for x in os.listdir(sd) if x.endswith('.patch')):
            out.append(os.path.join(rd, f) if os.path.isfile(os.path.join(rd, f)) else os.path.join(sd, f))
        pd = os.path.join(rd, 'post')
        out += sorted(os.path.join(pd, f) for f in os.listdir(pd) if f.endswith('.patch'))
        return out
    sys.exit('give --track or patch paths')


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('--tree', required=True)
    ap.add_argument('--track', choices=['7', '7.4rc', '6.18'])
    ap.add_argument('--sky1')
    ap.add_argument('--queue', action='append', default=[])
    ap.add_argument('--out')
    ap.add_argument('paths', nargs='*')
    args = ap.parse_args()

    patches = [os.path.abspath(p) for p in series(args)]
    missing = [p for p in patches if not os.access(p, os.R_OK)]
    if missing:
        sys.exit('cannot read %d patch file(s), first: %s' % (len(missing), missing[0]))
    queued = set()
    for q in args.queue:
        with open(q, errors='replace') as f:
            queued |= {norm(line) for line in f if line.strip() and not line.startswith('#')}

    tree = os.path.abspath(args.tree)
    rc, tag = run(['git', 'describe', '--tags', '--always'], tree)
    tag = tag.strip()
    tmp = tempfile.mkdtemp(prefix='upcheck-')
    wt = os.path.join(tmp, 'wt')
    rc, out = run(['git', 'worktree', 'add', '--detach', wt, 'HEAD'], tree)
    if rc:
        sys.exit('git worktree add failed:\n' + out)
    rows, skipped_files = [], set()
    try:
        total = len(patches)
        for i, p in enumerate(patches, 1):
            author, subj, files, created = header(p)
            name = os.path.relpath(p, REPO) if p.startswith(REPO) else p
            flags = []
            if set(files) & skipped_files:
                flags.append('after-skip')
            if norm(subj) in queued or norm(os.path.basename(p)) in queued:
                flags.append('QUEUED')
            rc, out = run(['git', 'apply', '--whitespace=nowarn', p], wt)
            if rc and "can't open patch" in out:
                sys.exit('git apply could not open %s:\n%s' % (p, out))
            if rc == 0:
                verdict, detail = 'APPLIES', ''
            else:
                rc, _ = run(['git', 'apply', '--check', '-R', '--whitespace=nowarn', p], wt)
                if rc == 0:
                    verdict, detail = 'UPSTREAM', 'reverse-applies whole'
                else:
                    up = [f for f in sorted(set(files))
                          if run(['git', 'apply', '--check', '-R', '--whitespace=nowarn', '--include=' + f, p],
                                 wt)[0] == 0]
                    found, nh, cf = content_check(p, wt)
                    if up:
                        verdict, detail = 'PARTIAL', 'upstream: ' + ', '.join(up)
                    elif nh and found == nh:
                        verdict, detail = 'UPSTREAM?', 'all %d hunks\' code already in the tree (context differs)' % nh
                    elif found:
                        verdict, detail = 'PARTIAL?', '%d of %d hunks\' code already in: %s' % (found, nh, ', '.join(cf))
                    else:
                        verdict, detail = 'CONFLICT', ''
                skipped_files |= set(created)
                if verdict not in ('UPSTREAM', 'UPSTREAM?'):  # the tree lacks this patch's code
                    skipped_files |= set(files)
            rows.append((name, verdict, ' '.join(flags), author.split('<')[0].strip().strip('"'), subj, detail))
            print('[%3d/%d] %-8s %s %s' % (i, total, verdict, os.path.basename(p)[:70], ' '.join(flags)),
                  file=sys.stderr, flush=True)
    finally:
        run(['git', 'worktree', 'remove', '--force', wt], tree)
        shutil.rmtree(tmp, ignore_errors=True)

    counts = {}
    for r in rows:
        counts[r[1]] = counts.get(r[1], 0) + 1
    md = ['# Upstream check against %s' % tag, '',
          'Patches: %d. ' % len(rows) + ', '.join('%s %d' % kv for kv in sorted(counts.items())), '']
    hits = [r for r in rows if r[1] in ('UPSTREAM', 'PARTIAL', 'UPSTREAM?', 'PARTIAL?') or 'QUEUED' in r[2]]
    md += ['## Drop candidates (each needs a board pass on %s before it goes)' % tag, '']
    if hits:
        md += ['| Patch | Verdict | Flags | Author | Subject | Detail |', '|---|---|---|---|---|---|']
        md += ['| %s |' % ' | '.join(c.replace('|', '/') for c in r) for r in hits]
    else:
        md.append('None.')
    conf_rows = [r for r in rows if r[1] == 'CONFLICT']
    md += ['', '## Need a refresh or port (not drops)', '']
    md += ['- %s: %s%s' % (r[0], r[4], ' (%s)' % r[2] if r[2] else '') for r in conf_rows] or ['None.']
    text = '\n'.join(md) + '\n'
    if args.out:
        with open(args.out + '.tsv', 'w') as f:
            f.write('patch\tverdict\tflags\tauthor\tsubject\tdetail\n')
            f.writelines('\t'.join(r) + '\n' for r in rows)
        with open(args.out + '.md', 'w') as f:
            f.write(text)
    print(text)


if __name__ == '__main__':
    main()
