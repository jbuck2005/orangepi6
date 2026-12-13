#!/usr/bin/env python3
"""kcheck: per-case result checks for kernel tests on the board, built so a real report is never missed.

A board test case only counts as clean when this tool says PASS. It reads three independent sources:

  1. the serial console capture (primary: it survives a reset and never wraps),
  2. the kernel log read from /dev/kmsg with sequence numbers, so a wrapped or overwritten log is detected
     instead of silently read as "nothing happened",
  3. the kernel's own counters (taint flags, warn_count, oops_count, hung_task_detect_count, lockdep state),
     which cannot wrap at all.

Every case is bracketed by markers written into the kernel log (so they reach the serial console and
netconsole too), and any report is mapped to the case that was running. A case that runs after any report on
the same boot is INCONCLUSIVE, never PASS: earlier reports can switch detectors off (KASAN without multi-shot,
lockdep, one-shot warnings). A negative result only counts on a boot where the checker's self-test passed.

Board side (root):
  kcheck.py boot-check [--expect-identity F] [--known F] [--fw GLOB]...   per-boot preconditions
  kcheck.py selftest [--real auto|yes|no]                                 prove the checker sees reports
  kcheck.py start <case> / kcheck.py end <case>                           bracket one case
  kcheck.py run <case> -- <command...>                                    start, run, end
  kcheck.py identity [--fw GLOB]... [--save F]                            kernel/firmware/module identity
Anywhere (PC, log host):
  kcheck.py scan <serial log>... [--known F] [--json F]                  final per-case verdicts

Exit status: 0 PASS, 1 FAIL (a report, a reset, a counter or taint change), 2 INCONCLUSIVE, 3 refused
(preconditions not met, identity mismatch, usage error). docs/TEST-RESULT-CHECK.md has the full rules.
"""
import argparse
import ctypes
import errno
import glob
import gzip
import hashlib
import json
import os
import re
import secrets
import subprocess
import sys
import time

ROOT = os.environ.get('KCHECK_ROOT', '')            # tests: a fake / with proc/ and sys/ files
STATE = os.environ.get('KCHECK_STATE', '/var/lib/sky1/kcheck')
KMSG = os.environ.get('KCHECK_KMSG', '/dev/kmsg')
FAST = os.environ.get('KCHECK_FAST') == '1'         # tests: no sleeps
LKDTM = ROOT + '/sys/kernel/debug/provoke-crash/DIRECT'
PASS, FAIL, INCONCLUSIVE, REFUSED = 0, 1, 2, 3
VERDICT_NAME = {PASS: 'PASS', FAIL: 'FAIL', INCONCLUSIVE: 'INCONCLUSIVE', REFUSED: 'REFUSED'}
CASE_RE = re.compile(r'^[A-Za-z0-9._-]{1,64}$')

# ---------------------------------------------------------------------------------------------------------------
# Signatures. Order matters: the first match names the category. "report" = a kernel bug report, the case FAILs.
# "review" = context worth a look (an unexplained stack dump, an I/O or hardware error): the case cannot PASS
# until a person has looked, so it is INCONCLUSIVE. A stack-dump line next to a report is part of that report.
# ---------------------------------------------------------------------------------------------------------------
SIGNATURES = [
    ('KASAN', 'report', r'BUG: KASAN: '),
    ('KFENCE', 'report', r'BUG: KFENCE: '),
    ('UBSAN', 'report', r'UBSAN: \S'),
    ('bad-page', 'report', r'Bad page (state|map)\b|Bad rss-counter|Bad swap '),
    ('slub', 'report', r'^BUG [\w.:-]+ \((Not tainted|Tainted)|Object already free|Poison overwritten|'
                       r'Redzone overwritten|Freepointer corrupt|Padding overwritten'),
    ('oops', 'report', r'Internal error: .*\[#\d+\]|Oops[: -].*\[#\d+\]|Unable to handle kernel |kernel BUG at |'
                       r'Unexpected kernel BRK exception'),
    ('SError', 'report', r'SError [Ii]nterrupt|Asynchronous SError'),
    ('panic', 'report', r'Kernel panic - not syncing'),
    ('soft-lockup', 'report', r'soft lockup - CPU#\d+ stuck'),
    ('hard-lockup', 'report', r'hard LOCKUP'),
    ('hung-task', 'report', r'blocked for more than \d+ seconds'),
    ('rcu-stall', 'report', r'rcu: INFO: rcu_\w+ (self-)?detected|rcu_\w+ detected (expedited )?stalls?|'
                            r'rcu_\w+ kthread (timer wakeup didn.t happen|starved)'),
    ('lockdep', 'report', r'possible (circular|recursive) locking|inconsistent lock state|suspicious RCU usage|'
                          r'possible irq lock inversion|lock held when returning to user space|DEBUG_LOCKS_WARN_ON|'
                          r'bad unlock balance|held lock freed|lock held at task exit'),
    ('list-corruption', 'report', r'\b(h?list_\w+|list) corruption'),
    ('refcount', 'report', r'refcount_t: '),
    ('stack', 'report', r'stack-protector: Kernel stack is corrupted|Kernel stack overflow|'
                        r'Insufficient stack space|corrupted stack end'),
    ('BUG', 'report', r'\bBUG: |\bBUG at '),
    ('WARNING', 'report', r'\bWARNING: '),
    ('kmemleak', 'report', r'kmemleak: \d+ new suspected memory leaks'),
    ('trace', 'review', r'^-+\[ cut here \]-+$|^Call [Tt]race:|^CPU: \d+ (UID: \d+ )?PID: \d+ Comm: |^Hardware name: '),
    ('oom', 'review', r'Out of memory: Kill|invoked oom-killer'),
    ('hw-error', 'review', r'\[Hardware Error\]|PCIe Bus Error|arm-smmu-v3 .*event 0x|Unhandled context fault'),
    ('fs-error', 'review', r'EXT4-fs error|I/O error, dev |Buffer I/O error'),
]
SIG_RE = [(c, s, re.compile(p)) for c, s, p in SIGNATURES]
REPORT_CATS = [c for c, s, _ in SIGNATURES if s == 'report']

# One synthetic line per report category, shaped like the kernel's own. The self-test writes them into the kernel
# log behind a "kcheck-selftest <run>:" tag, so the whole path (kernel log -> serial capture -> this parser) is
# proven for every category, and nothing else mistakes them for real reports.
SAMPLES = {
    'KASAN': 'BUG: KASAN: slab-use-after-free in kcheck_selftest+0x0/0x0',
    'KFENCE': 'BUG: KFENCE: use-after-free read in kcheck_selftest+0x0/0x0',
    'UBSAN': 'UBSAN: array-index-out-of-bounds in kcheck/selftest.c:1:1',
    'bad-page': 'BUG: Bad page state in process kcheck  pfn:00000',
    'slub': 'BUG kmalloc-64 (Not tainted): Poison overwritten',
    'oops': 'Internal error: Oops: 0000000096000005 [#1]  SMP',
    'SError': 'SError Interrupt on CPU0, code 0x00000000 -- SError',
    'panic': 'Kernel panic - not syncing: kcheck selftest',
    'soft-lockup': 'watchdog: BUG: soft lockup - CPU#0 stuck for 22s! [kcheck:1]',
    'hard-lockup': 'Watchdog detected hard LOCKUP on cpu 0',
    'hung-task': 'INFO: task kcheck:1 blocked for more than 122 seconds.',
    'rcu-stall': 'rcu: INFO: rcu_preempt detected stalls on CPUs/tasks:',
    'lockdep': 'WARNING: possible circular locking dependency detected',
    'list-corruption': 'list_del corruption. prev->next should be 0000000000000000',
    'refcount': 'refcount_t: underflow; use-after-free.',
    'stack': 'stack-protector: Kernel stack is corrupted in: kcheck_selftest+0x0/0x0',
    'BUG': 'BUG: scheduling while atomic: kcheck/1/0x00000002',
    'WARNING': 'WARNING: kcheck/selftest.c:1 at kcheck_selftest+0x0/0x0, CPU#0: kcheck/1',
    'kmemleak': 'kmemleak: 1 new suspected memory leaks (see /sys/kernel/debug/kmemleak)',
}
# Taint bits (Documentation/admin-guide/tainted-kernels.rst) that mean a report happened.
TAINT_REPORT = {5: 'B bad page/KASAN/KFENCE', 7: 'D oops', 9: 'W warning', 14: 'L soft lockup', 4: 'M machine check'}
TAINT_LETTERS = 'PFSRMBUDAWCIOELKXTNJ'

