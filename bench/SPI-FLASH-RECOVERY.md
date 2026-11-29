# Recovering a bricked SPI flash

The board's firmware (UEFI and everything else in `bios_v1.0.bin`) lives in a single SPI NOR flash. There is **one
copy and no recovery mode**: if a flash goes wrong, or an image does not boot, the board will not reach the UEFI
Shell, and `FlashUpdate.efi` cannot be used again. The only way back is to reprogram the chip from outside.
**This procedure has not been tried on this board.** It is written down before anyone needs it.

## The chip

| | |
|---|---|
| Part | Winbond W25Q64JW family (64 Mbit, 8 MiB) |
| Supply | **1.8 V** |
| Package | SOIC-8, 208 mil |
| Schematic | `JSPI1`, page 31 |
| Where | top side, above the SoC, in line with the HDMI connector |

## What you need

- A CH341A USB programmer **and a 1.8 V adapter** for it. The plain CH341A drives 3.3 V (many drive 5 V on the
  data lines), which can destroy a 1.8 V flash. Never connect it to this chip without the adapter.
- A SOIC-8 test clip (208 mil), or a hot-air station to lift the chip.
- `flashrom` on a PC.
- A good image. The best is a full dump of this board's own flash, made while it still worked (see below).

## Before you need it: keep a dump

Once the programmer and adapter are on hand, make a full read of a working board and keep it with the firmware
files. Read it twice and compare, so a bad clip contact doesn't give you a corrupt "backup":

```
flashrom -p ch341a_spi -r dump1.bin
flashrom -p ch341a_spi -r dump2.bin
cmp dump1.bin dump2.bin && sha256sum dump1.bin
```

The dump should be 8 MiB (8388608 bytes). It is not yet confirmed that Orange Pi's `bios_v1.0.bin` is a raw,
full-chip image that can be written as is; compare its size and contents with a dump before relying on it.

## Recovering

1. Unplug the board's power supply completely. Never clip onto the chip with the board powered.
2. Fit the 1.8 V adapter to the CH341A, then the clip to the chip, pin 1 to pin 1 (the dot on the chip).
3. Plug the programmer into the PC and check that flashrom detects the chip: `flashrom -p ch341a_spi`. If it is
   not found, re-seat the clip. With the clip on a powered-off board, the programmer may also be powering the SoC
   through the chip's supply pin; if detection is unreliable, lifting the chip is the fallback.
4. Write the image and let flashrom verify it: `flashrom -p ch341a_spi -w dump1.bin`.
5. Remove the clip, reconnect power and press the power button.

## Before risky firmware tests

Any test of an unofficial firmware image, such as a community build, waits until the programmer and 1.8 V adapter
are on hand and a verified dump of the current flash exists.
