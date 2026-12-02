#!/usr/bin/env python3
"""Receive netconsole UDP packets and append them, timestamped, to a log file.

Usage: netconsole-listener.py [--bind ADDR] [--from IP[,IP...]] [port] [logfile]
Defaults: port 6666, ~/opi6-netconsole/netconsole.log

Recommended (what the board's netconsole.conf already names: REMOTE_IP is this machine, LOCAL_IP the board):

    netconsole-listener.py --bind <REMOTE_IP> --from <LOCAL_IP>

  --bind ADDR   listen on this local address only, not on every interface
  --from IPs    keep only packets whose source address is one of these (comma separated); others are
                counted and dropped

Without them it listens on all interfaces (0.0.0.0) and appends whatever anyone sends to the port, as it
always did: fine on a closed bench network, not on a shared one (any host can fill the disk or write
misleading lines into the log). UDP source addresses can be forged by a host on the same network, so the
filter keeps strangers and accidents out; it is not authentication.
"""
import argparse
import os
import socket
import time

ap = argparse.ArgumentParser(description="netconsole receiver")
ap.add_argument("--bind", default="0.0.0.0", metavar="ADDR")
ap.add_argument("--from", dest="sources", default="", metavar="IP[,IP...]")
ap.add_argument("port", nargs="?", type=int, default=6666)
ap.add_argument("logfile", nargs="?", default="~/opi6-netconsole/netconsole.log")
a = ap.parse_args()
allowed = {x.strip() for x in a.sources.split(",") if x.strip()}
for x in allowed:
    socket.inet_aton(x)  # a typo here would silently drop everything
path = os.path.expanduser(a.logfile)
os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
s.bind((a.bind, a.port))
dropped = 0
with open(path, "ab", buffering=0) as f:
    f.write(b"=== listener started %s on %s port %d%s\n" % (
        time.strftime("%F %T").encode(), a.bind.encode(), s.getsockname()[1],
        (" from " + ",".join(sorted(allowed))).encode() if allowed else b" (any source)"))
    while True:
        data, (src, _) = s.recvfrom(65535)
        if allowed and src not in allowed:
            dropped += 1
            if dropped in (1, 10, 100) or dropped % 1000 == 0:  # say so, without letting a flood fill the log
                f.write(b"%s === dropped %d packet(s) from other sources (last: %s)\n" % (
                    time.strftime("%T").encode(), dropped, src.encode()))
            continue
        f.write(time.strftime("%T ").encode() + data + (b"" if data.endswith(b"\n") else b"\n"))