PC_TS = re.compile(r'^(\d\d:\d\d:\d\d\.\d{3}) ')                 # bench/serial-log.ps1 prefix
K_PREFIX = re.compile(r'^\s*(<\d+>)?\[\s*(\d+\.\d+)\]\s*(\[\s*[CT]\d+\]\s*)?')
MARKER = re.compile(r'kcheck: (boot-check|selftest-start|selftest-end|case-start|case-end|case-result) ?(.*)$')
SELFTEST_LINE = re.compile(r'kcheck-selftest ([0-9a-f]{8}): (.*)$')
BOOT_START = re.compile(r'Booting Linux on physical CPU|^Linux version \d')


def classify(body):
    for cat, sev, rx in SIG_RE:
        if rx.search(body):
            return cat, sev
    return None, None


def mask(s):
    """IPv4 and MAC addresses out of a line: reports and command lines get posted."""
    s = re.sub(r'(^|[^0-9.])(\d{1,3}\.){3}\d{1,3}(?=[^0-9.]|$)', r'\1<ip>', s)
    return re.sub(r'\b[0-9a-fA-F]{2}(:[0-9a-fA-F]{2}){5}\b', '<mac>', s)


def kv(text):
    return dict(re.findall(r'(\w+)=(\S+)', text))


# ---------------------------------------------------------------------------------------------------------------
# Output in the same style as scripts/lib-preflight.sh: one numbered line per check, the moment it is done.
# ---------------------------------------------------------------------------------------------------------------
class Report:
    def __init__(self):
        self.n = 0
        self.fails = 0
        self.warns = 0
        self.lines = []

    def __call__(self, st, text):
        self.n += 1
        self.fails += st == 'FAIL'
        self.warns += st == 'WARN'
        line = '[%02d] %-4s %s' % (self.n, st, mask(text))
        print(line, flush=True)
        self.lines.append(line)


def say(text):
    print(mask(text), flush=True)


# ---------------------------------------------------------------------------------------------------------------
# Reading the running system (every path under KCHECK_ROOT so the tests can fake it).
# ---------------------------------------------------------------------------------------------------------------
def rd(path, default=None):
    try:
        with open(ROOT + path, 'rb') as f:
            return f.read().decode('utf-8', 'replace').strip()
    except OSError:
        return default


def rd_int(path):
    v = rd(path)
    try:
        return int(v.split()[0]) if v else None
    except ValueError:
        return None


def boot_id():
    return rd('/proc/sys/kernel/random/boot_id', 'unknown-boot')


def cmdline():
    return rd('/proc/cmdline', '')


def cmd_opt(name):
    """Last value of name= on the command line, '' for a bare flag, None when absent."""
    val = None
    for tok in cmdline().split():
        if tok == name:
            val = ''
        elif tok.startswith(name + '='):
            val = tok.split('=', 1)[1]
    return val


def kconfig():
    """The running kernel's config as {SYMBOL: value}, from /proc/config.gz or /boot/config-<release>."""
    text = None
    try:
        with gzip.open(ROOT + '/proc/config.gz', 'rt') as f:
            text = f.read()
    except OSError:
        rel = rd('/proc/sys/kernel/osrelease', '')
        text = rd('/boot/config-' + rel)
    cfg = {}
    for line in (text or '').splitlines():
        m = re.match(r'^CONFIG_(\w+)=(.*)$', line)
        if m:
            cfg[m.group(1)] = m.group(2)
    return cfg if text else None


def parse_size(s):
    m = re.match(r'^(\d+)([KkMmGg]?)$', s or '')
    if not m:
        return None
    return int(m.group(1)) * {'': 1, 'k': 1 << 10, 'm': 1 << 20, 'g': 1 << 30}[m.group(2).lower()]


def log_buf_size():
    if not ROOT:
        try:
            n = ctypes.CDLL(None, use_errno=True).klogctl(10, None, 0)   # SYSLOG_ACTION_SIZE_BUFFER
            if n > 0:
                return n
        except (OSError, AttributeError):
            pass
    return parse_size(cmd_opt('log_buf_len'))


def snapshot(kmsg_last=None):
    lockdep = rd('/proc/lockdep_stats')
    m = re.search(r'debug_locks:\s+(\d+)', lockdep or '')
    return {
        'time': time.time(),
        'boot': boot_id(),
        'seq': kmsg_last,
        'taint': rd_int('/proc/sys/kernel/tainted'),
        'warn_count': rd_int('/sys/kernel/warn_count'),
        'oops_count': rd_int('/sys/kernel/oops_count'),
        'hung_count': rd_int('/proc/sys/kernel/hung_task_detect_count'),
        'debug_locks': int(m.group(1)) if m else None,
    }


def taint_str(t):
    if t is None:
        return '?'
    return ''.join(TAINT_LETTERS[i] if t >> i & 1 else '' for i in range(len(TAINT_LETTERS))) or 'none'


# ---------------------------------------------------------------------------------------------------------------
# The kernel log with sequence numbers. /dev/kmsg hands out records oldest first; the first record's sequence
# number says how much was lost to wrapping, and a gap in the numbers says records were overwritten while read.
# KCHECK_KMSG may name a plain file in the same "pri,seq,usec,flags;msg" format (tests, or a saved dump).
# ---------------------------------------------------------------------------------------------------------------
def parse_kmsg_record(line):
    head, sep, msg = line.partition(';')
    if not sep:
        return None
    f = head.split(',')
    try:
        return {'level': int(f[0]) & 7, 'seq': int(f[1]), 'usec': int(f[2]), 'msg': msg.split('\n', 1)[0]}
    except (ValueError, IndexError):
        return None


def kmsg_read():
    """All records still in the buffer: (records, lost) where lost counts records overwritten while reading."""
    recs, lost = [], 0
    if os.path.isfile(KMSG):
        with open(KMSG, encoding='utf-8', errors='replace') as f:
            for line in f:
                if not line.startswith(' '):
                    r = parse_kmsg_record(line.rstrip('\n'))
                    if r:
                        recs.append(r)
        return recs, lost
    fd = os.open(KMSG, os.O_RDONLY | os.O_NONBLOCK)
    try:
        while True:
            try:
                data = os.read(fd, 65536)
            except BlockingIOError:
                break
            except OSError as e:
                if e.errno == errno.EPIPE:      # the reader fell behind: records overwritten
                    lost += 1
                    continue
                raise
            if not data:
                break
            r = parse_kmsg_record(data.decode('utf-8', 'replace'))
            if r:
                recs.append(r)
    finally:
        os.close(fd)
    return recs, lost


