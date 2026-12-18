#!/bin/sh
# ./build.sh          builds ./terroir
# ./build.sh --static the release binary
set -e
cd "$(dirname "$0")"
machin encode src/telemetry.src src/update.src src/noise.src src/png.src src/terrain.src src/climate.src src/hydro.src src/settle.src src/names.src src/rts.src src/lots.src src/exp.src src/pack.src src/stats.src src/look.src src/main.src > terroir.mfl
machin build terroir.mfl -o terroir $1
