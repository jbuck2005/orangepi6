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
#       <uptime-s> is 120 or more unless --quick is given (then 5 or more). Quick cycles mean many firmware boots
#       in a short time; they are for a specific test only, not routine checks (docs/UEFI-NVRAM.md).
#   sudo tools/reboot-cycle.sh stop      end a cycle early (also at the next boot: it runs as a unit)
#   tools/reboot-cycle.sh status         the log (/var/log/sky1-reboot-cycle.log)
#   (run                                  what the unit runs at each boot)
# Start it from a sky1 default boot (sky1test=default). Results: grep -E 'BOOT|REBOOT|FALLBACK|DONE' in the log.
set -uo pipefail
SELF=/usr/local/sbin/sky1-reboot-cycle
UNIT=sky1-reboot-cycle.service
STATE=${SKY1_CYCLE_STATE:-/var/lib/sky1/reboot-cycle.conf}
LOG=${SKY1_CYCLE_LOG:-/var/log/sky1-reboot-cycle.log}
GE=/usr/local/sbin/sky1-grubenv
die() { echo "reboot-cycle: $*" >&2; exit 1; }
log() { echo "$(date -Is) $*" | tee -a "$LOG"; sync -f "$LOG" 2>/dev/null || true; }
uptime_s() { cut -d. -f1 /proc/uptime; }
confirm_state() { systemctl is-active sky1-boot-confirm.service 2>/dev/null || true; }
marks() {  # Linux view and GRUB (raw disk) view of the fallback marks
  local g=$GE; [ -x "$g" ] || { echo "(no sky1-grubenv)"; return; }
  echo "linux: pending=$($g get sky1_pending) failed=$($g get sky1_failed); disk: pending=$($g rawget sky1_pending) failed=$($g rawget sky1_failed)"
}
load() { [ -f "$STATE" ] || return 1; # shellcheck disable=SC1090
  . "$STATE"; }
save() { mkdir -p "$(dirname "$STATE")"
  printf 'TOTAL=%s\nLEFT=%s\nDELAY=%s\nHOW=%s\nWAIT_CONFIRM=%s\n' "$TOTAL" "$LEFT" "$DELAY" "$HOW" "$WAIT_CONFIRM" > "$STATE.new" &&
    mv "$STATE.new" "$STATE" && sync; }
finish() { systemctl disable -q "$UNIT" 2>/dev/null; rm -f "$STATE"; sync; }

run() {
  load || exit 0
  local n=$((TOTAL - LEFT)) k; k=$(uname -r)
  # logged at once: "disk: pending=1" here means GRUB booted the default entry and marked it, as it should
  if [ "$n" -gt 0 ]; then
    case "$k" in
      *-sky1*) log "BOOT $n/$TOTAL ok: $k, uptime $(uptime_s) s, confirm=$(confirm_state), $(marks)" ;;
      *) log "FALLBACK after reboot $n/$TOTAL: running $k, $(marks). Cycle stopped (run install.sh default to make sky1 the default again)"
         finish; exit 0 ;;
    esac
  fi
  if [ "$LEFT" -le 0 ]; then log "DONE: $TOTAL of $TOTAL reboots came back on sky1"; finish; exit 0; fi
  while [ "$(uptime_s)" -lt "$DELAY" ]; do sleep 0.2; done
  if [ "$WAIT_CONFIRM" = 1 ] && [ "$(confirm_state)" != active ]; then
    log "confirm not finished at uptime $(uptime_s) s ($(confirm_state)); waiting for it"
    for _ in $(seq 1 600); do [ "$(confirm_state)" = activating ] || [ "$(confirm_state)" = inactive ] || break; sleep 0.2; done
  fi
  LEFT=$((LEFT - 1)); save
  log "REBOOT $((n + 1))/$TOTAL ($HOW) at uptime $(cut -d' ' -f1 /proc/uptime) s: confirm=$(confirm_state), $(marks)"
  case "$HOW" in
    clean) systemctl reboot ;;
    force) systemctl reboot --force ;;
    hard)  systemctl reboot --force --force ;;
  esac
}

start() {
  [ "$(id -u)" = 0 ] || die "run with sudo"
  local n=${1:-} d=${2:-} how=clean wait=1 quick=0 a here; here=$(cd "$(dirname "$0")/.." && pwd)
  shift 2 2>/dev/null || shift $#
  for a in "$@"; do
    case "$a" in --before-confirm) wait=0 ;; --quick) quick=1 ;; *) how=$a ;; esac
  done
  [[ $n =~ ^[0-9]+$ ]] && [ "$n" -ge 1 ] && [ "$n" -le 100 ] || die "N must be 1-100"
  [[ $d =~ ^[0-9]+$ ]] && [ "$d" -ge 5 ] || die "uptime must be a whole number of seconds, 5 or more"
  [ "$d" -ge 120 ] || [ "$quick" = 1 ] ||
    die "uptime under 120 s needs --quick: quick cycles are for a specific test only (docs/UEFI-NVRAM.md)"
  case "$how" in clean|force|hard) ;; *) die "method must be clean, force or hard";; esac
  grep -qw 'sky1test=default' /proc/cmdline || die "start this from a sky1 default boot (sky1test=default)"
  [ -x "$GE" ] || die "$GE missing: run install.sh stage (or install the kernel package) first"
  [ ! -f "$STATE" ] || die "a cycle is already running ($STATE); stop it first"
  install -m755 "$0" "$SELF"
  install -m644 "$here/systemd/$UNIT" /etc/systemd/system/
  systemctl daemon-reload; systemctl enable -q "$UNIT"
  TOTAL=$n LEFT=$n DELAY=$d HOW=$how WAIT_CONFIRM=$wait; save
  log "START: $n reboots ($how) at uptime $d s$([ "$wait" = 1 ] || echo ', not waiting for the confirm'); $(uname -r), confirm=$(confirm_state), $(marks)"
  systemctl start --no-block "$UNIT"
}

case "${1:-}" in
  start) shift; start "$@" ;;
  stop) [ "$(id -u)" = 0 ] || die "run with sudo"; load && log "STOPPED with $LEFT of $TOTAL reboots left"; finish ;;
  status) [ -f "$LOG" ] && tail -n 60 "$LOG"; load && echo "running: $LEFT of $TOTAL reboots left, at uptime $DELAY s ($HOW)" || echo "no cycle running" ;;
  run) run ;;
  *) sed -n '2,17p' "$0"; exit 2 ;;
esac
