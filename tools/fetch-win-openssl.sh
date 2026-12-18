#!/bin/sh
# Fetches the mingw (ucrt) OpenSSL that machin's Windows target links, into ~/.cache/terroir/win-openssl, and prints the directory to use as MACHIN_WIN_OPENSSL.
# The package is msys2's, pinned by sha256 (the file is checked before it is unpacked); needs curl, zstd and tar.
set -e
PKG=mingw-w64-ucrt-x86_64-openssl-4.1.1-2-any.pkg.tar.zst
SUM=13573870b96706a91d1670f641aaf9828d471105a272f14ef01eba9c9d66dfaf
D="${TERROIR_CACHE:-$HOME/.cache/terroir}/win-openssl"
if [ ! -f "$D/ucrt64/lib/libssl.a" ]; then
  mkdir -p "$D/dl"
  curl -fsSL -o "$D/dl/$PKG" "https://repo.msys2.org/mingw/ucrt64/$PKG"
  echo "$SUM  $D/dl/$PKG" | sha256sum -c --quiet || { echo "checksum mismatch for $PKG: refusing to unpack it" >&2; rm -f "$D/dl/$PKG"; exit 1; }
  zstd -dc "$D/dl/$PKG" | tar -x -C "$D"
fi
echo "$D/ucrt64"
