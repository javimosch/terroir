#!/bin/sh
# builds the static binary, tests it and publishes the release of the version it reports to the public repo
# NOTES="..." ./release.sh      
set -e
cd "$(dirname "$0")"
./build.sh --static >/dev/null 2>&1
strip terroir
file terroir | grep -q 'statically linked'
tests/cli.sh
V=$(./terroir version | grep -oE '[0-9]+\.[0-9]+\.[0-9]+')
[ -z "$(git status --porcelain)" ] || { echo "commit first" >&2; exit 1; }
d=$(mktemp -d)
cp terroir "$d/terroir-linux-x86_64"

(cd "$d" && sha256sum terroir-linux-x86_64 > terroir-linux-x86_64.sha256)
git push -q
gh release create "v$V" "$d/terroir-linux-x86_64" "$d/terroir-linux-x86_64.sha256" \
  --repo javimosch/terroir --title "terroir $V" \
  --notes "${NOTES:-}Static linux-x86_64 binary, MIT licence."
rm -rf "$d"
