#!/bin/bash
# Prove the netconsole path to the log host using the RUNNING kernel's netconsole and the same
# target string the test kernel will use. Changes nothing permanent.
# - netconsole as a module (Armbian's kernel): load it with that target, check that this load
#   started it, send a tag, unload it again at the end.
# - netconsole built in (the sky1 kernels): nothing to load. Check that an enabled target (configfs
#   or netconsole= on the command line) points at the conf's REMOTE_IP, then send a tag. Only the
#   tag on the log host proves the path.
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
SYSMOD=${SKY1_SYSMODULE:-/sys/module}; PROCMOD=${SKY1_PROC_MODULES:-/proc/modules}
CFG=${SKY1_CONFIGFS:-/sys/kernel/config}/netconsole; CMDLINE=${SKY1_CMDLINE:-/proc/cmdline}; KMSG=${SKY1_KMSG:-/dev/kmsg}
TAG="sky1-netconsole-selftest-$(date +%s)"
# console_loglevel is often 4 on a normal boot, so send at KERN_ERR (3) to pass the console filter
send_tag() { echo "<3>$TAG" > "$KMSG"; sleep 1; }

if grep '^netconsole ' "$PROCMOD" >/dev/null; then echo "FAIL: netconsole already loaded as a module" >&2; exit 1; fi

if [ -d "$SYSMOD/netconsole" ]; then
  # Built in: /sys/module/netconsole exists but /proc/modules does not list it. modprobe would do
  # nothing and dmesg only holds the boot's "network logging started", so neither proves anything.
  echo "  netconsole is built into this kernel: checking its enabled targets instead of loading it"
  targets=(); match=0
  for d in "$CFG"/*/; do
    [ -f "$d/enabled" ] && [ "$(cat "$d/enabled")" = 1 ] || continue
    r=$(cat "$d/remote_ip" 2>/dev/null || true)
    targets+=("configfs ${d%/}: ${r:-?}"); [ "$r" = "$REMOTE_IP" ] && match=1
  done
  for a in $(cat "$CMDLINE"); do
    case "$a" in netconsole=*) targets+=("command line: $a"); case "$a" in *"@$REMOTE_IP/"*) match=1 ;; esac ;; esac
  done
  if [ ${#targets[@]} = 0 ]; then
    echo "FAIL: built-in netconsole has no enabled target (no configfs target, no netconsole= on the command line)" >&2; exit 1
  fi
  printf '  target: %s\n' "${targets[@]}"
  [ "$match" = 1 ] || { echo "FAIL: no enabled target sends to REMOTE_IP $REMOTE_IP from $CONF" >&2; exit 1; }
  send_tag
  echo "  sent tag $TAG through the built-in netconsole"
  echo "  that alone proves nothing: check the log host for that tag"
  exit 0
fi

before=$(dmesg | grep -c 'netconsole: network logging started' || true)
modprobe netconsole netconsole="+6665@$LOCAL_IP/$LOCAL_MAC,6666@$REMOTE_IP/$REMOTE_MAC"
trap 'rmmod netconsole 2>/dev/null || true' EXIT
sleep 2
K=$(dmesg)
after=$(grep -c 'netconsole: network logging started' <<<"$K" || true)
# count, not match: an older "started" line in the buffer must not pass for this load
[ "$after" -gt "$before" ] || { echo "FAIL: netconsole did not start:" >&2; grep -i netcon <<<"$K" | tail -5 >&2; exit 1; }
send_tag
echo "  ok: netconsole started and sent tag $TAG"
echo "  check the log host for that tag"
