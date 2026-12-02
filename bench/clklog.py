#!/usr/bin/env python3
# 1 s clock / limiter logger (run as root): clklog.py <folder>. Installed and run on every boot by
# `bench/benchlog.sh install` as opi6-bench-clk, writing clk1s.csv and flags.log into the boot's bench folder.
# Caveat: with the schedutil governor, 1 s dips on a busy core are the governor following utilization, not the
# firmware; set the governor to performance for limiter tests.
# Every second: each CPU's delivered clock (cpuinfo_cur_freq, from the CPPC feedback counters), its busy %,
# scaling_max_freq (a cap set by Linux thermal or anyone else), the hottest thermal zone, the NVMe temperature,
# and every cooling device's state. Flags a second when a busy big core (cpu0-1, cpu10-11; also cpu6-9) delivers
# under 95% of its maximum while the hottest CPU zone is under 90 C, and when any scaling_max_freq or cooling state
# changes. Flags also go to the kernel log (bench-flag:), so they reach the serial capture.
import os, sys, time, glob

out = sys.argv[1]
os.makedirs(out, exist_ok=True)
N = os.cpu_count()
CPU = "/sys/devices/system/cpu/cpu%d/cpufreq/"
MAXF = [int(open(CPU % c + "cpuinfo_max_freq").read()) for c in range(N)]
BIG = [0, 1, 6, 7, 8, 9, 10, 11]
zones = [(open(z + "/type").read().strip(), z + "/temp") for z in sorted(glob.glob("/sys/class/thermal/thermal_zone*"))]
cools = sorted(glob.glob("/sys/class/thermal/cooling_device*"))
cool_t = {c: open(c + "/type").read().strip() for c in cools}
nvme = None
for h in glob.glob("/sys/class/hwmon/hwmon*"):
    try:
        if open(h + "/name").read().strip() == "nvme":
            nvme = h + "/temp1_input"
    except OSError:
        pass


def rd(p, d=-1):
    try:
        return int(open(p).read())
    except (OSError, ValueError):
        return d


def stat():
    r = {}
    for l in open("/proc/stat"):
        if l.startswith("cpu") and l[3].isdigit():
            f = l.split()
            v = list(map(int, f[1:]))
            idle = v[3] + v[4]
            r[int(f[0][3:])] = (sum(v), idle)
    return r


def kmsg(s):
    try:
        with open("/dev/kmsg", "w") as k:
            k.write("<3>bench-flag: " + s + "\n")
    except OSError:
        pass


csv = open(os.path.join(out, "clk1s.csv"), "a")
flags = open(os.path.join(out, "flags.log"), "a")
if csv.tell() == 0:
    csv.write("epoch," + ",".join("f%d" % c for c in range(N)) + "," + ",".join("busy%d" % c for c in range(N)) +
              "," + ",".join("cap%d" % c for c in range(N)) + ",zmax_c,zmax_name,nvme_c,cool\n")
prev = stat()
pcap = None
pcool = None
nflag = 0
it = 0
last_k = 0
while True:
    time.sleep(1)
    t = time.time()
    s = stat()
    busy = []
    for c in range(N):
        dt = s[c][0] - prev[c][0]
        di = s[c][1] - prev[c][1]
        busy.append(0 if dt <= 0 else round(100 * (dt - di) / dt))
    prev = s
    f = [rd(CPU % c + "cpuinfo_cur_freq") for c in range(N)]
    cap = [rd(CPU % c + "scaling_max_freq") for c in range(N)]
    zt = [(rd(p) / 1000, n) for n, p in zones]
    zmax = max(zt)
    nv = rd(nvme) / 1000 if nvme else -1
    cool = [rd(c + "/cur_state") for c in cools]
    csv.write("%d,%s,%s,%s,%.1f,%s,%.1f,%s\n" % (t, ",".join(map(str, f)), ",".join(map(str, busy)),
              ",".join(map(str, cap)), zmax[0], zmax[1], nv, "/".join(map(str, cool))))
    msgs = []
    low = [c for c in BIG if busy[c] >= 95 and f[c] > 0 and f[c] < 0.95 * MAXF[c]]
    if low and zmax[0] < 90:
        msgs.append("low clock under 90C: " + " ".join("cpu%d=%d/%d" % (c, f[c] // 1000, MAXF[c] // 1000) for c in low) +
                    " zmax=%.0fC(%s)" % zmax)
    if pcap is not None and cap != pcap:
        msgs.append("scaling_max_freq changed: " + " ".join("cpu%d %d->%d" % (c, pcap[c], cap[c]) for c in range(N) if cap[c] != pcap[c]))
    if pcool is not None and cool != pcool:
        msgs.append("cooling state changed: " + " ".join("%s %d->%d" % (cool_t[cools[i]], pcool[i], cool[i]) for i in range(len(cool)) if cool[i] != pcool[i]))
    pcap, pcool = cap, cool
    for m in msgs:
        nflag += 1
        flags.write("%s %s\n" % (time.strftime("%Y-%m-%dT%H:%M:%S", time.localtime(t)), m))
        if t - last_k >= 10:  # keep the kernel log rate low
            kmsg(m)
            last_k = t
    it += 1
    if it % 30 == 0:
        csv.flush(); flags.flush(); os.fsync(csv.fileno()); os.fsync(flags.fileno())
