#!/bin/bash
# scripts/netcon.sh: the runtime netconsole target. Stand-in configfs and /sys/class/net in $T; no network, no root.
. "$(dirname "$0")/lib.sh"
N=$SRC_REPO/scripts/netcon.sh
setup() {
  rm -rf "$T/cfg" "$T/net"; mkdir -p "$T/cfg/netconsole" "$T/net/eth0" "$T/net/eth1"
  echo 02:00:00:00:00:09 > "$T/net/eth0/address"; echo 1 > "$T/net/eth0/carrier"
  echo 02:00:00:00:00:02 > "$T/net/eth1/address"; echo 1 > "$T/net/eth1/carrier"
  printf 'REMOTE_IP=192.0.2.10\nREMOTE_MAC=02:00:00:00:00:01\nLOCAL_IP=192.0.2.20\nLOCAL_MAC="02:00:00:00:00:02"\n' > "$T/nc.conf"
}
nc() { SKY1_NETCONSOLE_CONF=$1 SKY1_CONFIGFS=$T/cfg SKY1_SYSNET=$T/net PATH=$T/bin:$PATH bash "$N"; }
mkdir -p "$T/bin"; for c in mountpoint mount modprobe; do printf '#!/bin/sh\nexit 1\n' > "$T/bin/$c"; chmod +x "$T/bin/$c"; done

setup
expect_ok "no conf: nothing to do" nc "$T/none.conf"
[ ! -e "$T/cfg/netconsole/loghost" ] && pass "  and no target made" || fail "target made without a conf"
expect_ok "a valid conf makes the target" nc "$T/nc.conf"
C=$T/cfg/netconsole/loghost
[ "$(cat "$C/dev_name")" = eth1 ] && [ "$(cat "$C/local_ip")" = 192.0.2.20 ] && [ "$(cat "$C/remote_ip")" = 192.0.2.10 ] &&
  [ "$(cat "$C/remote_mac")" = 02:00:00:00:00:01 ] && [ "$(cat "$C/remote_port")" = 6666 ] && [ "$(cat "$C/local_port")" = 6665 ] &&
  [ "$(cat "$C/enabled")" = 1 ] && pass "  on the interface with LOCAL_MAC, with the conf's addresses" || fail "target: $(grep -r . "$C")"
echo garbage > "$C/dev_name"
expect_ok "an enabled target is left alone" nc "$T/nc.conf"
[ "$(cat "$C/dev_name")" = garbage ] && pass "  (not rewritten)" || fail "rewrote an enabled target"
# A racing writer enables the target between the first check and the writes; configfs then refuses the writes.
# Stand-in: a copy without the first check, an enabled target and a dev_name that cannot be written.
setup; RACE=$T/cfg/netconsole/loghost; mkdir -p "$RACE"; echo 1 > "$RACE/enabled"; : > "$RACE/dev_name"; chmod a-w "$RACE/dev_name"
sed 's|^enabled_target && exit 0$|:|' "$N" > "$T/netcon-race.sh"
if [ "$(id -u)" != 0 ]; then
  SKY1_NETCONSOLE_CONF=$T/nc.conf SKY1_CONFIGFS=$T/cfg SKY1_SYSNET=$T/net PATH=$T/bin:$PATH bash "$T/netcon-race.sh" > "$T/race.out" 2>&1
  rc=$?
  [ $rc -eq 0 ] && grep -q "enabled by another writer" "$T/race.out" && pass "a target another writer enabled mid-run counts as success" || fail "race: rc=$rc $(cat "$T/race.out")"
else pass "race case skipped as root (a read-only stand-in file is writable)"; fi
chmod u+w "$RACE/dev_name"
setup; sed -i 's/^REMOTE_IP=.*/REMOTE_IP=$(touch pwned)/' "$T/nc.conf"
expect_fail "a value that is not an address is refused" "not an IP address" nc "$T/nc.conf"
[ ! -e pwned ] && [ ! -e "$T/cfg/netconsole/loghost" ] && pass "  never executed, no target" || fail "conf executed or target made"
setup; sed -i 's/^LOCAL_MAC=.*/LOCAL_MAC=02:00:00:00:00:77/' "$T/nc.conf"
expect_fail "no interface with LOCAL_MAC" "no interface" nc "$T/nc.conf"
grep -q 'ConditionPathExists=/etc/sky1-netconsole.conf' "$SRC_REPO/systemd/sky1-netcon.service" && grep -q 'After=network-online.target' "$SRC_REPO/systemd/sky1-netcon.service" \
  && pass "the unit runs only with a conf, after network-online" || fail "unit conditions"
grep -q 'netcon.sh' "$SRC_REPO/scripts/package-deb.sh" && grep -q 'sky1-netcon.service' "$SRC_REPO/scripts/package-deb.sh" && pass "the kernel .deb ships it" || fail "not packaged"
done_testing
