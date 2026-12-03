#!/bin/bash
# Cost of the kernel hardening options (kernel.conf HARDEN_Y/HARDEN_N, docs/HARDENING.md): the same benchmark set,
# several times per boot, on a kernel without and a kernel with them, then a comparison with the spread of each.
# Runs ON THE BOARD, as the normal user (sudo is used for dmesg and drop_caches). Follows bench/TEST-PROCESS.md:
# pre-flight first, one folder per session that is never reused, one log per run, loggers running.
#
#   bench/harden-ab.sh setup                      one time: tools check, kernel source for the build test
#   EXPECT_KERNEL=7.3.7-sky1 EXPECT_CAPS="..." FAN=on \
#     bench/harden-ab.sh run <label> [runs]       one session on the running kernel (default 5 runs + 1 warm-up)
#   bench/harden-ab.sh compare <A-glob> <B-glob>  e.g. compare 'base-*' 'hard-*': mean, spread and change per test
#
# Labels: base-<boot> for the kernel without hardening, hard-<boot> for the hardened one (base-b1, base-b2, hard-b1,
# hard-b2). Each session records the kernel's hardening state, and `compare` refuses a "base" session that has the
# options on or a "hard" session that has them off, so a mix-up cannot pass as a result.
# diag-<name>: a diagnostic variant (e.g. the hardened kernel with init_on_alloc=0), recorded without the checks:
#   compare 'base-*' 'diag-noinit*'.
#
# Tests (each run does all of them, in this order; the warm-up run is kept in its log but left out of the numbers):
#   kbuild     seconds to build a kernel (tinyconfig vmlinux, make -j6) from a fixed source tree  lower is better
#   hb-proc    hackbench, processes over sockets (scheduler + slab + usercopy)                   lower is better
#   hb-pipe    hackbench, processes over pipes                                                   lower is better
#   hb-thr     hackbench, threads over sockets                                                   lower is better
#   fault      stress-ng --fault: page faults (page allocator + init_on_alloc zeroing), ops/s    higher is better
#   fork       stress-ng --fork: process creation and exit, ops/s                                higher is better
#   sock       stress-ng --sock: TCP over loopback (skb allocation + usercopy), ops/s            higher is better
#   mem-rd     stress-ng --memrate read64, MB/s (memory bandwidth, should not move at all)        higher is better
#   mem-wr     stress-ng --memrate write64, MB/s                                                 higher is better
#   gpu        glmark2-es2-drm off-screen score (GPU sanity and throughput; skipped if missing)  higher is better
#   npu        npu-run bench, runs per second (NPU sanity and throughput; needs NPU_MODEL)      higher is better
# Any GPU or NPU failure, and any new kernel error or warning during the session, is reported as a FAIL.
#
# Environment:
#   BENCH_LOG_BASE   log root (default /var/log/opi6-bench); sessions go to $BENCH_LOG_BASE/harden-ab/<label>-<time>/
#   HARDEN_SRC       kernel source tree for kbuild (default ~/bench/harden-src/linux, made by `setup`)
#   NPU_MODEL        a .cix graph for `npu-run bench` (docs/npu.md: mobilenet_v2.cix); unset = NPU test skipped
#   KBUILD_TARGET    make target of the build test (default vmlinux), KBUILD_CONFIG its config (default tinyconfig)
#   SECS             seconds per stress-ng test (default 20)
#   TESTS            only these tests, e.g. TESTS=npu for NPU-only sessions (default: all); NPU_ITERS (default 500)
#   GLMARK_DEVICE    DRM card for glmark2, e.g. /dev/dri/card5 (default: the one driving the HDMI monitor, found in /sys/class/drm)
set -uo pipefail
HERE=$(cd "$(dirname "$0")" && pwd); REPO=$(cd "$HERE/.." && pwd)
BASE=${BENCH_LOG_BASE:-/var/log/opi6-bench}/harden-ab
HARDEN_SRC=${HARDEN_SRC:-$HOME/bench/harden-src/linux}
KBUILD_TARGET=${KBUILD_TARGET:-vmlinux}; KBUILD_CONFIG=${KBUILD_CONFIG:-tinyconfig}; SECS=${SECS:-20}
die() { echo "harden-ab: $*" >&2; exit 1; }
now() { date +%s.%N; }
# marks on the serial capture, at info level (<6>): written plainly they are warnings and counted as kernel errors
klog() { echo "<6>harden-ab: $*" | sudo -n tee /dev/kmsg >/dev/null 2>&1 || true; }
# kernel errors and warnings, without this script's own marks (older sessions wrote them at warning level)
# and without the bench loggers' lines (bench-t: temperatures, bench-flag: clock and heat notes, bench/benchlog.sh)
kerr() { sudo -n dmesg --level=err,crit,alert,emerg,warn 2>/dev/null | grep -vE 'harden-ab: |bench-(t|flag): ' || true; }
# the log root, owned by the user who runs the sessions (sudo -n mkdir/chown, or say what to run)
need_base() {
  [ -d "$BASE" ] && [ -w "$BASE" ] && return 0
  if sudo -n mkdir -p "$BASE" 2>/dev/null && sudo -n chown "$(id -un):$(id -gn)" "$BASE" 2>/dev/null; then
    echo "created $BASE (owner $(id -un))"; return 0
  fi
  die "$BASE is missing or not writable. Run once:
  sudo mkdir -p $BASE && sudo chown $(id -un):$(id -gn) $BASE"
}

