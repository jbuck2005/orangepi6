#!/bin/bash
# Board test of the GRUB fallback mark: warm reboots at a chosen uptime, N times in a row, run by the board itself
# (SSH comes up too late on kernel 7 for a 20-30 s reboot from outside). Each boot logs the running kernel, the
# boot confirm's state and sky1_pending/sky1_failed as Linux and as GRUB see them (raw disk view), and each reboot
# logs the same just before it reboots. A boot that falls back to Armbian stops the cycle.
#
#   sudo tools/reboot-cycle.sh start <N> <uptime-s> [clean|force|hard] [--before-confirm] [--quick]
#       N reboots, each at <uptime-s> seconds after boot (default method: clean = systemctl reboot;
#       force = reboot -f, which skips stopping services; hard = reboot -ff, no unmount). The first reboot comes
#       as soon as this boot has been up that long. By default a reboot waits for sky1-boot-confirm to finish
#       if it hasn't by then (a reboot before the confirm is meant to fall back); --before-confirm doesn't wait.
#       <uptime-s> is 120 or more unless --quick is given (then 20 or more). Quick cycles mean many firmware boots
#       in a short time; they are for a specific test only, not routine checks (docs/UEFI-NVRAM.md).
#       20 s is the floor even with --quick: below that nothing but the end of the cycle can stop it.
# Stopping a cycle:
#   - sudo tools/reboot-cycle.sh stop (or sky1-reboot-cycle stop), over ssh or on the console, any time before the
#     reboot. At 120 s or more there is time to log in; a --quick cycle may reboot before ssh is up.
#   - without a login: hold Shift or press Esc for the GRUB menu and boot the Armbian entry. A boot that is not a
#     sky1 kernel ends the cycle (logged as FALLBACK). Then run `install.sh default` (kernel package: `sudo orangepi6-install default`) to make sky1 the default again.
#   - it ends by itself after N reboots (N is at most 100).
#   sudo tools/reboot-cycle.sh stop      end a cycle early: removes the state, disables the unit and stops the one
#                                        running in this boot, so no further reboot happens (not even the one it
#                                        was already waiting for)
#   tools/reboot-cycle.sh status         the log (/var/log/sky1-reboot-cycle.log)
#   (run                                  what the unit runs at each boot)
# Start it from a sky1 default boot (sky1test=default). Results: grep -E 'BOOT|REBOOT|FALLBACK|DONE' in the log.
set -uo pipefail
SELF=/usr/local/sbin/sky1-reboot-cycle
UNIT=sky1-reboot-cycle.service
STATE=${SKY1_CYCLE_STATE:-/var/lib/sky1/reboot-cycle.conf}
LOG=${SKY1_CYCLE_LOG:-/var/log/sky1-reboot-cycle.log}
GE=/usr/local/sbin/sky1-grubenv
QUICK_FLOOR=20   # seconds of uptime before a reboot, the least --quick allows
LOCK=${SKY1_CYCLE_LOCK:-/run/sky1-reboot-cycle.lock}
UPTIME=${SKY1_CYCLE_UPTIME:-/proc/uptime}   # test hook
die() { echo "reboot-cycle: $*" >&2; exit 1; }
log() { echo "$(date -Is) $*" | tee -a "$LOG"; sync -f "$LOG" 2>/dev/null || true; }
uptime_s() { cut -d. -f1 "$UPTIME"; }
confirm_state() { systemctl is-active sky1-boot-confirm.service 2>/dev/null || true; }
marks() {  # Linux view and GRUB (raw disk) view of the fallback marks
  local g=$GE; [ -x "$g" ] || { echo "(no sky1-grubenv)"; return; }
  echo "linux: pending=$($g get sky1_pending) failed=$($g get sky1_failed); disk: pending=$($g rawget sky1_pending) failed=$($g rawget sky1_failed)"
}
load() { [ -f "$STATE" ] || return 1; # shellcheck disable=SC1090
  . "$STATE"; }
save() { mkdir -p "$(dirname "$STATE")"
  printf 'TOTAL=%s\nLEFT=%s\nDELAY=%s\nHOW=%s\nWAIT_CONFIRM=%s\nID=%s\n' "$TOTAL" "$LEFT" "$DELAY" "$HOW" "$WAIT_CONFIRM" "${ID:-}" > "$STATE.new" &&
    mv "$STATE.new" "$STATE" && sync; }
finish() { systemctl disable -q "$UNIT" 2>/dev/null; rm -f "$STATE"; sync; }
# The unit's script sits in its wait with the state in memory. A `stop` during that wait once removed the state
# file, and 150 s later the script wrote it back, rebooted and carried the cycle on. So the state on disk decides:
# the script re-reads it right before it counts down and saves, and again right before it reboots, and goes on
# only if it is still the cycle it loaded (ID: a stop followed by a new start is another cycle). The check and the
# save, and stop's removal, run under one lock, so a stop cannot fall between them and be overwritten.
locked() {
  if command -v flock >/dev/null && { exec 8>>"$LOCK"; } 2>/dev/null; then
    flock -w 30 8 || die "state lock busy"
    "$@"; local rc=$?
    flock -u 8; return $rc
  fi
  "$@"
}
still_mine() { [ -f "$STATE" ] && [ "$(sed -n 's/^ID=//p' "$STATE" | tail -1)" = "${ID:-}" ]; }
count_down() { still_mine || return 1; LEFT=$((LEFT - 1)); save; }

