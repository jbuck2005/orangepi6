# Board test: NVMe retry after a failed probe (PR "NVMe: retry a failed probe in the initramfs")

Follow bench/TEST-PROCESS.md (serial logger on, pre-flight before each set and after each reboot, one log per run,
status at most 15 min apart). One build at a time, -j6. Name KERNEL_TRACK on every build/stage step.
tools/reboot-cycle.sh comes from PR #68 (branch fix/grubenv-confirm); use that copy if #68 is not merged yet.

## 0. Facts, before anything else (release kernel, ~5 min)
On the running sky1 kernel:
  lspci -nn -s c1:00.0
  sudo lspci -vvv -s c1:00.0 | grep -E 'FLReset|LnkCap:|LnkCtl:|LnkSta:|L1SubCtl1'
  cat /sys/bus/pci/devices/0000:c1:00.0/reset_method
  sudo nvme id-ctrl /dev/nvme0 | grep -E '^(vid|ssvid|mn|fr|rtd3e|rtd3r|hmpre|hmmin|hmminds|hmmaxd|apsta) '
  sudo nvme get-feature /dev/nvme0 -f 0x0d -H
  cat /sys/module/nvme_core/parameters/{admin_timeout,shutdown_timeout}
And from the serial log of today's failed boot, two excerpts:
  a) the PREVIOUS boot's last 60 s up to "reboot: Restarting system": every line matching
     nvme|c1:00|pcie|smmu|AER|shutdown|Restarting
     (key question: any "aborting shutdown", "shutdown timeout" or "Device shutdown incomplete" = the old kernel did
     NOT finish the NVMe shutdown before reset; none = it did)
  b) the FAILED boot from power-on to the reboot: nvme|c1:00|pcie|smmu|AER|Gave up|ALERT|Waiting for root|uptime
     timestamps (when did the initramfs give up, relative to the 85.93 s probe failure?)

## 0b. Where does the unclean stop come from? (new 2026-11-29, ~30 min, do this FIRST)
a) From serial logs already saved (no reboots): for 5+ GOOD boots each of 7.3.5-sky1, 6.18.64-sky1 and Armbian
   6.18.45, the timestamps of "nvme 0000:c1:00.0: enabling device" and "allocated ... host memory buffer", and any
   cold boot (after a plug cut) of each. Question: is the ~17 s gap on every sky1 boot? On Armbian too? On cold boots?
b) Unsafe-shutdown counter. Read it, do ONE reboot of each kind, read it again after each:
     sudo nvme smart-log /dev/nvme0 | grep -i -E 'unsafe|power_cycles'
   1. sky1 -> sky1 warm reboot (systemctl reboot)
   2. Armbian -> Armbian warm reboot (Armbian's kernel never resets PERST# at probe)
   3. sky1 shutdown (poweroff), then power on with the button
   Record unsafe_shutdowns and power_cycles after each. +1 unsafe on a reboot = the drive was stopped without a
   normal shutdown somewhere in that cycle (old kernel, firmware, or the sky1 probe reset).
c) One sky1 7.3.5 boot with initcall_debug (one-shot: EXTRA_CMDLINE=initcall_debug, install.sh arm acpi), then
   reboot it: the serial log of that reboot must show "nvme 0000:c1:00.0: shutdown" before "reboot: Restarting
   system" (proves nvme_shutdown runs), and give the boot's own timing of the sky1 PCIe probe vs the nvme lines.
