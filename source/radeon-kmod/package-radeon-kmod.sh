#!/bin/bash
# package-radeon-kmod.sh: wrap the radeon module that build-radeon-kmod.sh built
# (work/kmod/out/radeon-g4.ko, patches/radeon-kmod 0001 to the last) in a .deb
# for the image and the overlay repository.
#
#   tools/g4-overlay/package-radeon-kmod.sh [7.3.6|7.3.10]     (KMOD_WORK as there)
#
# Result: work/kmod/out/radeon-g4-modules-<kernel>_<N>_powerpc.deb, N being the
# number of the last patch (7 for 0007), and a copy in tools/guest/emac/ for the
# image (setup-93.sh installs it on the eMac). Built with dpkg-deb, no chroot.
# 7.3.10: the package stays in work/kmod/out-7.3.10/; the image keeps 7.3.6's.
#
# The package, for exactly one Debian kernel (it depends on that linux-image):
#   /usr/lib/modules/<kernel>/updates/radeon.ko   preferred by depmod over Debian's
#       module, which stays where it is; removing the package puts Debian's back
#   /usr/lib/modprobe.d/radeon-g4.conf            TTM's DMA32 page limit (192 MB),
#       which AGP with all 2 GB needs; a file of the same name in /etc/modprobe.d
#       replaces it, as usual
# Its scripts run depmod and rebuild that kernel's initramfs (radeon loads early).
# Everything else is the module's own defaults: AGP 4x on the eMac (PowerMac6,4,
# RV280), AGP 1x on the Mac mini G4 (PowerMac10,2, RV280; from 0009), and on both
# agp_bind_idle 2 (quiesce the GPU before every GART change) and lockup_reset 0. A newer Debian kernel boots Debian's own radeon (PCI, safe)
# until the module is rebuilt for it. docs/research/agp-lockup.md has the why.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../.." && pwd)
V=${1:-7.3.6}
K=$V+deb14-powerpc               # as in build-radeon-kmod.sh
W=${KMOD_WORK:-$repo/work/kmod}
# one modprobe.d name per kernel, so that two kernels' packages can be installed
# together; both sort before /etc/modprobe.d/radeon-g4.conf's, whose value wins
if [ "$V" = 7.3.6 ]; then out=$W/out; conf=radeon-g4.conf
else out=$W/out-$V; conf=radeon-g4-$V.conf; fi
ko=$out/radeon-g4.ko
[ -f "$ko" ] || { echo "No $ko: run build-radeon-kmod.sh first" >&2; exit 1; }

last=$(ls "$here"/patches/radeon-kmod/*.patch | sed -n 's|.*/\([0-9]*\)-[^/]*$|\1|p' | sort | tail -1)
ver=$((10#$last))
pkg=radeon-g4-modules-$K
deb=$out/${pkg}_${ver}_powerpc.deb

# the module must be the one for that kernel (vermagic is plain text in the .ko)
vm=$(strings "$ko" | grep -m1 "^vermagic=") || true
[ "${vm%% *}" = "vermagic=$K" ] ||
    { echo "$ko is not built for $K" >&2; exit 1; }

d=$W/deb
rm -rf "$d"
install -d "$d/DEBIAN" "$d/usr/lib/modules/$K/updates" "$d/usr/lib/modprobe.d" \
    "$d/usr/share/doc/$pkg"
install -m 644 "$ko" "$d/usr/lib/modules/$K/updates/radeon.ko"
cat > "$d/usr/lib/modprobe.d/$conf" <<'EOF'
# Mac OS 9.3-G4 (radeon-g4-modules): radeon under AGP with all of the eMac's 2 GB keeps
# its AGP pages in low memory; this caps TTM's low-memory (DMA32) pool at 192 MB.
# Copy to /etc/modprobe.d/radeon-g4.conf to change it, then update-initramfs -u.
# PCI instead of AGP: add "options radeon agpmode=-1" there.
options ttm dma32_pages_limit=49152
EOF
{
    echo "Our patched radeon module for $K (Debian's linux_${K%%+*} radeon driver plus:)"
    for p in "$here"/patches/radeon-kmod/*.patch; do echo "  $(basename "$p")"; done
    echo "Built by tools/g4-overlay/build-radeon-kmod.sh, packaged by package-radeon-kmod.sh."
    echo "radeon.ko sha256 $(sha256sum "$ko" | cut -d' ' -f1)"
} > "$d/usr/share/doc/$pkg/README"

for s in postinst postrm; do
    cat > "$d/DEBIAN/$s" <<EOF
#!/bin/sh
set -e
# depmod sees (or forgets) updates/radeon.ko; the initramfs carries radeon and its options
case "\$1" in
configure|remove|purge|abort-install|abort-upgrade)
    if [ -d /usr/lib/modules/$K/kernel ]; then
        depmod -a $K
        if [ -e /boot/initrd.img-$K ] && command -v update-initramfs >/dev/null; then
            update-initramfs -u -k $K
        fi
    fi ;;
esac
exit 0
EOF
    chmod 755 "$d/DEBIAN/$s"
done
size=$(du -sk "$d/usr" | cut -f1)
cat > "$d/DEBIAN/control" <<EOF
Package: $pkg
Version: $ver
Architecture: powerpc
Maintainer: Mac OS 9.3-G4 <noreply@localhost>
Depends: linux-image-$K, kmod, initramfs-tools
Section: kernel
Priority: optional
Installed-Size: $size
Description: radeon module for the eMac's and Mac mini's Radeon 9200 under AGP ($K)
 Debian's radeon driver with patches 0001-$last of Mac OS 9.3-G4: AGP pages in low
 memory, no dcbz on uncached AGP memory, AGP 4x on the eMac and 1x on the Mac mini
 (PowerMac10,2), and the GPU quiesced before every GART change (UniNorth locks the GPU otherwise). Installs to
 updates/, so Debian's module is back once this package is removed.
EOF
fakeroot dpkg-deb --build -Zxz "$d" "$deb" >/dev/null
rm -rf "$d"
dpkg-deb -I "$deb" | sed -n 's/^ \(Package\|Version\|Depends\):/  \1:/p'
dpkg-deb -c "$deb" | awk '{print "  " $6}'
sha256sum "$deb"
# the image's copy: tools/guest/emac/ goes onto the installer disc, and setup-93.sh
# installs it on the eMac (git-ignored there); update-repo.sh publishes it too
[ "$V" = 7.3.6 ] || exit 0
rm -f "$repo"/tools/guest/emac/radeon-g4-modules-*.deb
cp "$deb" "$repo/tools/guest/emac/"
echo "copied to tools/guest/emac/"
