# Board would not power on (blue LED only), recovered after hours unplugged

2026-12-01. One event on our board, not reproduced. Times are UTC.

## What happened

- 11:28: a scripted warm reboot from Linux 6.18.64 (the NVMe shut down cleanly in 72 ms). The firmware started as
  usual and printed its last line at the UEFI boot-manager stage (`[02.463] [UEFI] E550 BmAfterConsole`), then
  stopped: no `DxeReadyToBoot`, no GRUB.
- From then on the board did not start. Only the blue standby LED was lit, the power button did nothing, and the
  debug UART printed nothing at all, not even the security-engine firmware's first line, which normally appears
  within a second of power-on. The board drew 0.76 W at the wall in this state.
- That morning the board had been running under load in a closed aluminium case with no airflow over the SSD. The
  Kingston NV3 controller read 81-82 C.

## What did not help

All of these left the board at blue LED only, with no UART output:

- the power button: short press, 2 s, and a 10 s hold followed by a short press;
- a 30 s outlet power cut, then the button;
- the adapter straight into the wall, and re-seated in the power USB-C port;
- a 1-minute drain: USB-C power unplugged **and** the CR2032 RTC battery removed;
- the board out of its case, on a non-conductive surface, with only power and the debug UART connected (no HDMI,
  USB, Ethernet or NVMe);
- a different charger (65 W USB-C PD instead of the 100 W one).

## What did

After about 9 hours unplugged, a short press of the power button lit the green LED beside the blue one, and the full
firmware boot appeared on serial: security-engine firmware, LPDDR5 16384 MB trained, BL2/BL31 and UEFI 20261118,
with the same version dump as before. (It stopped at the UEFI front page only because the NVMe was out.)

## What it means

- **The SPI flash is intact.** A corrupted flash would not boot after a rest either, so a re-flash or a 1.8 V
  programmer was not needed ([SPI-FLASH-RECOVERY.md](SPI-FLASH-RECOVERY.md)).
- **Something on the board stayed latched** and released only after hours without power: most likely a protection
  latch in the power controller, the PMIC or a regulator. A 1-minute drain did not clear it. Heat is a plausible
  trigger (a hot SSD in a closed case), but that is not proven.

## If your board shows only the blue LED and will not start

1. Check the basics: a known-good USB-C PD supply in the power port, the power button, and the debug UART (115200
   8N1) for any output at power-on.
2. If there is no UART output at all and nothing changes it, unplug the board (USB-C power off; removing the RTC
   battery is optional) and **leave it unplugged for several hours**, ideally overnight, before deciding it is dead
   or reaching for a flash programmer.
3. Before running it again, sort out cooling (below). If it happens again, note the temperatures before it stopped
   and how long it took to come back.

## Cooling in a case

The M.2 slot gets no airflow on its own. A heatsink-less SSD reached 97-100 C during full builds on a bare board,
and with a heatsink and a small fan at 5 V the Kingston NV3 controller still reached 80-84 C under load; at 7.5 V it
idles around 61 C. A closed metal case without a fan gives the same 81-82 C. In a case, give the SSD a heatsink and
moving air (a fan in or on the case), and check `nvme smart-log` or the `nvme` hwmon sensor under load: keep the
controller well below 80 C.
