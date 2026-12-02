#!/bin/bash
# Headless GPU checks for a Sky1 test boot (panthor + Mesa panvk/panfrost).
# Needs: mesa-vulkan-drivers mesa-utils vulkan-tools glmark2-es2-drm vkmark (install on Armbian).
# Run it as your user: the GPU tests run as you, and only the kernel log is read through sudo (Armbian restricts
# dmesg to root). Without root for that part the report says so and the script exits 1; it used to print an
# empty "GPU-related kernel errors" section, which read as "no errors".
# Writes everything to ~/sky1-gpu-test.txt (/var/log/sky1-gpu-test.txt when run as root) as well as stdout.
set -u
if [ "$(id -u)" = 0 ]; then OUT=${OUT:-/var/log/sky1-gpu-test.txt}; else OUT=${OUT:-$HOME/sky1-gpu-test.txt}; fi
# kdmesg <dmesg options>: the kernel log, as root if it takes that; status 1 when it cannot be read at all
kdmesg() { dmesg "$@" 2>/dev/null || sudo dmesg "$@" 2>/dev/null; }
KLOG=1
if ! kdmesg >/dev/null; then
  KLOG=0
  echo "gpu-test: the kernel log is not readable as $(id -un) and sudo did not work." >&2
  echo "  The GPU tests still run, but kernel errors are NOT checked: run 'sudo -v' first, or run this with sudo." >&2
fi
noklog() { echo "NOT CHECKED: the kernel log needs root (sudo dmesg). This is not a clean result."; }
{
  echo "== $(date -Is) kernel $(uname -r)"; cat /proc/cmdline
  echo "== panthor"; if [ $KLOG = 1 ]; then kdmesg | grep -i panthor | head -20; else noklog; fi
  echo "== nodes"; ls -la /dev/dri
  echo "== Vulkan"; timeout 60 vulkaninfo --summary 2>&1 | grep -E 'deviceName|driverName|driverInfo|apiVersion|conformanceVersion|ERROR' | head -20
  echo "== EGL/GLES (surfaceless)"; timeout 60 eglinfo -B -p surfaceless 2>&1 | grep -E 'renderer|version string|Error' | head
  echo "== glmark2-es2-drm off-screen"; timeout 600 glmark2-es2-drm --off-screen 2>&1 | grep -E 'GL_RENDERER|GL_VERSION|Score|Error|error' | head -20
  echo "== vkmark headless"; timeout 600 vkmark --winsys headless 2>&1 | grep -E 'Vendor|Device|Score|Error|error' | head -20
  echo "== GPU-related kernel errors"
  if [ $KLOG = 1 ]; then
    E=$(kdmesg --level=err,crit,alert,emerg | grep -iE 'panthor|gpu|mali|drm' | grep -v trilin | head -20)
    if [ -n "$E" ]; then echo "$E"; else echo "none"; fi
  else noklog; fi
  echo "== end $(date -Is)"
} 2>&1 | tee "$OUT" || echo "gpu-test: could not write $OUT (the report above is complete)" >&2
[ $KLOG = 1 ]