def kmsg_write(text):
    """Write one line at level 3 (err) so it reaches a console at the default level, and return its sequence
    number once it is seen in the log. The kernel rate-limits /dev/kmsg writers, so a dropped line is retried."""
    for attempt in range(6):
        if os.path.isfile(KMSG):
            recs, _ = kmsg_read()
            seq = recs[-1]['seq'] + 1 if recs else 0
            with open(KMSG, 'a') as f:
                f.write('3,%d,%d,-;%s\n' % (seq, int(time.time() * 1e6) % 10**12, text))
        else:
            with open(KMSG, 'w') as f:
                f.write('<3>' + text + '\n')
        recs, _ = kmsg_read()
        for r in reversed(recs[-400:]):
            if r['msg'] == text:
                return r['seq']
        if not FAST:
            time.sleep(1 + attempt)
    raise RuntimeError('could not get a line into the kernel log (rate limit or printk_devkmsg=off): ' + text)


def kmsg_last_seq():
    recs, _ = kmsg_read()
    return recs[-1]['seq'] if recs else -1


def scan_records(recs, lo, hi):
    """Classified hits among records with lo < seq <= hi. Returns (hits, continuity problems)."""
    problems = []
    window = [r for r in recs if lo < r['seq'] <= hi]
    first = recs[0]['seq'] if recs else None
    if first is None:
        problems.append('kernel log empty')
    elif first > lo + 1:
        problems.append('kernel log wrapped: records %d-%d are gone' % (lo + 1, min(first - 1, hi)))
    prev = None
    for r in window:
        if prev is not None and r['seq'] != prev + 1:
            problems.append('kernel log gap: records %d-%d missing' % (prev + 1, r['seq'] - 1))
        prev = r['seq']
    lines = [(r['seq'], r['msg']) for r in window]
    return find_hits(lines), problems


def find_hits(lines):
    """lines: [(position, text)]. A 'trace' review hit within 5 lines before or 60 after a report is that
    report's stack dump and is dropped."""
    raw = []
    for i, (pos, text) in enumerate(lines):
        if MARKER.search(text):
            continue
        st = SELFTEST_LINE.search(text)
        body = st.group(2) if st else text
        cat, sev = classify(body)
        if cat:
            raw.append({'i': i, 'pos': pos, 'cat': cat, 'sev': sev, 'line': mask(text.strip())[:300],
                        'selftest': st.group(1) if st else None})
    reports = [h['i'] for h in raw if h['sev'] == 'report']
    out = []
    for h in raw:
        if h['cat'] == 'trace' and any(-5 <= h['i'] - r <= 60 for r in reports):
            continue
        out.append(h)
    return out


# ---------------------------------------------------------------------------------------------------------------
# Known reports: a file of "<scope> <category> <regex>" lines. scope "boot" = accepted only before the self-test
# (a known splat during boot); scope "any" = known noise anywhere. A known hit is still printed, never hidden.
# ---------------------------------------------------------------------------------------------------------------
def load_known(path):
    known = []
    if not path:
        return known
    with open(path, encoding='utf-8') as f:
        for n, line in enumerate(f, 1):
            line = line.strip()
            if not line or line.startswith('#'):
                continue
            parts = line.split(None, 2)
            if len(parts) != 3 or parts[0] not in ('boot', 'any') or parts[1] not in REPORT_CATS + ['trace', 'oom', 'hw-error', 'fs-error']:
                raise SystemExit('kcheck: %s:%d: want "<boot|any> <category> <regex>"' % (path, n))
            known.append((parts[0], parts[1], re.compile(parts[2])))
    return known


def is_known(hit, known, scope):
    for sc, cat, rx in known:
        if cat == hit['cat'] and (sc == 'any' or sc == scope) and rx.search(hit['line']):
            return True
    return False


# ---------------------------------------------------------------------------------------------------------------
# Identity: what was actually under test. Recorded at boot-check and at every case start; a change aborts.
# ---------------------------------------------------------------------------------------------------------------
def build_id():
    """The vmlinux GNU build-id from /sys/kernel/notes: changes with every rebuilt kernel."""
    try:
        with open(ROOT + '/sys/kernel/notes', 'rb') as f:
            data = f.read()
    except OSError:
        return None
    i = 0
    while i + 12 <= len(data):
        namesz, descsz, typ = (int.from_bytes(data[i + k:i + k + 4], sys.byteorder) for k in (0, 4, 8))
        name_end = i + 12 + ((namesz + 3) & ~3)
        desc = data[name_end:name_end + descsz]
        if typ == 3 and data[i + 12:i + 12 + namesz].rstrip(b'\0') == b'GNU':
            return desc.hex()
        i = name_end + ((descsz + 3) & ~3)
    return None


def tree_stamp(top):
    """sha256 over (path, size, mtime) of every file under top: cheap, and any install or replace changes it."""
    h = hashlib.sha256()
    n = 0
    for d, dirs, files in os.walk(ROOT + top):
        dirs.sort()
        for name in sorted(files):
            p = os.path.join(d, name)
            try:
                st = os.lstat(p)
            except OSError:
                continue
            h.update(('%s\0%d\0%d\n' % (p[len(ROOT):], st.st_size, int(st.st_mtime))).encode())
            n += 1
    return '%s/%d' % (h.hexdigest()[:16], n) if n else None


def sha256_file(path):
    h = hashlib.sha256()
    with open(path, 'rb') as f:
        for chunk in iter(lambda: f.read(1 << 20), b''):
            h.update(chunk)
    return h.hexdigest()


def identity(fw_globs):
    rel = rd('/proc/sys/kernel/osrelease', '')
    ident = {
        'kernel_release': rel,
        'kernel_version': rd('/proc/sys/kernel/version', ''),
        'build_id': build_id(),
        'cmdline': mask(cmdline()),
        'bios_date': rd('/sys/class/dmi/id/bios_date'),
        'bios_version': rd('/sys/class/dmi/id/bios_version'),
        'firmware_tree': tree_stamp('/lib/firmware'),
        'modules_tree': tree_stamp('/lib/modules/' + rel) if rel else None,
        'modules': {},
        'firmware': {},
    }
    try:
        for m in sorted(os.listdir(ROOT + '/sys/module')):
            src = rd('/sys/module/%s/srcversion' % m)
            if src:
                ident['modules'][m] = src
    except OSError:
        pass
    for g in fw_globs:
        pat = g if g.startswith('/') else '/lib/firmware/' + g
        matches = sorted(glob.glob(ROOT + pat))
        if not matches:
            ident['firmware'][pat] = 'MISSING'
        for p in matches:
            if os.path.isfile(p):
                ident['firmware'][p[len(ROOT):]] = sha256_file(p)
    return ident


def ident_hash(ident):
    return hashlib.sha256(json.dumps(ident, sort_keys=True).encode()).hexdigest()[:12]


def ident_diff(expected, actual):
    """Fields of expected that differ in actual (only the fields expected lists are compared)."""
    diffs = []
    for k, v in expected.items():
        a = actual.get(k)
        if isinstance(v, dict):
            a = a or {}
            for kk, vv in v.items():
                if a.get(kk) != vv:
                    diffs.append('%s[%s]: expected %s, found %s' % (k, kk, vv, a.get(kk, 'absent')))
        elif a != v:
            diffs.append('%s: expected %s, found %s' % (k, v, a))
    return diffs


# ---------------------------------------------------------------------------------------------------------------
# Per-boot state, kept under STATE/<boot id>/.
# ---------------------------------------------------------------------------------------------------------------
def bdir():
    d = os.path.join(STATE, boot_id())
    os.makedirs(os.path.join(d, 'cases'), exist_ok=True)
    return d


def jload(path):
    try:
        with open(path, encoding='utf-8') as f:
            return json.load(f)
    except (OSError, ValueError):
        return None


def jsave(path, obj):
    tmp = path + '.tmp'
    with open(tmp, 'w', encoding='utf-8') as f:
        json.dump(obj, f, indent=1, sort_keys=True)
        f.flush()
        os.fsync(f.fileno())
    os.replace(tmp, path)


