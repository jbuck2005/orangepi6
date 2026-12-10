#!/bin/bash
# tools/netconsole-selftest.sh: netconsole as a module (loaded, checked, unloaded) and built in (no load; an enabled
# target to REMOTE_IP, then the tag only). Stand-in /sys/module, /proc/modules, configfs, cmdline and /dev/kmsg in
# $T; stub id, modprobe, rmmod, dmesg and sleep. No network, no root.
. "$(dirname "$0")/lib.sh"
S=$SRC_REPO/tools/netconsole-selftest.sh
mkdir -p "$T/bin"
printf '#!/bin/sh\necho 0\n' > "$T/bin/id"
printf '#!/bin/sh\nexit 0\n' > "$T/bin/sleep"
printf '#!/bin/sh\ncat "$T_DMESG"\n' > "$T/bin/dmesg"
printf '#!/bin/sh\necho "modprobe $*" >> "$T_CALLS"\n[ -n "${T_STARTS:-}" ] && echo "netconsole: network logging started" >> "$T_DMESG"\nexit 0\n' > "$T/bin/modprobe"
printf '#!/bin/sh\necho "rmmod $*" >> "$T_CALLS"\n' > "$T/bin/rmmod"
chmod +x "$T/bin/"*
printf 'REMOTE_IP=192.0.2.10\nREMOTE_MAC=02:00:00:00:00:01\nLOCAL_IP=192.0.2.20\nLOCAL_MAC="02:00:00:00:00:02"\n' > "$T/nc.conf"

setup() {  # setup builtin|module|none
  rm -rf "$T/sys" "$T/cfg"; mkdir -p "$T/sys" "$T/cfg/netconsole"
  : > "$T/modules"; : > "$T/kmsg"; : > "$T/calls"; echo "root=UUID=x ro quiet" > "$T/cmdline"
  echo "[    9.1] netconsole: network logging started" > "$T/dmesg"
  case $1 in builtin) mkdir -p "$T/sys/netconsole" ;; module) mkdir -p "$T/sys/netconsole"; echo "netconsole 24576 0 - Live 0x0" > "$T/modules" ;; esac
}
target() {  # target <name> <remote_ip> <enabled>
  mkdir -p "$T/cfg/netconsole/$1"; echo "$2" > "$T/cfg/netconsole/$1/remote_ip"; echo "$3" > "$T/cfg/netconsole/$1/enabled"
}
st() {
  T_DMESG=$T/dmesg T_CALLS=$T/calls SKY1_SYSMODULE=$T/sys SKY1_PROC_MODULES=$T/modules SKY1_CONFIGFS=$T/cfg \
    SKY1_CMDLINE=$T/cmdline SKY1_KMSG=$T/kmsg PATH=$T/bin:$PATH bash "$S" "$T/nc.conf"
}
tag_sent() { grep '^<3>sky1-netconsole-selftest-' "$T/kmsg" >/dev/null; }

echo "-- built in"
setup builtin; target loghost 192.0.2.10 1
expect_ok "an enabled configfs target to REMOTE_IP: the tag is sent" st
tag_sent && pass "  the tag is in the kernel log" || fail "no tag in kmsg"
[ ! -s "$T/calls" ] && pass "  no modprobe, no rmmod" || fail "calls: $(cat "$T/calls")"
grep 'built into this kernel' "$T/out" >/dev/null && grep 'proves nothing' "$T/out" >/dev/null \
  && pass "  it says the kernel's netconsole is built in and that only the log host proves the path" || fail "output: $(cat "$T/out")"
setup builtin
expect_fail "no enabled target: refused" "no enabled target" st
! tag_sent && pass "  and no tag is sent" || fail "tag sent without a target"
setup builtin; target loghost 192.0.2.10 0
expect_fail "a disabled target does not count" "no enabled target" st
setup builtin; target other 192.0.2.99 1
expect_fail "an enabled target to another host: refused" "no enabled target sends to REMOTE_IP 192.0.2.10" st
! tag_sent && pass "  and no tag is sent" || fail "tag sent to the wrong host"
setup builtin; echo "root=UUID=x ro netconsole=+6665@192.0.2.20/eth0,6666@192.0.2.10/02:00:00:00:00:01" > "$T/cmdline"
expect_ok "netconsole= on the command line to REMOTE_IP counts as a target" st
tag_sent && pass "  the tag is sent" || fail "no tag"

echo "-- module"
setup module
expect_fail "netconsole already loaded as a module: refused" "already loaded" st
setup none
expect_fail "modprobe that does not start it: refused, though the buffer has an older 'started' line" "did not start" st
! tag_sent && pass "  and no tag is sent" || fail "tag sent although this load did not start netconsole"
setup none
T_STARTS=1 expect_ok "a load that starts it: tag sent" st
tag_sent && pass "  the tag is sent" || fail "no tag"
grep '^modprobe netconsole netconsole=+6665@192.0.2.20/02:00:00:00:00:02,6666@192.0.2.10/02:00:00:00:00:01$' "$T/calls" >/dev/null \
  && grep '^rmmod netconsole' "$T/calls" >/dev/null && pass "  loaded with the conf's target string and unloaded at the end" || fail "calls: $(cat "$T/calls")"
done_testing