run() {
  load || exit 0
  local n=$((TOTAL - LEFT)) k; k=$(uname -r)
  # logged at once: "disk: pending=1" here means GRUB booted the default entry and marked it, as it should
  if [ "$n" -gt 0 ]; then
    case "$k" in
      *-sky1*) log "BOOT $n/$TOTAL ok: $k, uptime $(uptime_s) s, confirm=$(confirm_state), $(marks)" ;;
      *) log "FALLBACK after reboot $n/$TOTAL: running $k, $(marks). Cycle stopped (to make sky1 the default again: sudo WORK=<build folder> scripts/install.sh default, or with the kernel package: sudo orangepi6-install default)"
         finish; exit 0 ;;
    esac
  fi
  if [ "$LEFT" -le 0 ]; then log "DONE: $TOTAL of $TOTAL reboots came back on sky1"; finish; exit 0; fi
  while [ "$(uptime_s)" -lt "$DELAY" ]; do sleep 0.2; done
  if [ "$WAIT_CONFIRM" = 1 ] && [ "$(confirm_state)" != active ]; then
    log "confirm not finished at uptime $(uptime_s) s ($(confirm_state)); waiting for it"
    for _ in $(seq 1 600); do [ "$(confirm_state)" = activating ] || [ "$(confirm_state)" = inactive ] || break; sleep 0.2; done
  fi
  locked count_down || { log "cycle stopped during the wait (uptime $(uptime_s) s): not rebooting"; exit 0; }
  log "REBOOT $((n + 1))/$TOTAL ($HOW) at uptime $(cut -d' ' -f1 "$UPTIME") s: confirm=$(confirm_state), $(marks)"
  still_mine || { log "cycle stopped just before the reboot: not rebooting"; exit 0; }
  case "$HOW" in
    clean) systemctl reboot ;;
    force) systemctl reboot --force ;;
    hard)  systemctl reboot --force --force ;;
  esac
}

start() {
  local n=${1:-} d=${2:-} how=clean wait=1 quick=0 a here; here=$(cd "$(dirname "$0")/.." && pwd)
  shift 2 2>/dev/null || shift $#
  for a in "$@"; do
    case "$a" in --before-confirm) wait=0 ;; --quick) quick=1 ;; *) how=$a ;; esac
  done
  [[ $n =~ ^[0-9]+$ ]] && [ "$n" -ge 1 ] && [ "$n" -le 100 ] || die "N must be 1-100"
  [[ $d =~ ^[0-9]+$ ]] || die "uptime must be a whole number of seconds"
  [ "$d" -ge 120 ] || [ "$quick" = 1 ] ||
    die "uptime under 120 s needs --quick: quick cycles are for a specific test only (docs/UEFI-NVRAM.md)"
  # even with --quick: a cycle that reboots a few seconds into each boot leaves no moment to stop it
  [ "$d" -ge "$QUICK_FLOOR" ] || die "uptime must be $QUICK_FLOOR s or more, also with --quick (see 'Stopping a cycle' at the top of this script)"
  case "$how" in clean|force|hard) ;; *) die "method must be clean, force or hard";; esac
  [ "$(id -u)" = 0 ] || die "run with sudo"
  grep -qw 'sky1test=default' /proc/cmdline || die "start this from a sky1 default boot (sky1test=default)"
  [ -x "$GE" ] || die "$GE missing: run install.sh stage (or install the kernel package) first"
  [ ! -f "$STATE" ] || die "a cycle is already running ($STATE); stop it first"
  install -m755 "$0" "$SELF"
  install -m644 "$here/systemd/$UNIT" /etc/systemd/system/
  systemctl daemon-reload; systemctl enable -q "$UNIT"
  TOTAL=$n LEFT=$n DELAY=$d HOW=$how WAIT_CONFIRM=$wait ID=$(date +%s)-$$; save
  log "START: $n reboots ($how) at uptime $d s$([ "$wait" = 1 ] || echo ', not waiting for the confirm'); $(uname -r), confirm=$(confirm_state), $(marks)"
  systemctl start --no-block "$UNIT"
}

case "${1:-}" in
  start) shift; start "$@" ;;
  stop) [ "$(id -u)" = 0 ] || die "run with sudo"
    load && log "STOPPED with $LEFT of $TOTAL reboots left"
    locked finish
    # the unit of this boot may be in its wait: end it too (it would also see the state gone). Not active is fine.
    systemctl stop "$UNIT" 2>/dev/null || true ;;
  status) [ -f "$LOG" ] && tail -n 60 "$LOG"; load && echo "running: $LEFT of $TOTAL reboots left, at uptime $DELAY s ($HOW)" || echo "no cycle running" ;;
  run) run ;;
  *) sed -n '2,/^set -uo pipefail/{/^set /d;p}' "$0"; exit 2 ;;
esac