# ---------------------------------------------------------------------------------------------------------------
# boot-check
# ---------------------------------------------------------------------------------------------------------------
def detectors(cfg):
    """Which report detectors this kernel has and whether they are armed. None = not built."""
    c = cfg or {}
    on = lambda s: c.get(s) in ('y', 'm')
    d = {}
    d['KASAN'] = ('multi-shot' if cmd_opt('kasan_multi_shot') is not None else 'single-shot') if on('KASAN') else None
    if on('KFENCE'):
        iv = rd_int('/sys/module/kfence/parameters/sample_interval')
        d['KFENCE'] = 'on' if (iv or 0) > 0 else 'off (sample_interval=0)'
    else:
        d['KFENCE'] = None
    d['UBSAN'] = 'on' if on('UBSAN') else None
    d['lockdep'] = 'on' if on('PROVE_LOCKING') else None
    d['DEBUG_LIST'] = 'on' if on('DEBUG_LIST') or on('LIST_HARDENED') else None
    d['SLUB_DEBUG'] = ('on (slub_debug=%s)' % cmd_opt('slub_debug')) if cmd_opt('slub_debug') is not None \
        else ('built, off' if on('SLUB_DEBUG') else None)
    d['hung-task'] = (('on (%ss)' % rd('/proc/sys/kernel/hung_task_timeout_secs')) if (rd_int('/proc/sys/kernel/hung_task_timeout_secs') or 0) > 0
                      else 'off (timeout 0)') if on('DETECT_HUNG_TASK') else None
    d['soft-lockup'] = ('on' if rd_int('/proc/sys/kernel/soft_watchdog') != 0 else 'off') if on('SOFTLOCKUP_DETECTOR') else None
    d['hard-lockup'] = ('on' if rd_int('/proc/sys/kernel/nmi_watchdog') not in (0, None) else 'off') \
        if on('HARDLOCKUP_DETECTOR') else None
    d['rcu-stall'] = 'off (suppressed)' if rd_int('/sys/module/rcupdate/parameters/rcu_cpu_stall_suppress') else 'on'
    d['kmemleak'] = 'on' if on('DEBUG_KMEMLEAK') and cmd_opt('kmemleak') != 'off' else None
    return d


def cmd_boot_check(a):
    rep = Report()
    say('== kcheck boot-check, boot %s' % boot_id())
    cl = cmdline()
    cfg = kconfig()
    if cfg is None:
        rep('WARN', 'kernel config not readable (/proc/config.gz, /boot/config-*): detector list is a guess')

    # serial console: the primary source must be fed
    cons = [t.split('=', 1)[1] for t in cl.split() if t.startswith('console=')]
    if any(c.split(',')[0] == a.serial_console for c in cons):
        rep('PASS', 'serial console %s on the command line (%s)' % (a.serial_console, ' '.join('console=' + c for c in cons)))
    else:
        rep('FAIL', 'no console=%s on the command line: the serial capture would miss kernel reports' % a.serial_console)

    # console log level: WARNING and lockdep reports print at level 4, which the default console level (4) drops
    pr = (rd('/proc/sys/kernel/printk') or '').split()
    lvl = int(pr[0]) if pr and pr[0].isdigit() else None
    ign = rd('/sys/module/printk/parameters/ignore_loglevel') == 'Y'
    if ign or (lvl is not None and lvl >= 5):
        rep('PASS', 'console log level %s%s: warnings (level 4) reach the serial console' % (lvl, ', ignore_loglevel' if ign else ''))
    else:
        rep('FAIL', 'console log level %s: WARNING and lockdep reports (level 4) never reach serial; boot with loglevel=5 or higher, or run dmesg -n 5' % lvl)

    if rd('/sys/module/printk/parameters/time') == 'N':
        rep('WARN', 'printk times off: serial lines carry no kernel time')

    devkmsg = rd('/proc/sys/kernel/printk_devkmsg', 'ratelimit')
    if devkmsg == 'off':
        rep('FAIL', 'printk_devkmsg=off: case markers cannot be written to the kernel log')
    else:
        rep('PASS', 'printk_devkmsg=%s: markers can be written' % devkmsg)

    size = log_buf_size()
    if size and size >= a.min_log_buf:
        rep('PASS', 'kernel log buffer %d KiB (minimum %d KiB)' % (size >> 10, a.min_log_buf >> 10))
    else:
        rep('FAIL', 'kernel log buffer %s KiB, minimum %d KiB: add log_buf_len=16M' % ((size or 0) >> 10, a.min_log_buf >> 10))

    recs, _ = kmsg_read()
    if recs and recs[0]['seq'] == 0:
        rep('PASS', 'kernel log complete since boot (%d records, first sequence 0)' % len(recs))
    else:
        rep('WARN', 'kernel log already wrapped (first sequence %s): boot messages only on serial' % (recs[0]['seq'] if recs else '?'))

    det = detectors(cfg)
    rep('INFO', 'detectors: ' + ', '.join('%s %s' % (k, v or 'not built') for k, v in det.items()))
    if det['KASAN'] == 'single-shot':
        rep('FAIL', 'KASAN without kasan_multi_shot: only the first report of the boot prints, later cases would look clean')
    pow_ = rd_int('/proc/sys/kernel/panic_on_warn')
    if a.panic_on_warn != 'any' and pow_ is not None and pow_ != int(a.panic_on_warn):
        rep('FAIL', 'panic_on_warn=%s, policy %s (0: keep running and count every warning; 1: stop at the first)' % (pow_, a.panic_on_warn))
    else:
        rep('PASS', 'panic_on_warn=%s (policy %s); panic_on_oops=%s' % (pow_, a.panic_on_warn, rd_int('/proc/sys/kernel/panic_on_oops')))
    for name in ('hung-task', 'soft-lockup', 'rcu-stall'):
        if det.get(name) and det[name].startswith('off'):
            rep('WARN', '%s detector built but %s' % (name, det[name]))
    for p, what in (('/sys/kernel/warn_count', 'warn_count'), ('/sys/kernel/oops_count', 'oops_count')):
        if rd(p) is None:
            rep('WARN', '%s not available: the counter cross-check is off for it' % what)

    # reports already this boot (before any case)
    known = load_known(a.known)
    snap = snapshot(recs[-1]['seq'] if recs else -1)
    hits, _ = scan_records(recs, -1, snap['seq'])
    hits = [h for h in hits if not h['selftest']]
    accepted = [h for h in hits if is_known(h, known, 'boot')]
    unaccepted = [h for h in hits if h not in accepted and h['sev'] == 'report']
    for h in accepted:
        rep('INFO', 'known boot report (listed in %s): %s' % (a.known, h['line']))
    for h in unaccepted:
        rep('FAIL', 'report already this boot [%s]: %s' % (h['cat'], h['line']))
    allowed = set(a.allow_taint)
    explained = 0
    for h in accepted:
        explained |= 1 << CAT_TAINT[h['cat']] if h['cat'] in CAT_TAINT else 0
    taint = snap['taint'] or 0
    bad = [TAINT_LETTERS[i] for i in range(len(TAINT_LETTERS))
           if taint >> i & 1 and TAINT_LETTERS[i] not in allowed and not explained >> i & 1]
    blind = [TAINT_LETTERS[i] for i in range(len(TAINT_LETTERS)) if taint >> i & 1 and explained >> i & 1]
    if bad:
        rep('FAIL', 'kernel already tainted %s (not allowed or explained: %s)' % (taint_str(snap['taint']), ''.join(bad)))
    elif blind:
        rep('WARN', 'kernel tainted %s by the known boot report(s); taint flag(s) %s are blind from here (counters and logs still count)'
            % (taint_str(snap['taint']), ''.join(blind)))
    else:
        rep('PASS', 'taint %s' % taint_str(snap['taint']))
    if snap['debug_locks'] == 0:
        rep('WARN' if accepted else 'FAIL', 'lockdep has switched itself off (debug_locks 0): lock bugs are not covered on this boot')

    ident = identity(a.fw)
    if a.expect_identity:
        diffs = ident_diff(jload(a.expect_identity) or {}, ident)
        for d in diffs:
            rep('FAIL', 'identity: ' + d)
        if not diffs:
            rep('PASS', 'identity matches %s' % a.expect_identity)
    else:
        rep('WARN', 'no --expect-identity: kernel/firmware/module identity recorded but not checked against the set')
    if not a.fw:
        rep('WARN', 'no --fw globs: firmware files are only covered by the /lib/firmware tree stamp')
    rep('INFO', 'identity %s: %s build-id %s, bios %s, firmware tree %s' % (
        ident_hash(ident), ident['kernel_release'], (ident['build_id'] or '?')[:16], ident['bios_date'], ident['firmware_tree']))

    ok = rep.fails == 0
    d = bdir()
    jsave(os.path.join(d, 'bootcheck.json'), {
        'result': 'PASS' if ok else 'FAIL', 'detectors': det, 'snapshot': snap, 'identity': ident,
        'ident_hash': ident_hash(ident), 'fw': a.fw, 'expect_identity': a.expect_identity, 'known': a.known,
        'allow_taint': a.allow_taint, 'lines': rep.lines})
    kmsg_write('kcheck: boot-check boot=%s result=%s ident=%s' % (boot_id()[:8], 'PASS' if ok else 'FAIL', ident_hash(ident)))
    say('== kcheck boot-check %s, %d warning(s), %d checks' % ('PASS' if ok else 'FAIL (%d failed)' % rep.fails, rep.warns, rep.n))
    return PASS if ok else REFUSED


