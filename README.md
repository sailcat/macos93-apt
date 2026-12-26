# Mac OS 9.3 G4 Edition: package repository

The signed apt repository for Mac OS 9.3 G4 Edition, a Debian powerpc desktop for
PowerPC G4 Macs. It holds only the project's own packages; Software Update installs from
here. Not affiliated with or endorsed by Apple.

| Package | What |
|---|---|
| `macos93` | the 9.3 desktop: Finder, menu bar extras, Control Panels, theme, sounds |
| `macos93-keyring` | the signing key and this apt source |
| `radeon-g4` | keeps the kernel and the patched radeon module together |
| `radeon-g4-modules-7.3.6+deb14-powerpc` | Linux's radeon driver, patched for AGP on the eMac G4 (GPL-2.0) |

## Using it

```
Types: deb
URIs: https://sailcat.github.io/macos93-apt/
Suites: 9.3
Components: main
Architectures: powerpc
Signed-By: /usr/share/keyrings/macos93-archive-keyring.gpg
```

The key is `macos93-archive-keyring.gpg` here, fingerprint
`3BA4 4BDB E6D8 4DE0 A6D2  D15F 5827 CD20 1056 9A39`.

## Source

The radeon module is Linux's `drivers/gpu/drm/radeon` (GPL-2.0) from Debian's
`linux_7.3.6.orig.tar.xz` (SHA-1 22c57381b34d7747cf7d1f1fe237e32aec187a8d, from
`https://snapshot.debian.org/file/22c57381b34d7747cf7d1f1fe237e32aec187a8d`), with the
patches in `source/radeon-kmod/` applied in order. `build-radeon-kmod.sh` there is the
exact build, and `package-radeon-kmod.sh` makes the package.
