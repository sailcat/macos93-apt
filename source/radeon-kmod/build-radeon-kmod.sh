#!/bin/bash
# build-radeon-kmod.sh: build Debian 7.3.6's radeon.ko with our patches
# (tools/g4-overlay/patches/radeon-kmod/), for the eMac's running kernel.
#
# Not a Debian package: one module, built out of tree against Debian's own
# linux-headers-7.3.6+deb14-powerpc, natively under qemu-user in a powerpc root
# made by mmdebstrap (work/kmod/kbuild-root.tar, with the headers and their
# compiler). The source is Debian's linux_7.3.6 orig tarball (no Debian patch
# touches drivers/gpu/drm/radeon), checked by SHA-1 from snapshot.debian.org.
#
# Result: work/kmod/out/radeon.ko. On the eMac it goes to
# /lib/modules/7.3.6+deb14-powerpc/updates/ (depmod -a): Debian's module stays
# where it is, and removing ours plus depmod puts Debian's back.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../.." && pwd)
K=7.3.6+deb14-powerpc
W=$repo/work/kmod
root=$W/kbuild-root
src=$W/src
[ -f "$W/kbuild-root.tar" ] || { echo "No $W/kbuild-root.tar (see the TODO's AGP notes for the mmdebstrap line)" >&2; exit 1; }

# the source
mkdir -p "$src"
get() { # sha1 name
    [ -f "$src/$2" ] || curl -sSf -o "$src/$2" "https://snapshot.debian.org/file/$1"
    echo "$1  $src/$2" | sha1sum -c --quiet
}
get 22c57381b34d7747cf7d1f1fe237e32aec187a8d linux_7.3.6.orig.tar.xz

# a fresh root and a fresh, patched radeon tree in it
rm -rf "$root"; mkdir -p "$root"
# (no device nodes or other owners without root: /dev is bound in at build time)
tar -xf "$W/kbuild-root.tar" -C "$root" --no-same-owner --exclude='./dev/*'
mkdir -p "$root/build"
tar -xJf "$src/linux_7.3.6.orig.tar.xz" -C "$root/build" --strip-components=4 \
    linux-7.3.6/drivers/gpu/drm/radeon
for p in "$here"/patches/radeon-kmod/*.patch; do
    patch -d "$root/build/radeon" -p5 --no-backup-if-mismatch < "$p"
done

# radeon_trace.h names itself as ../../drivers/gpu/drm/radeon/ from the headers'
# include/trace/, so give the headers tree that path
c=$root/usr/src/linux-headers-${K%-powerpc}-common
mkdir -p "$c/drivers/gpu/drm"; ln -sfn /build/radeon "$c/drivers/gpu/drm/radeon"

# build (native PowerPC under qemu-user binfmt; the host's LD_PRELOAD means nothing there)
unset LD_PRELOAD
unshare -Urm sh -c 'mount --rbind /dev "$1/dev" && shift && exec chroot "$@"' _ "$root" "$root" /bin/sh -c \
    "make -C /usr/src/linux-headers-$K M=/build/radeon -j$(nproc) modules" \
    2>&1 | tee "$W/build.log" | grep -E "error|warning: |CC \[M\]|LD \[M\]" | tail -20

mkdir -p "$W/out"
cp "$root/build/radeon/radeon.ko" "$W/out/radeon.ko"
file "$W/out/radeon.ko"
unshare -Urm sh -c 'mount --rbind /dev "$1/dev" && exec chroot "$1" /sbin/modinfo /build/radeon/radeon.ko' _ "$root" | grep -E "^(vermagic|depends|name)"

# the copy for the eMac, without debug info (Debian's is stripped too):
# scp it to ~/run/bench/radeon-g4.ko, then emac-sitting/radeon-kmod.sh install
cp "$W/out/radeon.ko" "$W/out/radeon-g4.ko"
unshare -Urm sh -c 'mount --bind "$2" "$1/mnt" && exec chroot "$1" strip --strip-debug /mnt/radeon-g4.ko' _ "$root" "$W/out"
sha256sum "$W/out/radeon-g4.ko"