# ---------------------------------------------------------------------------------------------------------------
# selftest
# ---------------------------------------------------------------------------------------------------------------
def lkdtm_types():
    try:
        with open(LKDTM) as f:
            return set(f.read().split())
    except OSError:
        return set()


def lkdtm_available():
    if not os.path.exists(LKDTM) and not ROOT:
        if not os.path.ismount('/sys/kernel/debug'):
            subprocess.call(['mount', '-t', 'debugfs', 'none', '/sys/kernel/debug'], stderr=subprocess.DEVNULL)
        if not os.path.exists(LKDTM):
            subprocess.call(['modprobe', 'lkdtm'], stderr=subprocess.DEVNULL)
    return os.path.exists(LKDTM)


def lkdtm_fire(kind):
    with open(LKDTM, 'w') as f:
        f.write(kind + '\n')


def wait_for(cond, secs):
    end = time.time() + (0 if FAST else secs)
    while True:
        v = cond()
        if v or time.time() >= end:
            return v
        time.sleep(0.5)


def cmd_selftest(a):
    rep = Report()
    d = bdir()
    bc = jload(os.path.join(d, 'bootcheck.json'))
    if not bc or bc.get('result') != 'PASS':
        say('kcheck: refused: run boot-check on this boot first (and get a PASS)')
        return REFUSED
    run = secrets.token_hex(4)
    cats = ','.join(REPORT_CATS)
    say('== kcheck selftest run %s, boot %s' % (run, boot_id()))
    s0 = snapshot(kmsg_write('kcheck: selftest-start run=%s boot=%s cats=%s' % (run, boot_id()[:8], cats)))

    # 1. synthetic: one line per report category through the kernel log
    for i, cat in enumerate(REPORT_CATS):
        kmsg_write('kcheck-selftest %s: %s' % (run, SAMPLES[cat]))
        if not FAST and i % 8 == 7:
            time.sleep(5)       # /dev/kmsg writers get bursts of 10 per 5 s
    recs, _ = kmsg_read()
    hits, problems = scan_records(recs, s0['seq'], recs[-1]['seq'])
    # a category counts only when its own sample line was classified as that category
    seen = {h['cat'] for h in hits if h['selftest'] == run and SAMPLES.get(h['cat'], '\0') in h['line']}
    missing = [c for c in REPORT_CATS if c not in seen]
    if problems:
        rep('FAIL', 'kernel log continuity during self-test: ' + '; '.join(problems))
    if missing:
        rep('FAIL', 'synthetic reports not recognised: %s' % ', '.join(missing))
    else:
        rep('PASS', 'all %d synthetic report categories written and recognised in the kernel log' % len(REPORT_CATS))

    # 2. real reports from the kernel itself (lkdtm), which also proves the counters and taint flags move
    real = []
    det = bc.get('detectors', {})
    if a.real != 'no':
        if not lkdtm_available():
            (rep('FAIL', 'lkdtm not available (CONFIG_LKDTM) and --real yes') if a.real == 'yes'
             else rep('WARN', 'lkdtm not available (CONFIG_LKDTM): real-report self-test skipped, synthetic only'))
        else:
            types = lkdtm_types()
            if rd_int('/proc/sys/kernel/panic_on_warn') == 1:
                rep('WARN', 'panic_on_warn=1: the lkdtm WARNING test would panic the board, skipped')
            elif 'WARNING' in types or not types:
                real.append(('WARNING', 'WARNING', 'warn_count', 9))
            if det.get('KASAN') == 'multi-shot' and ('READ_AFTER_FREE' in types or not types):
                real.append(('READ_AFTER_FREE', 'KASAN', None, 5))
            elif det.get('KASAN') == 'single-shot':
                rep('WARN', 'KASAN single-shot: a self-test KASAN report would use up the only report, skipped')
    for kind, cat, counter, bit in real:
        before = snapshot(kmsg_last_seq())
        lkdtm_fire(kind)

        def found():
            r, _ = kmsg_read()
            hh, _ = scan_records(r, before['seq'], r[-1]['seq'] if r else -1)
            return [h for h in hh if h['cat'] == cat and not h['selftest']]
        hh = wait_for(found, 10)
        after = snapshot(kmsg_last_seq())
        notes = []
        if not hh:
            notes.append('no %s report in the kernel log' % cat)
        if counter and before[counter] is not None and not (after[counter] or 0) > before[counter]:
            notes.append('%s did not rise' % counter)
        if after['taint'] is not None and not after['taint'] >> bit & 1:
            notes.append('taint %s not set' % TAINT_LETTERS[bit])
        if notes:
            rep('FAIL', 'lkdtm %s: %s' % (kind, '; '.join(notes)))
        else:
            rep('PASS', 'lkdtm %s: %s report seen%s, taint %s set' % (kind, cat, ', %s rose' % counter if counter else '', TAINT_LETTERS[bit]))

    ok = rep.fails == 0
    end_seq = kmsg_write('kcheck: selftest-end run=%s boot=%s result=%s real=%s' % (
        run, boot_id()[:8], 'PASS' if ok else 'FAIL', '+'.join(k for k, *_ in real) or 'none'))
    base = snapshot(end_seq)
    jsave(os.path.join(d, 'selftest.json'), {'result': 'PASS' if ok else 'FAIL', 'run': run, 'start': s0,
                                             'baseline': base, 'real': [k for k, *_ in real], 'lines': rep.lines})
    say('== kcheck selftest %s (synthetic %d categories, real: %s); baseline taint %s' % (
        'PASS' if ok else 'FAIL', len(REPORT_CATS), ', '.join(k for k, *_ in real) or 'none', taint_str(base['taint'])))
    say('   the serial scan must also see this self-test (run %s) before any case on this boot can PASS' % run)
    return PASS if ok else FAIL


# ---------------------------------------------------------------------------------------------------------------
# start / end / run
# ---------------------------------------------------------------------------------------------------------------
# What each kind of report does to the counters and taint flags. check_panic_on_warn() counts warn_count for
# WARN, UBSAN, KFENCE and single-shot KASAN; KASAN, KFENCE and bad page state set taint B.
WARN_COUNTING = {'WARNING', 'UBSAN', 'KFENCE', 'KASAN'}
CAT_TAINT = {'WARNING': 9, 'KASAN': 5, 'KFENCE': 5, 'bad-page': 5, 'oops': 7, 'soft-lockup': 14}


