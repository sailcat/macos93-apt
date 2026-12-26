#!/bin/bash
# build-radeon-kmod.sh: build Debian's radeon.ko with our patches
# (tools/g4-overlay/patches/radeon-kmod/), for one Debian kernel.
#
#   tools/g4-overlay/build-radeon-kmod.sh [7.3.6|7.3.10]     (default 7.3.6, the eMac's)
#
# KMOD_WORK=<dir> uses another work/kmod (a worktree has none of its own).
#
# Not a Debian package: one module, built out of tree against Debian's own
# linux-headers-7.3.6+deb14-powerpc, natively under qemu-user in a powerpc root
# made by mmdebstrap (work/kmod/kbuild-root.tar, with the headers and their
# compiler). The source is Debian's linux_7.3.6 orig tarball (no Debian patch
# touches drivers/gpu/drm/radeon), checked by SHA-1 from snapshot.debian.org.
# 7.3.10 (the Mac mini's) starts from the same root and unpacks that kernel's
# headers, kbuild and compiler over it: the .debs in work/kmod/src/7.3.10/debs/,
# from Debian ports, checked by the SHA-256 list below.
#
# Result: work/kmod/out/radeon.ko (7.3.10: work/kmod/out-7.3.10/, with a root,
# log and output of its own, so 7.3.6's stay). On the eMac it goes to
# /lib/modules/7.3.6+deb14-powerpc/updates/ (depmod -a): Debian's module stays
# where it is, and removing ours plus depmod puts Debian's back.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../.." && pwd)
V=${1:-7.3.6}
K=$V+deb14-powerpc
W=${KMOD_WORK:-$repo/work/kmod}
src=$W/src
case $V in
7.3.6)  sha1=22c57381b34d7747cf7d1f1fe237e32aec187a8d
        root=$W/kbuild-root; out=$W/out; log=$W/build.log; debs= ;;
7.3.10) sha1=3df4f61c29f40c0baa777ba6e20d9d07e0f511b4
        root=$W/kbuild-root-$V; out=$W/out-$V; log=$W/build-$V.log; debs=$src/$V/debs ;;
*)      echo "No source checksum here for $V" >&2; exit 1 ;;
esac
[ -f "$W/kbuild-root.tar" ] || { echo "No $W/kbuild-root.tar (see the TODO's AGP notes for the mmdebstrap line)" >&2; exit 1; }

# the source
mkdir -p "$src"
get() { # sha1 name
    [ -f "$src/$2" ] || curl -sSf -o "$src/$2" "https://snapshot.debian.org/file/$1"
    echo "$1  $src/$2" | sha1sum -c --quiet
}
get $sha1 linux_$V.orig.tar.xz

# a fresh root and a fresh, patched radeon tree in it
rm -rf "$root"; mkdir -p "$root"
# (no device nodes or other owners without root: /dev is bound in at build time)
tar -xf "$W/kbuild-root.tar" -C "$root" --no-same-owner --exclude='./dev/*'
if [ -n "$debs" ]; then # 7.3.10-1's, and the compiler it was built with (gcc-16 16.2.0-9)
    (cd "$debs" && sha256sum -c --quiet) <<'EOF'
6859cbc1ccf7a3fe1c51e2e146fa9434b125cd379af64907e70752077c8f5da8  common.deb
35a4e5c162f7cec74c5220b6a0b4c8bc12c95133d3f6bce0dc41b8a8f5c76467  headers.deb
345bf32227052e4748af4ef75bf2471be6f0c5a38365d18a6b43abf7c7d47244  kbuild.deb
0998262b47af159635a740c7d650c724e88495b4c0638b05daa4f5e1b011f228  gcc-16-base_16.2.0-9_powerpc.deb
1298d4b23b5164a9ab181390af1bbbb34d43f88578d27b92070bdaf988a759ac  cpp-16_16.2.0-9_powerpc.deb
8731bda22f36f94405516167a4f306c443e6e23845f86e73261945649800c485  cpp-16-powerpc-linux-gnu_16.2.0-9_powerpc.deb
20d56d79a4d3f6f13cd97c0663a890f409059acdcbb97121305ed1757f9550be  gcc-16_16.2.0-9_powerpc.deb
63c340b8f808079ff6a6cea61f5e4e09c6e00ffa6c28cbc4bf648984095bcc00  gcc-16-powerpc-linux-gnu_16.2.0-9_powerpc.deb
ff9e0edcf3670620bcab84bcf98afcdda71f12cc9964148c18e142dacf588552  libgcc-16-dev_16.2.0-9_powerpc.deb
EOF
    for d in "$debs"/*.deb; do dpkg-deb --fsys-tarfile "$d" | tar -x -C "$root" --no-same-owner --keep-directory-symlink; done
fi
mkdir -p "$root/build"
tar -xJf "$src/linux_$V.orig.tar.xz" -C "$root/build" --strip-components=4 \
    linux-$V/drivers/gpu/drm/radeon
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
    2>&1 | tee "$log" | grep -E "error|warning: |CC \[M\]|LD \[M\]" | tail -20

mkdir -p "$out"
cp "$root/build/radeon/radeon.ko" "$out/radeon.ko"
file "$out/radeon.ko"
unshare -Urm sh -c 'mount --rbind /dev "$1/dev" && exec chroot "$1" /sbin/modinfo /build/radeon/radeon.ko' _ "$root" | grep -E "^(vermagic|depends|name)"

# the copy for the eMac, without debug info (Debian's is stripped too):
# scp it to ~/run/bench/radeon-g4.ko, then emac-sitting/radeon-kmod.sh install
cp "$out/radeon.ko" "$out/radeon-g4.ko"
unshare -Urm sh -c 'mount --bind "$2" "$1/mnt" && exec chroot "$1" strip --strip-debug /mnt/radeon-g4.ko' _ "$root" "$out"
sha256sum "$out/radeon-g4.ko"
