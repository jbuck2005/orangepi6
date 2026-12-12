#!/bin/bash
# Board test: what the wired network does right after a deep-suspend resume. Runs N `rtcwake -m mem` cycles and,
# after each resume, prints one line per second for --watch seconds: carrier, networkd's state for the interface,
# whether it has its IPv4 address and default route, the kernel's ARP state for the gateway, a 1 s ping to the
# gateway, and the receive/transmit packet counters (so a dead receive path shows as rx +0 while tx climbs).
# With tcpdump installed it also captures ARP, ICMP, ICMPv6 and DHCP on the interface over the whole run and
# counts, per cycle, the ARP requests sent to the gateway and the replies that came back. At the end of each
# cycle it prints networkd's journal and the r8169 kernel lines since the suspend.
#
# Why: once per kernel, after the FIRST resume of the v2026.12.07 release test, the board was off the network for
# about 2 minutes with carrier up (networkd "Failed to configure NDisc route", gateway ARP unanswered), then came
# back by itself; the second resume was fine. Kernel logs alone can't say which layer it was. This tells them apart:
#   rx stays +0 while tx climbs           -> the NIC's receive path after resume (r8169 / PHY / PCIe)
#   ARP replies in the capture, ping fails -> the kernel neighbour/route side on the board
#   no ARP replies, rx still climbs       -> the gateway or the switch (port coming back slowly)
#   networkd state "failed" or no address -> networkd (carrier-loss handling, NDisc route error)
# The first resume soon after boot is the case seen, so run it within about 2 minutes of boot (it prints uptime).
#
#   sudo tools/net-resume-watch.sh [--cycles N] [--sleep S] [--watch S] [--gap S] [--iface IF] [--log FILE]
#     --cycles  deep-suspend cycles (default 2)       --sleep  seconds asleep per cycle (default 30)
#     --watch   seconds watched after resume (180)    --gap    extra idle seconds between cycles (30)
#     --iface   interface (default: the one with the default route)
#     --log     also append everything to FILE (default /var/log/net-resume-watch-<time>.log); pcap beside it
# Output is printed live line by line and copied to the log with tee. Needs root (rtcwake, tcpdump).
set -uo pipefail
CYCLES=2 SLEEP=30 WATCH=180 GAP=30 IFACE='' LOG=''
while [ $# -gt 0 ]; do
  case "$1" in
    --cycles) CYCLES=$2; shift 2 ;; --sleep) SLEEP=$2; shift 2 ;; --watch) WATCH=$2; shift 2 ;;
    --gap) GAP=$2; shift 2 ;; --iface) IFACE=$2; shift 2 ;; --log) LOG=$2; shift 2 ;;
    -h|--help) sed -n '2,/^set -uo/p' "$0" | sed '$d; s/^# \{0,1\}//'; exit 0 ;;
    *) echo "net-resume-watch: unknown option $1" >&2; exit 2 ;;
  esac
done
for v in CYCLES SLEEP WATCH GAP; do [[ ${!v} =~ ^[0-9]+$ ]] || { echo "net-resume-watch: --${v,,} needs a number" >&2; exit 2; }; done
[ "$(id -u)" = 0 ] || { echo "net-resume-watch: run as root" >&2; exit 1; }
command -v rtcwake >/dev/null || { echo "net-resume-watch: rtcwake missing (util-linux)" >&2; exit 1; }

STAMP=$(date +%Y%m%d-%H%M%S)
LOG=${LOG:-/var/log/net-resume-watch-$STAMP.log}
PCAP=${LOG%.log}.pcap
exec > >(tee -a "$LOG") 2>&1

gw4() { ip -4 route show default 2>/dev/null | awk '{for(i=1;i<NF;i++) if($i=="via"){print $(i+1); exit}}'; }
[ -n "$IFACE" ] || IFACE=$(ip -4 route show default 2>/dev/null | awk '{for(i=1;i<NF;i++) if($i=="dev"){print $(i+1); exit}}')
[ -n "$IFACE" ] && [ -d "/sys/class/net/$IFACE" ] || { echo "net-resume-watch: no interface (give --iface)"; exit 1; }
GW=$(gw4)
[ -n "$GW" ] || { echo "net-resume-watch: no IPv4 default route on $IFACE; start with the network up"; exit 1; }
N=/sys/class/net/$IFACE
cnt() { cat "$N/statistics/$1" 2>/dev/null || echo 0; }
nd_state() {  # networkd's SETUP column for the interface, or '-' without networkd
  command -v networkctl >/dev/null || { echo -; return; }
  networkctl list --no-legend --no-pager 2>/dev/null | awk -v i="$IFACE" '$2==i{print $5; f=1} END{if(!f) print "-"}'
}
addr4() { ip -4 -o addr show dev "$IFACE" 2>/dev/null | awk '{print $4; exit}'; }
neigh() { ip neigh show "$GW" dev "$IFACE" 2>/dev/null | awk '{print $NF; exit}'; }

