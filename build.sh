#!/bin/sh
# ./build.sh            builds ./terroir
# ./build.sh --static   the Linux release binary
# ./build.sh --windows  builds ./terroir.exe (Windows x86-64, cross-compiled with zig). Needs MACHIN_WIN_OPENSSL, a mingw ucrt OpenSSL: tools/fetch-win-openssl.sh gets one
set -e
cd "$(dirname "$0")"
machin encode src/telemetry.src src/update.src src/noise.src src/png.src src/terrain.src src/dem.src src/climate.src src/hydro.src src/settle.src src/names.src src/rts.src src/lots.src src/exp.src src/pack.src src/stats.src src/look.src src/main.src > terroir.mfl
if [ "$1" = "--windows" ]; then
  [ -n "$MACHIN_WIN_OPENSSL" ] || { echo "set MACHIN_WIN_OPENSSL (tools/fetch-win-openssl.sh prints the path)" >&2; exit 1; }
  machin build terroir.mfl --target windows -o terroir.exe
else
  machin build terroir.mfl -o terroir $1
fi
