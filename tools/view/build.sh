#!/usr/bin/env bash
# Builds terroir-view (needs machin, a C compiler, OpenGL and X11 libraries). Vendors raylib's prebuilt static release into vendor/ when there is no system raylib.
set -euo pipefail
cd "$(dirname "$0")"
MACHIN="${MACHIN:-machin}"
RL_VER=5.0
RL_TAR="raylib-${RL_VER}_linux_amd64"
RL_DIR="vendor/${RL_TAR}"
if [ ! -f "${RL_DIR}/lib/libraylib.a" ]; then
    echo "vendoring raylib ${RL_VER} (prebuilt static release)..."
    mkdir -p vendor
    curl -fsSL "https://github.com/raysan5/raylib/releases/download/${RL_VER}/${RL_TAR}.tar.gz" | tar xz -C vendor
fi
INC="$PWD/${RL_DIR}/include"; LIB="$PWD/${RL_DIR}/lib"
tmp="$(mktemp)"
"$MACHIN" encode view.src | sed "s#header \"raylib.h\"#cflags \"-I${INC} -L${LIB}\" header \"raylib.h\"#; s#link \"raylib\"#link \":libraylib.a\"#" > "$tmp"
mv "$tmp" view.mfl
"$MACHIN" build view.mfl -o terroir-view
echo "built ./terroir-view"