def counters_moved(a, b, knowns=(), log_complete=True):
    """What changed between two snapshots that means a report happened. Known (listed) reports seen in a complete
    kernel log are allowed for: their warn_count steps and taint flags are not counted."""
    out = []
    allow_warn = sum(1 for h in knowns if h['cat'] in WARN_COUNTING) if log_complete else 0
    allow_bits = 0
    for h in knowns if log_complete else ():
        if h['cat'] in CAT_TAINT:
            allow_bits |= 1 << CAT_TAINT[h['cat']]
    for k, what, allow in (('warn_count', 'warnings', allow_warn), ('oops_count', 'oopses', 0), ('hung_count', 'hung tasks', 0)):
        if a.get(k) is not None and b.get(k) is not None and b[k] - a[k] > allow:
            out.append('%s +%d (%s%s)' % (k, b[k] - a[k], what, ', %d known' % allow if allow else ''))
    if a.get('taint') is not None and b.get('taint') is not None:
        new = b['taint'] & ~a['taint'] & ~allow_bits
        for bit, what in sorted(TAINT_REPORT.items()):
            if new >> bit & 1:
                out.append('new taint %s' % what)
    if a.get('debug_locks') == 1 and b.get('debug_locks') == 0:
        out.append('lockdep switched itself off (a lockdep report)')
    return out


def cmd_start(a):
    if not CASE_RE.match(a.case):
        say('kcheck: case names are 1-64 of A-Z a-z 0-9 . _ -')
        return REFUSED
    d = bdir()
    bc = jload(os.path.join(d, 'bootcheck.json'))
    stt = jload(os.path.join(d, 'selftest.json'))
    path = os.path.join(d, 'cases', a.case + '.start.json')
    if os.path.exists(path) or os.path.exists(os.path.join(d, 'cases', a.case + '.json')):
        say('kcheck: refused: case %s already ran on this boot; use a new case name (nothing is overwritten)' % a.case)
        return REFUSED
    gates = []
    if not bc or bc.get('result') != 'PASS':
        gates.append('boot-check has not passed on this boot')
    if not stt or stt.get('result') != 'PASS':
        gates.append('self-test has not passed on this boot')
    if gates and not a.force:
        say('kcheck: refused: ' + '; '.join(gates) + ' (--force runs the case anyway, but it can never PASS)')
        return REFUSED

    fw = (bc or {}).get('fw', []) + a.fw
    ident = identity(fw)
    expect = a.expect_identity or (bc or {}).get('expect_identity')
    diffs = ident_diff(jload(expect) or {}, ident) if expect else []
    if bc:   # drift since boot-check on this boot: a firmware file installed, a module rebuilt or reloaded
        base_ident = bc['identity']
        diffs += ['since boot-check: ' + x for x in ident_diff(
            {k: v for k, v in base_ident.items() if k != 'modules'}, ident)]
        diffs += ['since boot-check: ' + x for x in ident_diff({'modules': base_ident.get('modules', {})}, ident)
                  if not x.endswith('found absent')]     # a module unloaded since is fine; a changed one is not
    if diffs:
        for x in diffs:
            say('kcheck: identity mismatch: ' + x)
        kmsg_write('kcheck: case-start case=%s run=refused boot=%s identity-mismatch' % (a.case, boot_id()[:8]))
        say('kcheck: refused: the system under test is not the one this set is about')
        return REFUSED

    # dirty boot: anything since the self-test baseline (a report, a counter or taint change, an earlier failed
    # case). A gap in the kernel log alone does not make the boot dirty when the counters and earlier cases are clean.
    dirty, notes = [], []
    if stt:
        base = stt['baseline']
        recs, _ = kmsg_read()
        hits, problems = scan_records(recs, base['seq'], recs[-1]['seq'] if recs else -1)
        known = load_known((bc or {}).get('known'))
        knowns = [h for h in hits if not h['selftest'] and is_known(h, known, 'any')]
        for h in hits:
            if not h['selftest'] and h not in knowns:
                dirty.append('%s [%s]: %s' % (h['sev'], h['cat'], h['line']))
        dirty += counters_moved(base, snapshot(), knowns, not problems)
        for f in sorted(os.listdir(os.path.join(d, 'cases'))):
            r = jload(os.path.join(d, 'cases', f)) if not f.endswith('.start.json') else None
            if r and r.get('verdict') == 'FAIL':
                dirty.append('earlier case %s FAILED on this boot' % r.get('case'))
        if problems:
            notes.append('kernel log since the self-test incomplete (%s): dirty check used counters only' % '; '.join(problems))
    run = secrets.token_hex(4)
    seq = kmsg_write('kcheck: case-start case=%s run=%s boot=%s ident=%s%s' % (
        a.case, run, boot_id()[:8], ident_hash(ident), ' dirty=1' if dirty else ''))
    s = snapshot(seq)
    jsave(path, {'case': a.case, 'run': run, 'start': s, 'identity': ident, 'ident_hash': ident_hash(ident), 'fw': fw,
                 'dirty': dirty, 'notes': notes, 'gates': gates, 'forced': bool(gates)})
    say('kcheck: case %s started (run %s, kernel log seq %d, taint %s)' % (a.case, run, seq, taint_str(s['taint'])))
    for x in notes:
        say('kcheck: note: ' + x)
    for x in dirty:
        say('kcheck: DIRTY BOOT, this case will be INCONCLUSIVE: ' + x)
    return PASS


def cmd_end(a):
    d = bdir()
    path = os.path.join(d, 'cases', a.case + '.start.json')
    st = jload(path)
    if not st:
        say('kcheck: no started case %s on this boot (boot %s)' % (a.case, boot_id()))
        return REFUSED
    if a.settle and not FAST:
        time.sleep(a.settle)      # late reports (work queues, RCU callbacks) land after the command returns
    end_seq = kmsg_write('kcheck: case-end case=%s run=%s boot=%s' % (a.case, st['run'], boot_id()[:8]))
    e = snapshot(end_seq)
    recs, lost = kmsg_read()
    hits, problems = scan_records(recs, st['start']['seq'], end_seq)
    if lost:
        problems.append('%d record(s) overwritten while reading' % lost)
    bc = jload(os.path.join(d, 'bootcheck.json')) or {}
    known = load_known(bc.get('known'))
    reports = [h for h in hits if h['sev'] == 'report' and not h['selftest'] and not is_known(h, known, 'any')]
    reviews = [h for h in hits if h['sev'] == 'review' and not h['selftest'] and not is_known(h, known, 'any')]
    knowns = [h for h in hits if not h['selftest'] and is_known(h, known, 'any')]
    moved = counters_moved(st['start'], e, knowns, not problems)
    ident = identity(st.get('fw', bc.get('fw', [])))
    reasons, codes = [], []
    if reports:
        codes.append('report')
    if moved:
        codes.append('counter')
        if not reports:
            reasons.append('counters moved but the kernel log shows no report: the report was lost or not printed')
    if ident_hash(ident) != st['ident_hash']:
        codes.append('ident-changed')
        reasons += ['identity changed during the case: ' + x for x in ident_diff(st['identity'], ident)]
    verdict = FAIL if codes else PASS
    if verdict == PASS:
        if problems:
            codes.append('kmsg-lost')
        if st['dirty']:
            codes.append('dirty')
        if st['forced']:
            codes.append('ungated')
        if reviews:
            codes.append('review')
        if codes:
            verdict = INCONCLUSIVE
    res = {'case': a.case, 'run': st['run'], 'boot': boot_id(), 'verdict': VERDICT_NAME[verdict], 'codes': codes,
           'reasons': reasons, 'reports': reports, 'reviews': reviews, 'known': knowns, 'counters': moved,
           'kmsg_problems': problems, 'dirty': st['dirty'], 'notes': st.get('notes', []), 'gates': st['gates'], 'start': st['start'], 'end': e,
           'ident_hash': st['ident_hash'], 'detectors': bc.get('detectors')}
    jsave(os.path.join(d, 'cases', a.case + '.json'), res)
    kmsg_write('kcheck: case-result case=%s run=%s boot=%s verdict=%s codes=%s reports=%d' % (
        a.case, st['run'], boot_id()[:8], VERDICT_NAME[verdict], ','.join(codes) or 'none', len(reports)))
    print_case(res)
    return verdict