echo "== net-resume-watch $STAMP kernel $(uname -r) uptime $(cut -d' ' -f1 /proc/uptime)s iface $IFACE"
echo "   log $LOG"
command -v ethtool >/dev/null && { ethtool "$IFACE" 2>/dev/null | grep -E 'Speed|Duplex|Auto-negotiation|Link detected';
  ethtool --show-eee "$IFACE" 2>/dev/null | grep -E 'EEE status|Advertised EEE|Link partner'; }
command -v networkctl >/dev/null && networkctl status "$IFACE" --no-pager 2>/dev/null | grep -E 'State|Network File|Address|Gateway' | head -8

TCPD=
if command -v tcpdump >/dev/null; then
  tcpdump -i "$IFACE" -n -s 128 -U -w "$PCAP" 'arp or icmp or icmp6 or port 67 or port 68' >/dev/null 2>&1 &
  TCPD=$!; echo "   capturing ARP/ICMP/ICMPv6/DHCP to $PCAP (tcpdump pid $TCPD)"
else
  echo "   tcpdump not installed: no capture (apt install tcpdump for ARP request/reply counts)"
fi
trap '[ -n "$TCPD" ] && kill "$TCPD" 2>/dev/null' EXIT

arp_counts() {  # $1 $2 = epoch window; ARP who-has GW sent by us, ARP replies from GW
  [ -n "$TCPD" ] && [ -s "$PCAP" ] || { echo "no capture"; return; }
  tcpdump -n -tt -r "$PCAP" arp 2>/dev/null | awk -v a="$1" -v b="$2" -v g="$GW" '
    $1>=a && $1<=b { if ($0 ~ ("Request who-has " g " ")) q++; if ($0 ~ ("Reply " g " is-at")) r++ }
    END { printf "ARP requests for the gateway %d, replies from it %d\n", q, r }'
}

for c in $(seq 1 "$CYCLES"); do
  echo "== cycle $c suspend $(date +%T) uptime $(cut -d' ' -f1 /proc/uptime)s state $(nd_state) addr $(addr4) gw-arp $(neigh)"
  since=$(date '+%F %T')
  rtcwake -m mem -s "$SLEEP" >/dev/null 2>&1; rc=$?
  t1=$(date +%s)
  echo "== cycle $c back rc=$rc $(date +%T)"
  rx0=$(cnt rx_packets) tx0=$(cnt tx_packets) first_ok='' last_bad=''
  echo "   t  carrier networkd     ipv4               route arp-gw     ping     rx+   tx+   rx_dropped"
  for s in $(seq 1 "$WATCH"); do
    p=$(ping -n -c1 -W1 -I "$IFACE" "$GW" 2>/dev/null | sed -n 's/.*time=\([0-9.]*\) ms.*/\1ms/p')
    [ -n "$p" ] && { [ -n "$first_ok" ] || first_ok=$s; } || { p=FAIL; last_bad=$s; }
    rx=$(cnt rx_packets) tx=$(cnt tx_packets)
    r=$( [ -n "$(gw4)" ] && echo yes || echo no )
    printf '%4d  %-7s %-12s %-18s %-5s %-10s %-8s %-5s %-5s %s\n' "$s" "$(cat "$N/carrier" 2>/dev/null || echo -)" \
      "$(nd_state)" "$(addr4)" "$r" "$(neigh)" "$p" $((rx-rx0)) $((tx-tx0)) "$(cnt rx_dropped)"
    rx0=$rx tx0=$tx
    [ "$p" = FAIL ] || sleep 1   # a failed ping already took its 1 s timeout
  done
  echo "-- cycle $c summary: first good ping ${first_ok:+at }${first_ok:-never}${first_ok:+ s}, last failed ping ${last_bad:+at }${last_bad:-none}${last_bad:+ s} after resume"
  echo "-- cycle $c $(arp_counts "$t1" "$(date +%s)")"
  echo "-- cycle $c networkd journal since suspend:"
  journalctl -u systemd-networkd --since "$since" --no-pager -o short-precise 2>/dev/null | tail -40
  echo "-- cycle $c kernel lines for the NIC since suspend:"
  journalctl -k --since "$since" --no-pager -o short-precise 2>/dev/null | grep -E "r8169|$IFACE|NETDEV WATCHDOG" | tail -20
  [ "$c" -lt "$CYCLES" ] && { echo "   idle ${GAP}s before the next cycle"; sleep "$GAP"; }
done
echo "== done $(date +%T); log $LOG${TCPD:+, capture $PCAP}"
