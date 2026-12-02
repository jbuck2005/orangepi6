#!/bin/bash
# Runs on Sky1 boots only (sky1test= on the command line). Records GPU/NIC state.
#  sky1test=default: the everyday boot. Never reboots. The boot itself is confirmed (GRUB's sky1_pending
#                    cleared) by sky1-boot-confirm.service, which runs before this; this only checks it.
#  sky1test=acpi|dt: one-shot test boot. Reboots to Armbian if there's no network after 180 s.
# The report holds the kernel command line (root UUID, netconsole IP and MAC addresses), NIC messages and MAC
# addresses: root and the adm group (the group that reads /var/log) only, never world-readable.
OUT=${SKY1_REPORT:-/var/log/sky1-boot-report.txt}
umask 027
private() { chmod 640 "$1" 2>/dev/null; chgrp adm "$1" 2>/dev/null || chmod 600 "$1" 2>/dev/null; }
MODE=$(sed -n 's/.*sky1test=\([a-z]*\).*/\1/p' /proc/cmdline)
if [ "$MODE" = default ]; then
  # sky1-boot-confirm.service normally did this already; confirm is idempotent (and an older install without that
  # unit still gets its boots confirmed)
  /usr/local/sbin/sky1-grubenv confirm || echo "== $(date -Is) boot confirm FAILED (see journalctl -u sky1-boot-confirm)" > "$OUT.confirm"
fi
{
  echo "== $(date -Is) $(uname -r) mode=$MODE"; cat /proc/cmdline
  [ "$MODE" = default ] && echo "== GRUB fallback mark: sky1_pending=$(/usr/local/sbin/sky1-grubenv get sky1_pending)"
  echo "== dmesg panthor/gpu/net/nvme"; dmesg | grep -iE 'panthor|mali|gpu|r8125|r8169|nvme' | head -80
  echo "== /dev/dri"; ls -la /dev/dri 2>&1
  echo "== lsmod"; lsmod | grep -E 'panthor|r812|drm'
  echo "== errors"; dmesg --level=err,crit,alert,emerg | grep -vE 'bench-(t|log|preflight):|repro:|stability:' | head -60
} > "$OUT" 2>&1
private "$OUT"
for i in $(seq 1 36); do
  if [ -n "$(ip -4 route show default)" ]; then
    { echo "== network up after $((i*5))s"; ip -br link; } >> "$OUT"; exit 0
  fi
  sleep 5
done
if [ "$MODE" = default ]; then
  echo "== no network after 180s (default boot: not rebooting; check NIC link training)" >> "$OUT"; exit 0
fi
echo "== no network after 180s, rebooting to Armbian" >> "$OUT"; sync
systemctl reboot