# Hardening state of the running kernel, one key=value per line (also used by `compare` to check the labels).
state() {
  local cfg o v
  cfg=/boot/config-$(uname -r)
  # shellcheck disable=SC1090  # the hardening lists from kernel.conf
  . <(sed -n '/^# Kernel hardening/,/^HARDEN_KEEP_N=/p' "$REPO/kernel.conf")
  echo "kernel=$(uname -r)"; echo "version=$(cat /proc/version)"; echo "cmdline=$(cat /proc/cmdline)"
  if [ -r /proc/config.gz ]; then cfg=/proc/config.gz; fi
  [ -r "$cfg" ] || { echo "config=unreadable"; return; }
  for o in $HARDEN_Y $HARDEN_N $HARDEN_KEEP_Y $HARDEN_KEEP_N; do
    v=$(zgrep -E "^(# )?CONFIG_${o}[= ]" "$cfg" 2>/dev/null | head -1)
    case $v in "CONFIG_$o="*) v=${v#*=} ;; *) v=n ;; esac
    echo "cfg_$o=$v"
  done
  echo "ptrace_scope=$(cat /proc/sys/kernel/yama/ptrace_scope 2>/dev/null || echo none)"
  echo "legacy_tiocsti=$(cat /proc/sys/dev/tty/legacy_tiocsti 2>/dev/null || echo none)"
  # the parameter file is root-only (0400): read as the user it looked missing ("none") on a shuffling kernel
  echo "shuffle=$(cat /sys/module/page_alloc/parameters/shuffle 2>/dev/null || sudo -n cat /sys/module/page_alloc/parameters/shuffle 2>/dev/null || echo none)"
  echo "cmdline_shuffle=$(tr ' ' '\n' < /proc/cmdline | grep -m1 '^page_alloc.shuffle=' || echo none)"
  echo "mem_auto_init=$(sudo -n dmesg 2>/dev/null | sed -n 's/.*mem auto-init: //p' | head -1)"
  echo "governors=$(cat /sys/devices/system/cpu/cpufreq/policy*/scaling_governor 2>/dev/null | sort | uniq -c | xargs)"
}

