# .deb packages

Besides building the kernel (`scripts/setup.sh`) or unpacking the release tarball (`scripts/setup.sh --prebuilt`),
the kernel and the NPU library come as Debian packages that install with plain `apt`:

| Package | Contents | Conflicts with |
|---|---|---|
| `orangepi6-kernel-7` | Linux 7.3.11-sky1 (the default; see [KERNEL-7.md](KERNEL-7.md)): Image, non-Plus DTB, modules, the install scripts | `orangepi6-kernel-6.18` |
| `orangepi6-kernel-6.18` | Linux 6.18.71-sky1 (the LTS alternative, the longest tested) | `orangepi6-kernel-7` |
| `orangepi6-npu` | Arm China's open NPU library `libaipudrv` 4.1.0, its headers, `npu-run` (see [npu.md](npu.md)) | |

The build script stays: the packages are made from the same build, and `scripts/setup.sh` is still how to build the
kernel yourself.

## Install

On the Orange Pi 6 (non-Plus) running Armbian, download the packages from a release and install them. For
v2026.12.28 and the default kernel 7 (for the LTS kernel, take `orangepi6-kernel-6.18_6.18.71-2026.12.28-1_arm64.deb`):

```bash
mkdir -p ~/orangepi6-debs && cd ~/orangepi6-debs
u=https://github.com/jbuck2005/orangepi6/releases/download/v2026.12.28
curl -fL -O $u/SHA256SUMS -O $u/orangepi6-kernel-7_7.3.11-2026.12.28-1_arm64.deb -O $u/orangepi6-npu_4.1.0-2026.12.28-1_arm64.deb
sha256sum -c --ignore-missing SHA256SUMS
sudo apt install ./orangepi6-kernel-7_*_arm64.deb ./orangepi6-npu_*_arm64.deb
sudo reboot
orangepi6-check            # boot confirmed, panthor, Vulkan = panvk, GLES = Panfrost, NPU driver version
npu-run info               # optional: the NPU (your user must be in the render group, or use sudo: npu.md)
```

`apt` also pulls in the tools the install needs (initramfs-tools, GRUB, device-tree-compiler) and, as recommended
packages, Mesa's Vulkan driver and its test tools. The `sha256sum` line checks the files against the release's
`SHA256SUMS` first; don't install them if it reports anything but `OK`.

To switch tracks, install the other kernel package, from either kernel; apt removes the first one and the new one
becomes the default. Reboot afterwards. To go back to
Armbian's kernel only, boot it and run `sudo apt remove orangepi6-kernel-6.18` (or `-7`).

## What the kernel package does

The postinst runs the same steps as `setup.sh stage` and `setup.sh default`, from the package's own copy of this
repo's scripts in `/usr/share/orangepi6`:

- the kernel, DTB and `.config` go to `/boot/sky1/`, with an initramfs built from a private configuration
  (`/etc/sky1/initramfs-tools`), and the boot logger and boot report are installed;
- every check of `install.sh verify` runs; a failed check stops the install, and the GRUB default is not changed;
- "Sky1 (acpi)" becomes the GRUB default. Armbian's kernel stays entry 0, and GRUB boots it automatically if a sky1
  boot never comes up. To install without changing the default, put `SKY1_MAKE_DEFAULT=no` in
  `/etc/default/orangepi6-kernel` first.

### Commands after the install

The package's copy of `install.sh` needs to know where the packaged kernel is, so use the wrapper the package
installs (it sets that up; running `/usr/share/orangepi6/scripts/install.sh` directly does not work):

| | |
|---|---|
| `sudo orangepi6-install default` | make "Sky1 (acpi)" the GRUB default again, e.g. after a fallback to Armbian |
| `sudo orangepi6-install undefault` | make Armbian the default, keep the kernel installed |
| `sudo orangepi6-install arm acpi` | boot the sky1 kernel once (with `SKY1_MAKE_DEFAULT=no`); `disarm` undoes it |
| `sudo orangepi6-install verify` | run every install check again |
| `sudo orangepi6-install bootlog` | the early log of the last sky1 boot |
| `orangepi6-check` | after a reboot: boot confirmed, GPU, NPU driver |