def list_hits(hits, label, indent, where=False, limit=10):
    """Per-category counts, then the first lines (a run can produce hundreds of reports)."""
    if not hits:
        return
    counts = {}
    for h in hits:
        counts[h['cat']] = counts.get(h['cat'], 0) + 1
    say('%s%s count: %s' % (indent, label, ', '.join('%s %d' % kv_ for kv_ in sorted(counts.items()))))
    for h in hits[:limit]:
        say('%s%s [%s] %s%s' % (indent, label, h['cat'], h['line'], '  (%s)' % h['where'] if where and 'where' in h else ''))
    if len(hits) > limit:
        say('%s... %d more (all of them in --json)' % (indent, len(hits) - limit))


def print_case(r):
    say('== kcheck case %s: board-side %s%s' % (r['case'], r['verdict'], ' (%s)' % ', '.join(r['codes']) if r['codes'] else ''))
    list_hits(r['reports'], 'REPORT', '   ')
    list_hits(r['reviews'], 'REVIEW', '   ')
    list_hits(r['known'], 'known ', '   ')
    for x in r['counters'] + r['reasons'] + r['kmsg_problems'] + r['dirty'] + r['notes'] + r['gates']:
        say('   - ' + x)
    if r['verdict'] == 'PASS':
        say('   board side clean; the final verdict is the serial scan (kcheck.py scan)')


def cmd_run(a):
    rc = cmd_start(a)
    if rc != PASS:
        return rc
    say('kcheck: running: ' + ' '.join(a.command))
    try:
        cmd_rc = subprocess.call(a.command)
    except OSError as e:
        say('kcheck: could not run the command: %s' % e)
        cmd_rc = 127
    say('kcheck: command exit status %d' % cmd_rc)
    return cmd_end(a)


def cmd_identity(a):
    ident = identity(a.fw)
    if a.save:
        jsave(a.save, ident)
        say('kcheck: identity %s saved to %s' % (ident_hash(ident), a.save))
    else:
        print(json.dumps(ident, indent=1, sort_keys=True))
    return PASS


# ---------------------------------------------------------------------------------------------------------------
# scan: the serial capture, case by case. This is the final verdict.
# ---------------------------------------------------------------------------------------------------------------
def scan_lines(paths):
    for p in paths:
        with open(p, encoding='utf-8', errors='replace') as f:
            for n, line in enumerate(f, 1):
                yield p, n, line.rstrip('\r\n')