# find_tarball: the first kernel.org tarball (linux-<KV>.tar.xz, as 02-fetch-patch.sh keeps it) in the build folders,
# looked up as scripts/preflight-build.sh does, for track 7 then 6.18: WORK7 / WORK618, $WORK, $WORK-<track>,
# ~/sky1-build-<track>, ~/sky1-build. --list prints the paths it tries.
find_tarball() {
  local t kv v d f
  for t in 7 6.18; do
    kv=$(KERNEL_TRACK=$t bash -c '. "$1/kernel.conf" && echo "$KV"' _ "$REPO") || continue
    v=WORK${t//./}
    for d in ${!v:+"${!v}"} ${WORK:+"$WORK" "$WORK-$t"} "$HOME/sky1-build-$t" "$HOME/sky1-build"; do
      f=$d/linux-$kv.tar.xz
      if [ "${1:-}" = --list ]; then printf '%s ' "$f"; elif [ -f "$f" ]; then echo "$f"; return 0; fi
    done
  done
  return 1
}

setup() {
  local miss="" t
  local pkgs=""
  for t in stress-ng:stress-ng hackbench:rt-tests make:build-essential gcc:build-essential flex:flex bison:bison bc:bc \
           python3:python3 zgrep:gzip; do
    command -v "${t%%:*}" >/dev/null || { miss+=" ${t%%:*}"; [[ " $pkgs " == *" ${t#*:} "* ]] || pkgs+=" ${t#*:}"; }
  done
  [ -z "$miss" ] || die "missing:$miss. Install with:
  sudo apt install$pkgs libelf-dev libssl-dev"
  command -v glmark2-es2-drm >/dev/null || echo "note: no glmark2-es2-drm, the GPU test will be skipped (sudo apt install glmark2-es2-drm)"
  command -v npu-run >/dev/null || echo "note: no npu-run, the NPU test will be skipped (scripts/setup.sh npu)"
  if [ ! -f "$HARDEN_SRC/Makefile" ]; then
    local tb top
    tb=$(find_tarball) || die "no kernel.org tarball found (looked for $(find_tarball --list)); any kernel tarball will do: HARDEN_SRC=<unpacked tree>"
    top=$(dirname "$HARDEN_SRC"); echo "build test tree from $tb"
    if ! { mkdir -p "$top" && rm -rf "$top/.unpack" && mkdir "$top/.unpack" && tar -xf "$tb" -C "$top/.unpack" \
           && mv "$top/.unpack"/linux-* "$HARDEN_SRC" && rmdir "$top/.unpack"; }; then die "could not unpack $tb"; fi
  fi
  need_base
  echo "setup OK: build test tree $HARDEN_SRC ($(make -s -C "$HARDEN_SRC" kernelversion)), target $KBUILD_TARGET of $KBUILD_CONFIG"
}

# stress-ng bogo ops/s (real time) of one stressor
sng() {  # $1 = stressor, $2 = instances
  stress-ng --"$1" "$2" --timeout "${SECS}s" --metrics 2>&1 | tee -a "$RUNLOG" \
    | awk -v s="$1" '$4 == s && $5 ~ /^[0-9]+$/ { print $9; exit }'
}
hb() {  # hackbench options; prints seconds
  hackbench "$@" 2>&1 | tee -a "$RUNLOG" | sed -n 's/^Time: *//p' | tail -1
}

one_run() {  # $1 = run number, $2 = results file
  local n=$1 out=$2 t0 v m
  RUNLOG=$DIR/run-$n.log; : > "$RUNLOG"
  rec() { echo "$n $1 ${2:-NA}" >> "$out"; echo "  run $n  $(printf '%-8s' "$1") ${2:-FAILED}"; }
  want() { [ -z "${TESTS:-}" ] || [[ " $TESTS " == *" $1 "* ]]; }   # TESTS="npu gpu": only those tests
  klog "run $n start"; echo "== run $n $(date +%T)  temps $(temps)" | tee -a "$RUNLOG"
  if want kbuild; then
  # kbuild: the same tree, config and target every time; caches dropped so each run reads the source alike
  ( cd "$HARDEN_SRC" && make -s mrproper && make -s "$KBUILD_CONFIG" ) >> "$RUNLOG" 2>&1
  sync; echo 3 | sudo -n tee /proc/sys/vm/drop_caches >/dev/null 2>&1
  t0=$(now)
  if make -s -C "$HARDEN_SRC" -j6 "$KBUILD_TARGET" >> "$RUNLOG" 2>&1; then rec kbuild "$(echo "$(now) - $t0" | bc)"; else rec kbuild; fi
  fi
  ! want hb-proc || rec hb-proc "$(hb -s 512 -l 2000 -g 10 -f 20 -P)"
  ! want hb-pipe || rec hb-pipe "$(hb -s 512 -l 2000 -g 10 -f 20 -P -p)"
  ! want hb-thr  || rec hb-thr  "$(hb -s 512 -l 2000 -g 10 -f 20 -T)"
  ! want fault || rec fault "$(sng fault 6)"
  ! want fork  || rec fork  "$(sng fork 6)"
  ! want sock  || rec sock  "$(sng sock 4)"
  if want mem-rd || want mem-wr; then
  m=$(stress-ng --memrate 4 --memrate-bytes 256M --timeout "${SECS}s" --metrics 2>&1 | tee -a "$RUNLOG")
  rec mem-rd "$(sed -nE 's/.*memrate +([0-9.]+) read64.*/\1/p' <<<"$m" | head -1)"
  rec mem-wr "$(sed -nE 's/.*memrate +([0-9.]+) write64.*/\1/p' <<<"$m" | head -1)"
  fi
  if want gpu && command -v glmark2-es2-drm >/dev/null; then
    v=$(timeout 300 glmark2-es2-drm --off-screen ${GPU_CARD:+--winsys-options "drm-device=$GPU_CARD"} -b build:duration=5 -b texture:duration=5 -b shading:duration=5 2>&1 \
      | tee -a "$RUNLOG" | sed -nE 's/.*glmark2 Score: *([0-9]+).*/\1/p')
    rec gpu "$v"
  fi
  if want npu && [ -n "${NPU_MODEL:-}" ]; then
    v=$(timeout 300 npu-run bench "$NPU_MODEL" "${NPU_ITERS:-500}" 2>&1 | tee -a "$RUNLOG" | sed -nE 's/.*\(([0-9.]+) per second\).*/\1/p')
    rec npu "$v"
  fi
  klog "run $n end"
}

# The DRM card glmark2-es2-drm must open: on 7.3 the display is not card0 (7.3.7-sky1: card5), and glmark2 fails on a
# card without a display. GLMARK_DEVICE (or GPU_CARD)=/dev/dri/cardN overrides; otherwise the card with a connected HDMI connector, then
# any connected connector, then any card with connectors.
gpu_card() {
  local c
  [ -n "${GLMARK_DEVICE:-${GPU_CARD:-}}" ] && { echo "${GLMARK_DEVICE:-$GPU_CARD}"; return; }
  for pat in '*-HDMI-A-*' '*-*'; do
    for c in /sys/class/drm/card[0-9]*-$pat/status; do
      [ -r "$c" ] && [ "$(cat "$c")" = connected ] && { c=${c#/sys/class/drm/}; echo "/dev/dri/${c%%-*}"; return; }
    done
  done
  for c in /sys/class/drm/card[0-9]*-*/status; do [ -r "$c" ] && { c=${c#/sys/class/drm/}; echo "/dev/dri/${c%%-*}"; return; }; done
}

# check_state <label> <state file>: a hard session needs every hardening option active, a base session none of them.
check_state() {
  local label=$1 f=$2 o bad=0 v
  state > "$f"
  # shellcheck disable=SC1090
  . <(sed -n '/^# Kernel hardening/,/^HARDEN_KEEP_N=/p' "$REPO/kernel.conf")
  get() { sed -n "s/^$1=//p" "$f" | head -1; }
  if [[ $label == diag-* ]]; then
    # a diagnostic variant (e.g. a hardened kernel booted with init_on_alloc=0): recorded, not checked
    echo "diag session: state recorded without the base/hard checks: $(grep -E '^(cmdline_shuffle|shuffle|mem_auto_init)=' "$f" | paste -sd' ')"
    v=$(tr ' ' '\n' < /proc/cmdline | grep -E '^(init_on_alloc|init_on_free|hardened_usercopy|page_alloc\.shuffle|slub_debug)=' | paste -sd' ')
    echo "  hardening switches on the command line: ${v:-none}"
  elif [[ $label == hard-* ]]; then
    for o in $HARDEN_Y; do [ "$(get "cfg_$o")" = y ] || { echo "REFUSED: CONFIG_$o is not =y on $(uname -r)"; bad=1; }; done
    for o in $HARDEN_N; do [ "$(get "cfg_$o")" = n ] || { echo "REFUSED: CONFIG_$o is on"; bad=1; }; done
    v=$(get shuffle); [ "$v" = Y ] || { echo "REFUSED: page shuffling is not active (page_alloc shuffle=$v, $(get cmdline_shuffle) on the command line)"; bad=1; }
    v=$(get ptrace_scope); [ "$v" = 1 ] || { echo "REFUSED: Yama ptrace_scope=$v, expected 1"; bad=1; }
    v=$(get legacy_tiocsti); [ "$v" = 0 ] || [ "$v" = none ] || { echo "REFUSED: dev.tty.legacy_tiocsti=$v, expected 0"; bad=1; }
    v=$(get mem_auto_init); [[ $v == *"heap alloc:on"* ]] || { echo "REFUSED: init_on_alloc is not on (mem auto-init: ${v:-unknown})"; bad=1; }
  else
    for o in $HARDEN_Y; do [ "$(get "cfg_$o")" = n ] || { echo "REFUSED: base session, but CONFIG_$o is on"; bad=1; }; done
  fi
  [ $bad = 0 ]
}

temps() {  # hottest thermal zone and the NVMe sensor, C
  local c s
  c=$(cat /sys/class/thermal/thermal_zone*/temp 2>/dev/null | sort -n | tail -1)
  s=$(for h in /sys/class/hwmon/hwmon*; do [ "$(cat "$h/name" 2>/dev/null)" = nvme ] && cat "$h"/temp1_input; done 2>/dev/null | head -1)
  echo "cpu ${c:+$((c / 1000))}C nvme ${s:+$((s / 1000))}C"
}

run() {
  local label=${1:?label, e.g. base-b1 or hard-b1} runs=${2:-5} i e0 e1
  [[ $label =~ ^(base|hard|diag)-[A-Za-z0-9_.-]+$ ]] || die "label must be base-<boot>, hard-<boot> or diag-<name>, not '$label'"
  [[ $runs =~ ^[1-9][0-9]*$ ]] || die "runs must be a number"
  [ -f "$HARDEN_SRC/Makefile" ] || die "no build test tree: run '$0 setup' first"
  DIR=$BASE/$label-$(date +%Y%m%d-%H%M%S)
  [ -e "$DIR" ] && die "$DIR exists"   # never reused (TEST-PROCESS.md rule 1)
  need_base
  # one session at a time (TEST-PROCESS.md rule 6): a second start, e.g. from an ssh retry, refuses here. The lock is
  # held until this script exits; its file holds the session that has it.
  exec 9>>"$BASE/.session.lock" || die "cannot open $BASE/.session.lock"
  flock -n 9 || die "another harden-ab session is running ($(cat "$BASE/.session.lock" 2>/dev/null | tail -1)); not starting a second one"
  printf 'pid %s, %s, started %s\n' "$$" "$label" "$(date -Is)" >> "$BASE/.session.lock"
  mkdir "$DIR" || die "cannot create $DIR"
  echo "== harden-ab $label: $runs runs + 1 warm-up into $DIR"
  OUT="$DIR/preflight.txt" "$HERE/preflight.sh" || die "pre-flight failed; fix it first (TEST-PROCESS.md rule 5). Report: $DIR/preflight.txt"
  check_state "$label" "$DIR/state.txt" || { mv "$DIR" "$DIR.refused"; die "not starting: the running kernel does not match the label (above); folder kept as $DIR.refused"; }
  GPU_CARD=$(gpu_card); echo "GPU test card: ${GPU_CARD:-none found (glmark2 default)}"
  echo "gpu_card=${GPU_CARD:-}" >> "$DIR/state.txt"; grep -E '^(kernel|cfg_|ptrace|legacy|shuffle|mem_auto)' "$DIR/state.txt" | paste -sd' ' | fold -w 160
  e0=$(kerr | wc -l)
  klog "session $label start ($runs runs)"
  one_run 0 "$DIR/warmup.txt"
  for ((i = 1; i <= runs; i++)); do one_run "$i" "$DIR/results.txt"; done
  kerr | tail -n +"$((e0 + 1))" > "$DIR/kernel-errors.txt"; e1=$((e0 + $(wc -l < "$DIR/kernel-errors.txt")))
  klog "session $label end"
  { echo "end=$(date -Is)"; echo "kernel_errors_new=$((e1 - e0))"; echo "temps_end=$(temps)"; } >> "$DIR/state.txt"
  grep -q ' NA$' "$DIR/results.txt" && echo "FAIL: a test failed in some run (NA in $DIR/results.txt; see run-<n>.log)"
  # a session alone cannot tell known messages from new ones: `compare` judges a hard session's lines against the
  # base sessions'. Here they are only counted and shown.
  if [ "$((e1 - e0))" = 0 ]; then echo "kernel log: no new errors or warnings"
  else echo "kernel log: $((e1 - e0)) new error/warning lines ($DIR/kernel-errors.txt; judged against base by compare):"
       sed -E 's/^\[ *[0-9.]+\] //' "$DIR/kernel-errors.txt" | sort | uniq -c | sort -rn | head -10; fi
  echo "== done: $DIR"
}

compare() {
  [ $# = 2 ] || die "usage: compare '<A-glob>' '<B-glob>'  (folder name patterns under $BASE)"
  python3 -I - "$BASE" "$1" "$2" <<'EOF'
import glob, math, os, re, statistics as st, sys
base, ga, gb = sys.argv[1:]
LOWER = {"kbuild", "hb-proc", "hb-pipe", "hb-thr"}          # seconds: lower is better
ORDER = ["kbuild", "hb-proc", "hb-pipe", "hb-thr", "fault", "fork", "sock", "mem-rd", "mem-wr", "gpu", "npu"]
kmsg = {}
def norm(line):
    # one message, without its time stamp and with numbers, addresses and pids made generic, so the same message on
    # another boot or run matches
    line = re.sub(r"^\[ *[0-9.]+\] ", "", line.rstrip("\n"))
    return re.sub(r"0x[0-9a-fA-F]+|\b[0-9a-fA-F]{8,}\b|\d+", "N", line)
def kernel_lines(d):
    f = os.path.join(d, "kernel-errors.txt")
    if not os.path.exists(f): return []
    skip = ("harden-ab: ", "bench-t: ", "bench-flag: ")   # this script's marks and the bench loggers' lines
    return [l.rstrip("\n") for l in open(f) if l.strip() and not any(k in l for k in skip)]
def load(pattern):
    # sessions moved to invalid/ (or below it) are never compared
    dirs = sorted(d for d in glob.glob(os.path.join(base, pattern))
                  if os.path.isdir(d) and "invalid" not in os.path.relpath(d, base).split(os.sep)
                  and not d.endswith(".refused"))
    if not dirs: sys.exit(f"no sessions match {pattern} in {base}")
    data, kernels, bad = {}, set(), []
    for d in dirs:
        stt = dict(l.rstrip("\n").split("=", 1) for l in open(os.path.join(d, "state.txt")) if "=" in l)
        kernels.add(stt.get("kernel", "?"))
        on = stt.get("cfg_SLAB_FREELIST_HARDENED") == "y" and stt.get("cfg_INIT_ON_ALLOC_DEFAULT_ON") == "y"
        want = os.path.basename(d).startswith("hard-")
        if os.path.basename(d).startswith("diag-"):   # a diagnostic variant: no label check, its command line shown
            sw = [w for w in stt.get("cmdline", "").split() if re.match(r"(init_on_alloc|init_on_free|hardened_usercopy|page_alloc\.shuffle|slub_debug)=", w)]
            print(f"note: {os.path.basename(d)} is a diag session (hardening {'built in' if on else 'not built in'}; switches: {' '.join(sw) or 'none'})")
        elif on != want: bad.append(f"{os.path.basename(d)}: label says {'hard' if want else 'base'}, kernel has hardening {'on' if on else 'off'}")
        kmsg[os.path.basename(d)] = kernel_lines(d)
        for line in open(os.path.join(d, "results.txt")):
            n, test, v = line.split()
            if v == "NA": bad.append(f"{os.path.basename(d)}: run {n} {test} failed"); continue
            data.setdefault(test, []).append(float(v))
    return dirs, data, kernels, bad
da, A, ka, badA = load(ga); db, B, kb, badB = load(gb)
print(f"A: {len(da)} sessions ({', '.join(map(os.path.basename, da))}), kernel {', '.join(sorted(ka))}")
print(f"B: {len(db)} sessions ({', '.join(map(os.path.basename, db))}), kernel {', '.join(sorted(kb))}")
# kernel errors and warnings: everything is listed; only a message in B that no A session had counts against B
seenA = {norm(l) for d in da for l in kmsg[os.path.basename(d)]}
newB = {}
print("\nkernel errors/warnings during the sessions (message: count per session; NEW = not in any A session):")
for d in da + db:
    name = os.path.basename(d); counts = {}
    for l in kmsg[name]: counts[norm(l)] = counts.get(norm(l), 0) + 1
    if not counts: print(f"  {name}: none"); continue
    for m, c in sorted(counts.items(), key=lambda x: -x[1]):
        new = d in db and m not in seenA
        if new: newB.setdefault(m, []).append(name)
        print(f"  {name}: {c:4}x {'NEW ' if new else ''}{m[:140]}")
for m, names in newB.items(): badB.append(f"kernel message only on B ({', '.join(names)}): {m[:140]}")
for b in badA + badB: print("FAIL", b)
print(f"\n{'test':8} {'A mean':>11} {'A cv%':>6} {'B mean':>11} {'B cv%':>6} {'n':>5} {'B vs A':>8} {'95% CI of change':>18}  verdict")
costs = []
for t in ORDER:
    if t not in A or t not in B: continue
    a, b = A[t], B[t]
    ma, mb = st.mean(a), st.mean(b)
    sa = st.stdev(a) if len(a) > 1 else 0.0; sb = st.stdev(b) if len(b) > 1 else 0.0
    # cost in % (positive = B slower), and its 95% interval (Welch, normal approximation)
    cost = (mb / ma - 1) * 100 if t in LOWER else (ma / mb - 1) * 100
    se = math.sqrt(sa**2 / len(a) + sb**2 / len(b)) / ma * 100 if ma else 0
    lo, hi = cost - 1.96 * se, cost + 1.96 * se
    noise = "within noise" if lo <= 0 <= hi else ("B slower" if lo > 0 else "B faster")
    costs.append(cost)
    print(f"{t:8} {ma:11.2f} {sa/ma*100 if ma else 0:6.1f} {mb:11.2f} {sb/mb*100 if mb else 0:6.1f} {len(a):>2}/{len(b):<2} {cost:+7.2f}% {lo:+8.2f} .. {hi:+6.2f}%  {noise}")
if costs:
    g = (math.exp(st.mean([math.log(1 + c / 100) for c in costs])) - 1) * 100
    print(f"\noverall cost (geometric mean of all tests): {g:+.2f}%   worst single test: {max(costs):+.2f}%")
    print("acceptance (docs/HARDENING.md): overall <= 3% and no single test above 5%:",
          "PASS" if g <= 3 and max(costs) <= 5 and not (badA or badB) else "FAIL")
EOF
}

case ${1:-} in
  setup) setup ;;
  run) shift; run "$@" ;;
  compare) shift; compare "$@" ;;
  state) state ;;
  *) sed -n '2,/^set -uo/p' "$0" | sed '$d; s/^# \{0,1\}//'; exit 2 ;;
esac