Where INSTALL.md says `scripts/install.sh <command>` (with `WORK=...`), a packaged install uses
`sudo orangepi6-install <command>`.

Removing the package hands the default back to Armbian and empties `/boot/sky1`. If the GRUB default cannot be
handed back (`grub-mkconfig` fails), the removal stops and nothing is deleted, so the default entry never points at
a kernel that is gone (`SKY1_FORCE_REMOVE=1` removes it anyway). Removing the kernel that is
running works (that is how apt switches tracks), with a warning: reboot soon, since no module can be loaded until
then. Purging the last kernel package also
removes the boot logger and boot report.

### Why not `make bindeb-pkg`

The kernel's own `bindeb-pkg` target makes `linux-image-<release>` packages that install `/boot/vmlinuz-<release>`
and run the system's kernel hooks. On Armbian that makes `10_linux` add GRUB entries for the sky1 kernel next to
Armbian's, and builds its initramfs with Armbian's configuration: the setup this repo avoids (its first install did
exactly that; `install.sh disarm` still cleans up after it). These packages keep the `/boot/sky1` layout, the private initramfs and the
GRUB fallback that `setup.sh` uses.

### Living with Armbian's packages

The packages have their own names and never replace or depend on Armbian's kernel packages, so they don't change
what `apt upgrade` does to Armbian's kernel. If you hold Armbian's kernel or firmware packages (`apt-mark showhold`
lists them; I hold `linux-image-current-arm64`, `linux-dtb-current-arm64` and `armbian-firmware-full` on my board),
leave the holds as they are.

Versions are `<kernel>-<release tag>-<revision>`, e.g. `6.18.64-2026.11.23-1`, so a later release's package
upgrades an earlier one. While an upgrade runs, Armbian is the GRUB default: dpkg replaces the modules before the
new postinst puts the new kernel in `/boot/sky1`, and in between "Sky1 (acpi)" would boot the old kernel without its
modules. The old package's prerm makes Armbian the default (the upgrade stops if it cannot), and the new postinst
makes the new kernel the default once it is staged and checked, also with `SKY1_MAKE_DEFAULT=no` when the kernel it
replaced was the default. If the new postinst fails, Armbian stays the default until `sudo dpkg --configure -a`
succeeds. This needs the prerm of the version being upgraded to have it, so it applies from the upgrade after the
first package that carries it. An upgrade that keeps the same kernel release (a rebuild of 6.18.64) replaces the running kernel's modules:
reboot right after it. The revision is 1 for the first build of a tag; a rebuild of the
same tag with changed packaging takes `DEB_REVISION=2` (then 3, ...), so apt upgrades over the earlier build instead
of skipping it as "already the newest version".

## Making the packages

`scripts/package-release.sh <tag>` makes them with the other release assets, from the board's build, and lists them
in `SHA256SUMS`. Separately:

```bash
KERNEL_TRACK=7 scripts/package-deb.sh from-release v2026.12.28   # the kernel-7 package (the track must be named), from a published release tarball
KERNEL_TRACK=6.18 scripts/package-deb.sh from-release v2026.12.28
scripts/package-deb.sh kernel <tree> <tag>               # from a tree laid out like the release tarball
scripts/package-deb.sh npu <tag>                         # builds libaipudrv and npu-run; on the board (arm64)
```

`from-release` downloads from this repo's GitHub release for the tag; `RELEASE_URL=<folder>` takes the files from
another place (a mirror), as `setup.sh --prebuilt` does. `from-release` and `kernel` only repack files, so they run on any Linux machine with `dpkg-deb`; the result is
always an arm64 package. Output goes to `$WORK/release` unless an output directory is given.
