#!/bin/sh
# builds the static binary, tests it and publishes the release of the version it reports to the public repo
# NOTES="..." ./release.sh      
set -e
cd "$(dirname "$0")"
./build.sh --static >/dev/null 2>&1
strip terroir
file terroir | grep -q 'statically linked'
tests/cli.sh
# the Windows exe: cross-compiled, then checked under wine (byte-identical worlds, install, pack...). NO_WINDOWS=1 skips it (and the release then has no Windows asset)
if [ -z "$NO_WINDOWS" ]; then
  MACHIN_WIN_OPENSSL=$(tools/fetch-win-openssl.sh) ./build.sh --windows >/dev/null 2>&1
  [ -f terroir.exe ]
  tests/win.sh terroir.exe terroir
fi
V=$(./terroir version | grep -oE '[0-9]+\.[0-9]+\.[0-9]+')
[ -z "$(git status --porcelain)" ] || { echo "commit first" >&2; exit 1; }
d=$(mktemp -d)
cp terroir "$d/terroir-linux-x86_64"

(cd "$d" && sha256sum terroir-linux-x86_64 > terroir-linux-x86_64.sha256)
ASSETS="$d/terroir-linux-x86_64 $d/terroir-linux-x86_64.sha256"
if [ -z "$NO_WINDOWS" ]; then
  cp terroir.exe "$d/terroir-windows-x86_64.exe"
  (cd "$d" && sha256sum terroir-windows-x86_64.exe > terroir-windows-x86_64.exe.sha256)
  ASSETS="$ASSETS $d/terroir-windows-x86_64.exe $d/terroir-windows-x86_64.exe.sha256"
fi
git push -q
gh release create "v$V" $ASSETS \
  --repo javimosch/terroir --title "terroir $V" \
  --notes "${NOTES:-}Static linux-x86_64 binary and a Windows x86-64 exe (tested under wine only), MIT licence."
rm -rf "$d"