d) sudo nvme show-regs /dev/nvme0 -H | grep -i -E 'timeout|ready'   (CAP.TO, the drive's own max ready time)

## 1. Build and stage the PR, kernel 7 first
  KERNEL_TRACK=7 scripts/setup.sh (build + stage), then install.sh default
Checks after the first boot:
  ls -l /sys/module/nvme/parameters/max_host_mem_size_mb      -> -rw-r--r-- (patch 0097 in)
  grep -o 'rootdelay=180' /proc/cmdline                        -> present
  lsinitramfs /boot/sky1/initrd.img | grep nvme-retry          -> usr/bin/sky1-nvme-retry and scripts/local-block/sky1-nvme-retry
  boot time to the confirm the same as on the release kernel (rootdelay must not add a fixed wait)
  dmesg | grep sky1-nvme-retry                                 -> nothing on a normal boot

## 1b. The root-cause fix (7.3 0098/0099, 6.18 post/0051/0052), same boot as step 1
  FIRST boot of a new build: one-shot (install.sh arm acpi) with the serial log on, not the default entry, so a crash
    falls back by itself. Test entries now log to the debug UART too (console=ttyAMA2 + earlycon, same PR).
    History: 990ce82 panicked (SError, sky1-pcie.4); 5880a81 booted but its gate skipped silently. Use the newest.
  dmesg | grep -E 'nvme hand-off|nvme.*shutdown'
    expect per controller: "nvme hand-off: PERST# gpio ..., RCSU status 0x..., LTSSM N (name)", then either
    "skipped, <reason>" or, on the NVMe's controller, "firmware's controller shut down in N ms".
    Send ALL these lines whatever they say: they are the data if it still skips.
  gap "enabling device" -> "allocated ... host memory buffer": expect < 1 s
  sudo nvme smart-log /dev/nvme0 | grep -i -E 'unsafe|power_cycles'   (note the value)
  Before each reboot: sudo dmesg -n 5   (the default console loglevel 4 hides warnings on serial)
  5 x sudo systemctl reboot (sky1 -> sky1). Serial of each reboot: "nvme nvme0: shutdown complete in N ms" before
    "reboot: Restarting system". After the 5th: unsafe_shutdowns must be UNCHANGED (it rose by 1 per reboot before).
  A/B, one boot: EXTRA_CMDLINE=sky1_pcie_nvme_handoff=0 ... install.sh arm acpi; reboot; then reboot again into the
    default: unsafe_shutdowns +1 for that cycle (no hand-off) proves the hand-off is what fixed it.
  If the counter still rises with the hand-off on: report the hand-off and shutdown lines, stop, and send them to me.

## 1c. Where the slot power and the link go (7.3 0100, 6.18 post/0053), same first boot as 1b
  dmesg | grep -E 'link trace|nvme hand-off|sky1_pcie_probe starting'
    Send ALL lines for sky1-pcie.2 (the NVMe port), with their timestamps, and the first "link trace: ACPI power ..."
    line of each controller. What to look for: a "probe returned -517" (deferral) on pcie.2 and the first step whose
    LTSSM is 0. With the keep-power change the hand-off on pcie.2 should now say L0 and "firmware's controller shut
    down in N ms".
  sudo nvme smart-log /dev/nvme0 | grep -i -E 'unsafe|power_cycles' before and after one sky1 -> sky1 reboot:
    expect power_cycles +1 (was +2) and unsafe_shutdowns +0 (was +1).
  A/B, one boot each, one-shot: EXTRA_CMDLINE=sky1_pcie_keep_power=0 (old power behaviour, trace on), then the default.
    Counters around each. If keep_power=0 brings back +2/+1, the ACPI power-off on a failed probe was the cut.
  If the trace makes trouble (a panic in an early step): EXTRA_CMDLINE=sky1_pcie_link_trace=0 turns only the trace off.
  Under Armbian, for comparison (no rebuild):
    sudo lspci -vv -s c0:00.0 | grep -E 'LnkSta:|LnkCtl:'; sudo lspci -vv -s c1:00.0 | grep -E 'LnkSta:|LnkCtl:'
    sudo dmesg | grep -i -E 'CIXH2020|PNP0A08|power resource|_PS3|Disabling unused power domains'

## 1d. When the NVMe link drops before the probe (7.3 0101, 6.18 post/0054), same one-shot first boot
  dmesg | grep -E 'link poll|link trace .*probe entry|sky1-link-poll'
    Send ALL "link poll" lines with timestamps (one "at create" per controller, any "changed", one "at probe"),
    plus the full dmesg from the first "link poll at create" to pcie.2's "link poll at probe" (it names what else
    probed at the time of a change). Expect for the NVMe controller: "at create" LTSSM 16-24 (L0/L1) and a "changed" to
    0 at some timestamp; or "at create" already 0 (then the link was down before Linux's ACPI scan).
    "link poll marker: phy probe entry/done/common init" lines are the PHY driver's timestamps.
  If the poll makes trouble (an SError early in boot): EXTRA_CMDLINE=sky1_pcie_link_poll=0 turns only it off.

## 1e. Hand-off at the ACPI scan (7.3 0102, 6.18 post/0055), same one-shot first boot
  dmesg | grep -E 'nvme hand-off'
    Send the "_CRS" and "window" lines of CIXH2020:00 whatever happens (they show where BAR 0x60000000 sits).
    expect on CIXH2020:00 (the NVMe port), at ~0.2 s: "nvme hand-off (scan): ... LTSSM 16 (L0)" then "firmware's
    controller shut down in N ms". The NIC ports: "(scan)" lines ending in "skipped, bus ... class 0200..". There are
    no "(probe)" lines any more (that pass was removed after it aborted once on a NIC port).
  The NVMe must still come up normally (nvme enabling, HMB, root mounted).
  Counters around one sky1 -> sky1 reboot and 5 more: unsafe_shutdowns must stay UNCHANGED.
  A/B one boot with EXTRA_CMDLINE=sky1_pcie_nvme_handoff=0: unsafe +1 again.
  If it panics at ~0.2 s (SError in sky1_pcie_early_nvme_handoff): send the serial log; the one-shot falls back.

## 2. Forced retry (deterministic, one boot)
  sudo EXTRA_CMDLINE=sky1_nvme_retry=test KERNEL_TRACK=7 WORK=<build dir> scripts/install.sh arm acpi ; sudo reboot
PASS: serial shows "sky1-nvme-retry: TEST: unbinding 0000:c1:00.0", then "attempt 1 of 2: binding", "recovered",
root mounts, login works, cat /sys/module/nvme_core/parameters/admin_timeout = 60. Next reboot returns to the default.
  Since the watcher change: "recovered" comes within ~2 s of "TEST: unbinding" and root mounts right after, not
  after the 180 s root delay (first 6.18 run, before the change, waited the full 180 s).

## 3. Warm-reboot cycle with the PR
  sudo tools/reboot-cycle.sh start 50 150 clean
(150 s matches the failed case; ~3.3 min per reboot, ~2.8 h.) A FALLBACK stops the cycle: save the serial log,
install.sh default, restart with the remaining count.
Per run record: reboots done, FALLBACK count, and every boot with "sky1-nvme-retry:" lines (= a caught hang):
which attempt recovered (1 = plain re-probe, 2 = FLR + HMB off), boot time, and excerpt (a) for its previous boot.
PASS: 0 FALLBACK caused by a missing NVMe, 0 slow starts (gap > 5 s), unsafe_shutdowns unchanged over the run.
A caught hang that recovered is not a fail of the retry, but it means the hand-off did not fix the cause: report it.

## 4. Same on 6.18
KERNEL_TRACK=6.18 build/stage/default, check post/0050 as in 1 (same paths), then steps 2 and 3.
Tells us whether 6.18 has the hang at all.

Expected rate ~1 in 40, so 50 reboots per kernel will catch about one hang each; zero hangs in 100 is possible
(p ~ 0.08) and is not proof the hang is gone. Step 2 is what proves the retry works.
