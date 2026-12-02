#!/bin/bash
# tools/: the netconsole listener's bind address and source filter, the power-cycle script (token off the command
# line, plug turned back on when interrupted) and reboot-cycle.sh's uptime floor. Stand-ins for curl; no network
# beyond 127.0.0.1.
. "$(dirname "$0")/lib.sh"
TOOLS=$SRC_REPO/tools

echo "-- netconsole-listener.py"
if ! command -v python3 >/dev/null; then echo "  skip: python3 not installed"; else
  send() { python3 -c 'import socket,sys; s=socket.socket(socket.AF_INET,socket.SOCK_DGRAM); s.bind((sys.argv[1],0)); s.sendto(sys.argv[3].encode(),("127.0.0.1",int(sys.argv[2])))' "$@"; }
  port() { python3 -c 'import socket; s=socket.socket(socket.AF_INET,socket.SOCK_DGRAM); s.bind(("127.0.0.1",0)); print(s.getsockname()[1])'; }
  listen() { python3 "$TOOLS/netconsole-listener.py" "$@" & LP=$!; for _ in $(seq 1 50); do [ -s "${*: -1}" ] && break; sleep 0.1; done; }
  P=$(port); listen --bind 127.0.0.1 --from 127.0.0.1 "$P" "$T/nc1.log"
  send 127.0.0.1 "$P" "line-from-the-board"; send 127.0.0.2 "$P" "line-from-a-stranger"; sleep 0.5; kill "$LP" 2>/dev/null; wait "$LP" 2>/dev/null
  grep -q 'line-from-the-board' "$T/nc1.log" && pass "--from: a packet from the allowed source is logged" || fail "allowed packet missing: $(cat "$T/nc1.log")"
  ! grep -q 'line-from-a-stranger' "$T/nc1.log" && grep -q 'dropped 1 packet.*127.0.0.2' "$T/nc1.log" && pass "  one from another source is dropped and counted" || fail "stranger: $(cat "$T/nc1.log")"
  grep -q 'listener started .* on 127.0.0.1 port .* from 127.0.0.1' "$T/nc1.log" && pass "  the log says what it listens on and for whom" || fail "start line: $(head -1 "$T/nc1.log")"
  P=$(port); listen "$P" "$T/nc2.log"
  send 127.0.0.2 "$P" "anyone"; sleep 0.5; kill "$LP" 2>/dev/null; wait "$LP" 2>/dev/null
  grep -q 'anyone' "$T/nc2.log" && grep -q 'on 0.0.0.0 port .* (any source)' "$T/nc2.log" && pass "without options it behaves as before (all interfaces, any source)" || fail "default: $(cat "$T/nc2.log")"
  expect_fail "a --from that is not an address is refused" "illegal IP|invalid|OSError" python3 "$TOOLS/netconsole-listener.py" --from not-an-ip 1 "$T/nc3.log"
  grep -q -- '--bind <REMOTE_IP> --from <LOCAL_IP>' "$TOOLS/netconsole-listener.py" && pass "the documented form binds one address and filters the source" || fail "docs"
fi

