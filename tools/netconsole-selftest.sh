#!/bin/bash
# Prove the netconsole path to the log host using the RUNNING (Armbian) kernel's netconsole
# module and the same target string the test kernel will use. Changes nothing permanent:
# the module is unloaded again at the end.
#   sudo tools/netconsole-selftest.sh /home/<user>/sky1-build/netconsole.conf
set -euo pipefail
CONF=${1:?netconsole.conf}
[ "$(id -u)" -eq 0 ] || { echo "FAIL: run with sudo" >&2; exit 1; }
# The conf is a user's file and this runs as root: read the four addresses as data, never source it.
for v in REMOTE_IP REMOTE_MAC LOCAL_IP LOCAL_MAC; do
  x=$(sed -n "s/^[[:space:]]*$v=//p" "$CONF" | tail -1); x=${x#[\"\']}; x=${x%[\"\']}
  [[ "$x" =~ ^[0-9a-fA-F:.]+$ ]] || { echo "FAIL: $v in $CONF is empty or not an address" >&2; exit 1; }
  printf -v "$v" '%s' "$x"
done
if lsmod | grep >/dev/null '^netconsole '; then echo "FAIL: netconsole already loaded" >&2; exit 1; fi
TAG="sky1-netconsole-selftest-$(date +%s)"
modprobe netconsole netconsole="+6665@$LOCAL_IP/$LOCAL_MAC,6666@$REMOTE_IP/$REMOTE_MAC"
trap 'rmmod netconsole 2>/dev/null || true' EXIT
sleep 2
K=$(dmesg)
grep -q 'netconsole: network logging started' <<<"$K" || { echo "FAIL: netconsole did not start:" >&2; grep -i netcon <<<"$K" | tail -5 >&2; exit 1; }
# console_loglevel is often 4 on a normal boot, so send at KERN_ERR (3) to pass the console filter
echo "<3>$TAG" > /dev/kmsg
sleep 1
echo "  ok: netconsole started and sent tag $TAG"
echo "  check the log host for that tag"
