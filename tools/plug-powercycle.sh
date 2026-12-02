#!/bin/bash
# One power cycle of the board through Home Assistant (REST: switch.turn_off, wait, switch.turn_on with retries), or a Shelly (Gen2+) or
# Tasmota plug. Same config as plug-watch.ps1.
#   tools/plug-powercycle.sh [config.json]   (default ~/.config/opi6-plug.json; keep it out of the repo)
# Home Assistant config example (token in its own chmod 600 file):
#   {"type":"homeassistant","url":"http://<ha>:8123","entity":"switch.<plug>","token_file":"~/.config/opi6-ha-token","offSeconds":30}
# or reuse a variable from an existing env file:  "token_file":"<path/to/.env>","token_var":"HA_TOKEN"
# The token never appears on a command line (ps shows those to every local user): curl reads the header from stdin.
# If this script is killed or its ssh session drops while the plug is off, it turns the plug back on before it
# exits (a Shelly or Tasmota plug does the whole off/on sequence itself, so nothing can leave it off).
set -euo pipefail
CFG=${1:-$HOME/.config/opi6-plug.json}
j() { python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get(sys.argv[2]) or "")' "$CFG" "$1"; }
TYPE=$(j type); HOST=$(j host); USER_=$(j user); PASS=$(j password); OFF=$(j offSeconds); OFF=${OFF:-30}
AUTH=(); [ -n "$USER_" ] && AUTH=(--digest -u "$USER_:$PASS")
case "$TYPE" in
  homeassistant)
    URL=$(j url); URL=${URL%/}; TOKEN=$(j token); ENT=$(j entity); TF=$(j token_file); TV=$(j token_var)
    # Prefer a separate token file (chmod 600) so the JSON holds no secret. With token_var, the file is
    # an env file (VAR=value lines, optional "export " and quotes) and only that variable is read; the
    # file is parsed, never sourced.
    if [ -n "$TF" ]; then
      TF=${TF/#\~/$HOME}
      if [ -n "$TV" ]; then
        TOKEN=$(python3 -c '
import re, sys
for line in open(sys.argv[1]):
    m = re.match(r"\s*(?:export\s+)?" + re.escape(sys.argv[2]) + r"\s*=\s*(.*?)\s*$", line)
    if m:
        v = m.group(1)
        if len(v) > 1 and v[0] == v[-1] and v[0] in "\"\x27": v = v[1:-1]
        print(v); break' "$TF" "$TV")
      else
        TOKEN=$(tr -d ' \r\n' < "$TF")
      fi
    fi
    [ -n "$TOKEN" ] && [ -n "$ENT" ] || { echo "homeassistant config needs entity and a token (token, token_file, or token_file + token_var)" >&2; exit 1; }
    # -H @-: the Authorization header comes from stdin (printf is a shell builtin, so no process ever has the token
    # in its arguments)
    auth() { printf 'Authorization: Bearer %s\n' "$TOKEN"; }
    ha() { auth | curl -fsS -m 15 -X POST -H @- -H 'Content-Type: application/json' \
             -d "{\"entity_id\": \"$ENT\"}" "$URL/api/services/switch/$1" >/dev/null; }
    state() { auth | curl -fsS -m 15 -H @- "$URL/api/states/$ENT" | python3 -c 'import json,sys; print(json.load(sys.stdin)["state"])'; }
    # From turn_off until the plug is confirmed on, any exit (kill, Ctrl+C, a dropped ssh session, an error)
    # turns it back on first: a board left without power needs someone to walk over.
    IS_OFF=0
    restore() {
      [ "$IS_OFF" = 1 ] || return 0
      IS_OFF=0; trap '' INT TERM HUP
      echo "interrupted while the plug was off: turning $ENT back on" >&2
      for _ in 1 2 3 4 5 6; do
        if ha turn_on; then echo "plug turned back on" >&2; return 0; fi
        sleep 5
      done
      echo "*** FAILED TO TURN THE BOARD BACK ON via $ENT; it is probably still OFF ***" >&2
    }
    trap restore EXIT; trap 'exit 130' INT; trap 'exit 143' TERM; trap 'exit 129' HUP
    IS_OFF=1; ha turn_off
    sleep "$OFF" & wait $!   # wait, not a foreground sleep: a signal is then handled at once
    end=$((SECONDS + 600))   # power must come back: retry turn_on for up to 10 minutes
    until ha turn_on && sleep 3 && [ "$(state)" = on ]; do
      [ $SECONDS -lt $end ] || { echo "*** FAILED TO TURN THE BOARD BACK ON via $ENT; it is probably still OFF ***" >&2; exit 2; }
      echo "turn_on not confirmed, retrying" >&2; sleep 10
    done
    IS_OFF=0 ;;
  shelly)  curl -fsS -m 10 "${AUTH[@]}" "http://$HOST/rpc/Switch.Set?id=0&on=false&toggle_after=$OFF" >/dev/null ;;
  tasmota) curl -fsS -m 10 -G "http://$HOST/cm" --data-urlencode "cmnd=Backlog Power Off; Delay $((OFF * 10)); Power On" \
             ${USER_:+--data-urlencode "user=$USER_" --data-urlencode "password=$PASS"} >/dev/null ;;
  *) echo "unknown plug type '$TYPE' in $CFG" >&2; exit 1 ;;
esac
echo "Board power-cycled ($OFF s off, $TYPE)"
