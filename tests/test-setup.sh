#!/bin/bash
# setup.sh: what --prebuilt needs (packages, disk, network) against a source build, and the firmware check.
# shellcheck disable=SC1091
. "$(dirname "$0")/lib.sh"
S=$SRC_REPO/scripts/setup.sh
W=$T/work; mkdir -p "$W"
# lib <prebuilt 0|1> <shell code>: run code with setup.sh's functions loaded, no step run
lib() { env SETUP_SH_LIB=1 PREBUILT="$1" KERNEL_TRACK=7 WORK="$W" bash -c ". '$S'; $2"; }

echo "-- packages"
pre=$(lib 1 apt_packages); src=$(lib 0 apt_packages)
for p in build-essential flex bison libssl-dev libelf-dev gnupg; do
  grep -qw -- "$p" <<<"$pre" && fail "--prebuilt installs build package $p" || pass "--prebuilt skips $p"
  grep -qw -- "$p" <<<"$src" && pass "source build installs $p" || fail "source build lacks $p"
done
for p in curl xz-utils zstd cpio kmod busybox file initramfs-tools device-tree-compiler mesa-vulkan-drivers mesa-utils vulkan-tools; do
  grep -qw -- "$p" <<<"$pre" && grep -qw -- "$p" <<<"$src" && pass "both install $p" || fail "$p missing from a package list"
done
# a board set up with --prebuilt must get the build tools before its first source build
lib 1 'done_mark packages'
expect_ok "packages done for --prebuilt after a --prebuilt run" lib 1 'is_done packages'
expect_fail "packages not done for a source build after a --prebuilt run" "." lib 0 'is_done packages || { echo notdone; exit 1; }'
lib 0 'done_mark packages'
expect_ok "packages done for a source build after a source run" lib 0 'is_done packages'
rm -f "$W"/.setup-*-packages; : > "$W/.setup-$(kv_of 7)-packages"
expect_fail "an empty marker from an older setup.sh runs packages again" "." lib 0 'is_done packages || { echo notdone; exit 1; }'

echo "-- disk and network"
[ "$(lib 1 min_free_gb)" = 3 ] && pass "--prebuilt needs 3 GB" || fail "--prebuilt disk need is $(lib 1 min_free_gb)"
[ "$(lib 0 min_free_gb)" = 20 ] && pass "source build needs 20 GB" || fail "source disk need is $(lib 0 min_free_gb)"
[ "$(lib 1 net_check_url)" = https://github.com ] && pass "--prebuilt checks github.com" || fail "--prebuilt checks $(lib 1 net_check_url)"
[ "$(lib 0 net_check_url)" = https://cdn.kernel.org ] && pass "source build checks cdn.kernel.org" || fail "source checks $(lib 0 net_check_url)"
grep -q 'df --output=avail -BG "$WORK"' "$S" && ! grep -q 'df .*"$HOME"' "$S" && pass "preflight checks free space where the kernel goes (\$WORK)" || fail "free space checked in \$HOME"
grep -q 'curl -fsI "$url"' "$S" && ! grep -q 'curl -fsI https://cdn.kernel.org' "$S" \
  && pass "preflight uses the checked host" || fail "preflight still checks a fixed host"

echo "-- firmware"
fw() { local r; r=$(lib 0 "firmware_state '$1' '$2'"); [ "$r" = "$3" ] && pass "firmware '$1' dated '$2' is $3" || fail "firmware '$1' dated '$2' is $r, not $3"; }
fw "v1.0_for_opi6_linux-W47M261118" "" tested
fw "v1.0_for_opi6_linux" 11/18/2026 tested
fw "v1.0_for_opi6_linux" 10/19/2026 other
fw "OPI6BiosV0.8_20260415" 04/15/2026 early
fw "v1.0_for_opi6_linux-W43M261019" "" other
fw "" "" other
grep -q 'is not 20261118' "$S" && pass "preflight warns on firmware other than 20261118" || fail "no warning for other firmware"
case "$(lib 0 mali_fw_package)" in armbian-firmware-full|linux-firmware) pass "Mali firmware package named" ;; *) fail "no Mali firmware package" ;; esac
grep -q 'sudo apt-get install $(mali_fw_package)' "$S" && pass "missing Mali firmware says what to install" || fail "no install hint for Mali firmware"

echo "-- user and NPU"
grep -q 'adduser <name> && usermod -aG sudo <name>, then log in' "$S" && pass "running as root says how to make a user" || fail "no user hint for root"
grep -q 'apt-get install -y -q $NPU_PKGS' "$S" && pass "setup.sh npu installs its build tools" || fail "npu relies on build tools a --prebuilt board lacks"

echo "-- loading the functions runs no step"
out=$(lib 1 'echo loaded' 2>&1)
[ "$out" = loaded ] && pass "SETUP_SH_LIB=1 only loads functions" || fail "loading ran something: $out"
done_testing
