# Kernel 6.18 track: frozen at 6.18.66

As of 2026-12-07 the 6.18 track gets no more updates. Releases keep shipping **6.18.66** with the patches it has
today (`patches/6.18.66/`), and `KERNEL_TRACK=6.18` still builds and installs it. New fixes go to the kernel 7 track
only. Armbian is expected to drop its 6.18 `current` kernel for this board at the end of the year, once 7.3 is
announced as LTS.

If you stay on 6.18, the list below says which later fixes would apply to it but are not carried. Each entry names
the kernel 7 patch to port.

## Fixes that would apply to 6.18 but are not carried

| Fix | Kernel 7 patch | What it fixes on 6.18 |
|---|---|---|
| Upstream stable bump to 6.18.67 | (kernel.org) | The usual stable fixes after 6.18.66 |
| Watchdog state restored at resume | 7.3 `0143` | After a suspend and resume the firmware has changed the SBSA watchdog's offset and state; a reboot then skips the NVMe shutdown (an unsafe shutdown on the SSD) |

Fixes outside the kernel (`scripts/install.sh`, systemd drop-ins and tools) still apply to both tracks.
