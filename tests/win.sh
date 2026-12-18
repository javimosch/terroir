#!/bin/sh
# Checks the Windows build (terroir.exe) under wine: ./tests/win.sh [terroir.exe] [linux-terroir]
# The same seed must give byte-identical worlds on both platforms. Needs wine64 and ./build.sh --windows done; skips (exit 0) without wine.
cd "$(dirname "$0")/.."
X=$(cd "$(dirname "${1:-terroir.exe}")" && pwd)/$(basename "${1:-terroir.exe}")
L=$(cd "$(dirname "${2:-terroir}")" && pwd)/$(basename "${2:-terroir}")
command -v wine64 >/dev/null || { echo "skip: no wine64"; exit 0; }
[ -f "$X" ] || { echo "no $X: run ./build.sh --windows"; exit 1; }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; cd "$T"
export WINEPREFIX="$T/prefix" WINEDEBUG=-all TERROIR_TELEMETRY=0 WINEDLLOVERRIDES="mscoree,mshtml="
fail=0
ok() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
w() { wine64 "$X" "$@"; }
ok "version" 'w version | grep -q "\"tool\":\"terroir\""'
ok "help-json parses" 'w help-json | python3 -c "import json,sys; json.load(sys.stdin)"'
ok "an unknown command is a typed error (exit 80)" 'w nonsense >o 2>&1; [ $? = 80 ] && grep -q invalid_arguments o'
"$L" gen --archetype steppe --seed 5 --size 14 --iterations 20 --out lin >/dev/null
ok "gen runs" 'w gen --archetype steppe --seed 5 --size 14 --iterations 20 --out win >/dev/null'
ok "the world is byte-identical to the Linux one (every file)" '[ "$(cd lin && find . -type f | sort | xargs sha256sum)" = "$(cd win && find . -type f | sort | xargs sha256sum)" ]'
ok "names are byte-identical too (rerun on the Windows world)" 'w names win >/dev/null && cmp -s lin/vectors/names.json win/vectors/names.json'
ok "pack and unpack round-trip byte for byte" 'w pack win --out w.trk >/dev/null && w unpack w.trk --out back >/dev/null && [ "$(cd win && find . -type f | sort | xargs sha256sum)" = "$(cd back && find . -type f | sort | xargs sha256sum)" ]'
ok "export writes tiles" 'w export win --out ex >/dev/null && [ -d ex/heightmaps ]'
ok "look --settlement draws a PNG" 'w look win --settlement town --size 300 --out c.png >/dev/null && [ -s c.png ]'
ok "install copies the exe, reinstall replaces it, uninstall removes it" 'w install --prefix "C:\\tinst\\bin" >/dev/null 2>&1 && cmp -s "$X" prefix/drive_c/tinst/bin/terroir.exe && w install --prefix "C:\\tinst\\bin" >/dev/null 2>&1 && w uninstall --prefix "C:\\tinst\\bin" | grep -q "\"removed\":true" && [ ! -f prefix/drive_c/tinst/bin/terroir.exe ]'
ok "install refuses unknown arguments" 'w install --bogus >o 2>&1; [ $? = 80 ]'
ok "update --check answers (up to date, behind, or a clean typed error)" 'w update --check >o 2>&1; grep -q "\"ok\"" o'
ok "telemetry stays off on Windows and says why" 'w telemetry | grep -q "\"enabled\":false"'
exit $fail