def cmd_scan(a):
    known = load_known(a.known)
    events = []
    for p, n, raw in scan_lines(a.serial):
        line = PC_TS.sub('', raw, count=1)
        if line.startswith('=== '):
            if 'NO SERIAL DATA' in line or 'logger start' in line:
                events.append({'type': 'gap', 'where': '%s:%d' % (p, n), 'text': line})
            continue
        body = K_PREFIX.sub('', line, count=1)
        if BOOT_START.search(body):
            # "Booting Linux" and "Linux version" open the same boot
            if not any(e['type'] == 'boot' for e in events[-10:]):
                events.append({'type': 'boot', 'where': '%s:%d' % (p, n)})
            continue
        m = MARKER.search(body)
        if m:
            events.append({'type': m.group(1), 'kv': kv(m.group(2)), 'where': '%s:%d' % (p, n), 'text': body})
            continue
        events.append({'type': 'line', 'where': '%s:%d' % (p, n), 'text': body})
    # classify the plain lines as a block, so stack dumps next to a report fold into it
    plain = [(i, e['text']) for i, e in enumerate(events) if e['type'] == 'line']
    hits = {h['pos']: h for h in find_hits(plain)}

    boots, cases = [], []
    boot = {'n': 0, 'id': None, 'selftest': None, 'reports': [], 'cases': [], 'where': 'start of capture'}
    boots.append(boot)
    cur = None
    selftest = None
    last_closed = None

    def close_open(reason, fail):
        nonlocal cur
        if cur:
            (cur['fail'] if fail else cur['inc']).append(reason)
            cur = None

    for i, e in enumerate(events):
        t = e['type']
        if t == 'boot':
            close_open('board reset or rebooted during the case (no case-end), at %s' % e['where'], True)
            if selftest and not selftest.get('ended'):
                selftest['ok'] = False
            boot = {'n': len(boots), 'id': None, 'selftest': None, 'reports': [], 'cases': [], 'where': e['where']}
            boots.append(boot)
            selftest = None
            last_closed = None
        elif t == 'gap':
            if cur:
                cur['inc'].append('serial capture gap during the case: %s (%s)' % (e['text'][4:60], e['where']))
            if selftest and not selftest.get('ended'):
                selftest['ok'] = False
        elif t == 'boot-check':
            boot['id'] = boot['id'] or e['kv'].get('boot')
            boot['bootcheck'] = e['kv'].get('result')
        elif t == 'selftest-start':
            boot['id'] = boot['id'] or e['kv'].get('boot')
            selftest = {'run': e['kv'].get('run'), 'cats': set((e['kv'].get('cats') or '').split(',')) - {''},
                        'seen': set(), 'ok': True, 'ended': False, 'real': []}
            boot['selftest'] = selftest
        elif t == 'selftest-end':
            if selftest and selftest['run'] == e['kv'].get('run'):
                selftest['ended'] = True
                selftest['board'] = e['kv'].get('result')
        elif t == 'case-start':
            boot['id'] = boot['id'] or e['kv'].get('boot')
            if e['kv'].get('run') == 'refused':
                continue
            close_open('a new case started before this one ended (%s)' % e['where'], False)
            cur = {'case': e['kv'].get('case'), 'run': e['kv'].get('run'), 'boot': boot, 'ident': e['kv'].get('ident'),
                   'where': e['where'], 'reports': [], 'reviews': [], 'known': [], 'after': [], 'fail': [], 'inc': [],
                   'ended': False, 'board': None, 'dirty_prior': list(boot['reports']), 'board_dirty': e['kv'].get('dirty') == '1'}
            st = boot['selftest']
            cur['selftest_ok'] = bool(st and st['ok'] and st['ended'] and st.get('board') == 'PASS' and st['cats']
                                     and st['cats'] <= st['seen'])
            cases.append(cur)
            boot['cases'].append(cur)
        elif t == 'case-end':
            if cur and cur['run'] == e['kv'].get('run'):
                cur['ended'] = True
                last_closed = cur
                cur = None
        elif t == 'case-result':
            for c in reversed(boot['cases']):
                if c['run'] == e['kv'].get('run'):
                    c['board'] = e['kv']
                    break
        elif t == 'line' and i in hits:
            h = dict(hits[i], where=e['where'])
            if h['selftest']:
                if selftest and h['selftest'] == selftest['run'] and not selftest['ended']:
                    selftest['seen'].add(h['cat'])
                continue
            if selftest and not selftest['ended'] and h['cat'] in ('WARNING', 'KASAN', 'trace'):
                selftest['real'].append(h)     # lkdtm's own reports, expected inside the self-test window
                continue
            if is_known(h, known, 'any') or (not boot['cases'] and not selftest and is_known(h, known, 'boot')):
                if cur:
                    cur['known'].append(h)
                continue
            if cur:
                (cur['reports'] if h['sev'] == 'report' else cur['reviews']).append(h)
            elif last_closed and h['sev'] == 'report':
                last_closed['after'].append(h)   # a late report (work queue, RCU callback): the previous case did it
            if h['sev'] == 'report':
                boot['reports'].append(h)
    if cur:
        cur['inc'].append('capture ends while the case is running (no case-end)')

    rank = {PASS: 0, INCONCLUSIVE: 1, FAIL: 2}
    worst = PASS
    out = []
    for c in cases:
        fail, inc = list(c['fail']), list(c['inc'])
        if c['reports']:
            fail.append('%d report(s) during the case' % len(c['reports']))
        if c['after']:
            fail.append('%d report(s) after the case ended, before the next case started' % len(c['after']))
        b = c['board']
        if b and b.get('verdict') == 'FAIL':
            fail.append('board-side FAIL (%s)' % b.get('codes'))
        if not c['ended'] and not fail:
            inc.append('no case-end marker on serial')
        if not c['selftest_ok']:
            inc.append('no passing self-test on serial for this boot (every report category must show)')
        if c['dirty_prior']:
            inc.append('dirty boot: %d report(s) earlier on this boot, first: %s' % (len(c['dirty_prior']), c['dirty_prior'][0]['line']))
        elif c['board_dirty']:
            inc.append('dirty boot (board side: counters, taint or an earlier failed case before this case)')
        if c['reviews']:
            inc.append('%d line(s) to review (stack dump, I/O or hardware error)' % len(c['reviews']))
        if b is None:
            inc.append('no board-side case-result on serial (counter and taint cross-check missing)')
        elif b.get('verdict') == 'INCONCLUSIVE':
            # the board's kernel log losing records does not matter when serial has the whole case
            codes = set((b.get('codes') or '').split(',')) - {'kmsg-lost', 'none', ''}
            if codes:
                inc.append('board-side INCONCLUSIVE (%s)' % ','.join(sorted(codes)))
        v = FAIL if fail else INCONCLUSIVE if inc else PASS
        if rank[v] > rank[worst]:
            worst = v
        out.append({'case': c['case'], 'run': c['run'], 'boot': c['boot']['id'], 'boot_n': c['boot']['n'],
                    'ident': c['ident'], 'verdict': VERDICT_NAME[v], 'fail': fail, 'inconclusive': inc,
                    'reports': c['reports'] + c['after'], 'reviews': c['reviews'], 'known': c['known'], 'where': c['where']})
    idents = sorted({c['ident'] for c in out if c['ident']})
    set_notes = []
    if len(idents) > 1:
        set_notes.append('cases ran on %d different identities (%s): kernel, firmware or modules changed between cases'
                         % (len(idents), ', '.join(idents)))
        if worst == PASS:
            worst = INCONCLUSIVE
    in_case = [h for c in cases for h in c['reports'] + c['after']]
    orphan = [h for bt in boots for h in bt['reports'] if h not in in_case]
    if orphan:
        worst = FAIL       # a report is a report, even outside every case
    if not cases:
        set_notes.append('no kcheck case markers found in the capture')
        if worst == PASS:
            worst = INCONCLUSIVE

    for bt in boots:
        st = bt['selftest']
        if st:
            miss = sorted(st['cats'] - st['seen'])
            say('boot %d (%s): self-test run %s %s%s%s' % (
                bt['n'], bt['id'] or '?', st['run'], 'seen on serial' if not miss and st['ended'] else 'INCOMPLETE on serial',
                ', board %s' % st.get('board') if st.get('board') else '', ', missing ' + ','.join(miss) if miss else ''))
    for r in out:
        say('%-12s %s (boot %d %s, ident %s, %s)' % (r['verdict'], r['case'], r['boot_n'], r['boot'] or '?', r['ident'], r['where']))
        list_hits(r['reports'], 'REPORT', '     ', True)
        list_hits(r['reviews'], 'REVIEW', '     ', True)
        list_hits(r['known'], 'known ', '     ', True)
        for x in r['fail'] + r['inconclusive']:
            say('     - ' + x)
    list_hits(orphan, 'REPORT outside any case', '', True)
    for x in set_notes:
        say('SET: ' + x)
    counts = {k: sum(1 for r in out if r['verdict'] == k) for k in ('PASS', 'FAIL', 'INCONCLUSIVE')}
    say('== kcheck scan %s: %d case(s), %d PASS, %d FAIL, %d INCONCLUSIVE' % (
        VERDICT_NAME[worst], len(out), counts['PASS'], counts['FAIL'], counts['INCONCLUSIVE']))
    if a.json:
        with open(a.json, 'w', encoding='utf-8') as f:
            json.dump({'verdict': VERDICT_NAME[worst], 'cases': out, 'set_notes': set_notes,
                       'orphan_reports': orphan}, f, indent=1)
    return worst


# ---------------------------------------------------------------------------------------------------------------
def main(argv=None):
    ap = argparse.ArgumentParser(prog='kcheck.py', description=__doc__.split('\n\n')[0],
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest='cmd', required=True)

    p = sub.add_parser('boot-check', help='per-boot preconditions')
    p.add_argument('--serial-console', default='ttyAMA2')
    p.add_argument('--min-log-buf', type=parse_size, default=16 << 20)
    p.add_argument('--panic-on-warn', choices=('0', '1', 'any'), default='0')
    p.add_argument('--allow-taint', default='OE', help='taint letters allowed at boot (default OE: out-of-tree, unsigned)')
    p.add_argument('--known', help='file of known reports ("<boot|any> <category> <regex>")')
    p.add_argument('--expect-identity', help='identity file the set must match (kcheck.py identity --save)')
    p.add_argument('--fw', action='append', default=[], help='firmware files to hash (glob, relative to /lib/firmware)')
    p.set_defaults(fn=cmd_boot_check)

    p = sub.add_parser('selftest', help='prove the checker sees reports on this boot')
    p.add_argument('--real', choices=('auto', 'yes', 'no'), default='auto', help='lkdtm WARNING (+ KASAN read-after-free)')
    p.set_defaults(fn=cmd_selftest)

    for name, fn in (('start', cmd_start), ('end', cmd_end), ('run', cmd_run)):
        p = sub.add_parser(name, help='%s one test case' % name)
        p.add_argument('case')
        p.add_argument('--fw', action='append', default=[])
        p.add_argument('--expect-identity')
        p.add_argument('--force', action='store_true', help='start without a passing boot-check/self-test (never PASSes)')
        p.add_argument('--settle', type=int, default=5, help='seconds to wait for late reports before end (default 5)')
        if name == 'run':
            p.add_argument('command', nargs=argparse.REMAINDER)
        p.set_defaults(fn=fn)

    p = sub.add_parser('identity', help='print or save the identity of the system under test')
    p.add_argument('--fw', action='append', default=[])
    p.add_argument('--save')
    p.set_defaults(fn=cmd_identity)

    p = sub.add_parser('scan', help='final verdicts from a serial capture')
    p.add_argument('serial', nargs='+')
    p.add_argument('--known')
    p.add_argument('--json')
    p.set_defaults(fn=cmd_scan)

    a = ap.parse_args(argv)
    if a.cmd == 'run':
        if a.command and a.command[0] == '--':
            a.command = a.command[1:]
        if not a.command:
            ap.error('run needs a command after --')
    if hasattr(a, 'allow_taint'):
        a.allow_taint = list(a.allow_taint)
    try:
        return a.fn(a)
    except RuntimeError as e:
        say('kcheck: ' + str(e))
        return REFUSED


if __name__ == '__main__':
    sys.exit(main())