echo "-- plug-powercycle.sh (Home Assistant), with curl stubbed"
mkdir -p "$T/bin"
cat > "$T/bin/curl" <<'STUB'
#!/bin/bash
# records its arguments and its stdin (the header file "-H @-"); answers a state query with "on"
{ echo "ARGS $*"; echo "STDIN $(cat)"; } >> "$CURL_LOG"
case "$*" in *api/states*) echo '{"state": "on"}' ;; esac
case "$*" in *"${CURL_FAIL:-no-such-call}"*) exit 22 ;; esac
exit 0
STUB
chmod +x "$T/bin/curl"
echo "s3cret-token-value" > "$T/token"; chmod 600 "$T/token"
printf '{"type":"homeassistant","url":"http://ha.invalid:8123","entity":"switch.board","token_file":"%s","offSeconds":%s}\n' "$T/token" 1 > "$T/plug.json"
pc() { PATH=$T/bin:$PATH CURL_LOG=$T/curl.log bash "$TOOLS/plug-powercycle.sh" "$@"; }
: > "$T/curl.log"; expect_ok "a normal cycle" pc "$T/plug.json"
[ "$(grep -c '^ARGS .*switch/turn_off' "$T/curl.log")" = 1 ] && [ "$(grep -c '^ARGS .*switch/turn_on' "$T/curl.log")" = 1 ] && pass "  off once, on once" || fail "calls: $(grep ^ARGS "$T/curl.log")"
! grep '^ARGS' "$T/curl.log" | grep -q 's3cret-token-value' && pass "the token is in no curl command line" || fail "token on the command line"
grep -q '^STDIN Authorization: Bearer s3cret-token-value$' "$T/curl.log" && grep -q '^ARGS .*-H @-' "$T/curl.log" && pass "  curl gets the header on stdin (-H @-)" || fail "header not on stdin"
# killed during the off period: the plug must be turned back on
printf '{"type":"homeassistant","url":"http://ha.invalid:8123","entity":"switch.board","token_file":"%s","offSeconds":%s}\n' "$T/token" 60 > "$T/plug60.json"
# (INT is handled the same way, but a script started in the background by another script has INT ignored, so
# it cannot be sent here)
for sig in TERM HUP; do
  : > "$T/curl.log"
  PATH=$T/bin:$PATH CURL_LOG=$T/curl.log bash "$TOOLS/plug-powercycle.sh" "$T/plug60.json" > "$T/pc.out" 2>&1 & PID=$!
  for _ in $(seq 1 50); do grep -q 'turn_off' "$T/curl.log" && break; sleep 0.1; done
  s=$(date +%s); kill -"$sig" "$PID"; wait "$PID"; rc=$?
  grep -q '^ARGS .*switch/turn_on' "$T/curl.log" && [ "$rc" != 0 ] && [ $(($(date +%s) - s)) -le 10 ] \
    && pass "SIG$sig during the off period: the plug is turned back on at once, exit $rc" || fail "SIG$sig: rc=$rc $(cat "$T/pc.out") $(grep ^ARGS "$T/curl.log")"
done
# turn_off itself fails: the script stops, and still makes sure the plug is on
: > "$T/curl.log"; CURL_FAIL=turn_off expect_fail "a failed turn_off stops the script" "." pc "$T/plug.json"
grep -q '^ARGS .*switch/turn_on' "$T/curl.log" && pass "  and the plug is turned on anyway (its state is unknown)" || fail "no turn_on after a failed turn_off"

echo "-- reboot-cycle.sh start: uptime floor"
RC=$TOOLS/reboot-cycle.sh
rcs() { SKY1_CYCLE_STATE=$T/rc.conf SKY1_CYCLE_LOG=$T/rc.log SKY1_CYCLE_LOCK=$T/rc.lock bash "$RC" start "$@"; }
expect_fail "under 120 s without --quick is refused" "needs --quick" rcs 3 60
expect_fail "under 20 s is refused even with --quick" "20 s or more, also with --quick" rcs 3 5 --quick
expect_fail "  and 19 s" "20 s or more" rcs 3 19 clean --quick
# 20 s with --quick and 120 s without pass the floor (they stop later: not root, or not a sky1 default boot)
expect_fail "20 s with --quick passes the floor" "run with sudo|sky1 default boot|sky1-grubenv missing" rcs 3 20 --quick
expect_fail "120 s passes without --quick" "run with sudo|sky1 default boot|sky1-grubenv missing" rcs 3 120
[ ! -f "$T/rc.conf" ] && pass "none of these started a cycle" || fail "a cycle state was written"
{ bash "$RC" 2>/dev/null || true; } | grep -q 'Stopping a cycle' && pass "the help says how to stop a cycle" || fail "help lacks the stop instructions"
done_testing
