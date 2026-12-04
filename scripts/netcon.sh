#!/bin/bash
# Runtime netconsole target: sends the kernel log over UDP to a log host. Installed by `install.sh stage` as
# /usr/local/sbin/sky1-netcon and run by sky1-netcon.service after network-online, only when
# /etc/sky1-netconsole.conf exists (the four addresses install.sh checked: REMOTE_IP, REMOTE_MAC, LOCAL_IP, LOCAL_MAC).
#
# Why not netconsole= on the kernel command line: on these kernels it starts at about 1 s, before the r8169 NIC
# exists, and gives up ("<mac> doesn't exist, aborting"). A configfs target made once the network is up works.
# Only messages at the console log level or above go out (levels 0-3 by default): panics, Oopses, bench-t lines.
# Receive on the log host with tools/netconsole-listener.py (UDP port 6666).
set -u
CONF=${SKY1_NETCONSOLE_CONF:-/etc/sky1-netconsole.conf}
CFG=${SKY1_CONFIGFS:-/sys/kernel/config}
NET=${SKY1_SYSNET:-/sys/class/net}
say() { echo "sky1-netcon: $*"; }

[ -f "$CONF" ] || { say "no $CONF; nothing to do"; exit 0; }
get() {  # read as KEY=value data, never sourced; only addresses pass
  local v; v=$(sed -n "s/^[[:space:]]*\(export[[:space:]][[:space:]]*\)\{0,1\}$1=//p" "$CONF" | tail -1)
  v=${v%$'\r'}; v=${v#[\"\']}; v=${v%[\"\']}
  case "$1" in
    *_IP)  [[ "$v" =~ ^[0-9a-fA-F:.]+$ ]] || { say "$1 in $CONF is not an IP address" >&2; exit 1; } ;;
    *_MAC) [[ "$v" =~ ^([0-9a-fA-F]{2}:){5}[0-9a-fA-F]{2}$ ]] || { say "$1 in $CONF is not a MAC address" >&2; exit 1; } ;;
  esac
  printf '%s' "$v"
}
REMOTE_IP=$(get REMOTE_IP) || exit 1; REMOTE_MAC=$(get REMOTE_MAC) || exit 1
LOCAL_IP=$(get LOCAL_IP) || exit 1; LOCAL_MAC=$(get LOCAL_MAC) || exit 1

mountpoint -q "$CFG" 2>/dev/null || mount -t configfs none "$CFG" 2>/dev/null
modprobe netconsole 2>/dev/null || true      # built in on the sky1 kernels; a module elsewhere
[ -d "$CFG/netconsole" ] || { say "no $CFG/netconsole (kernel without CONFIG_NETCONSOLE_DYNAMIC)"; exit 1; }

# An enabled target already (the initramfs logger's, or an earlier run) is enough.
enabled_target() {
  local t; for t in "$CFG"/netconsole/*/; do
    [ "$(cat "${t}enabled" 2>/dev/null)" = 1 ] && { say "target ${t%/} already enabled${1:-}"; return 0; }
  done; return 1
}
enabled_target && exit 0

dev=
for n in "$NET"/*; do [ "$(cat "$n/address" 2>/dev/null)" = "${LOCAL_MAC,,}" ] && dev=${n##*/}; done
[ -n "$dev" ] || { say "no interface with LOCAL_MAC $LOCAL_MAC"; exit 1; }
k=0; while [ "$(cat "$NET/$dev/carrier" 2>/dev/null)" != 1 ] && [ $k -lt 30 ]; do sleep 1; k=$((k+1)); done

C=$CFG/netconsole/loghost
mkdir -p "$C" || exit 1
echo "$dev" > "$C/dev_name" && echo "$LOCAL_IP" > "$C/local_ip" && echo 6665 > "$C/local_port" &&
  echo "$REMOTE_IP" > "$C/remote_ip" && echo 6666 > "$C/remote_port" && echo "$REMOTE_MAC" > "$C/remote_mac" &&
  echo 1 > "$C/enabled" || {
    # Another unit or logger enabled a target while this ran (a configfs target refuses writes once enabled):
    # on 2026-12-04 a second netconsole unit started in the same second and enabled 'loghost' first.
    enabled_target " (enabled by another writer while this ran)" && exit 0
    say "could not enable the target on $dev"; exit 1; }
say "kernel log to the log host on $dev"
