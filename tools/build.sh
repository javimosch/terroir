#!/bin/sh
# ./tools/build.sh   builds the dev tools in this folder into tools/bin/
set -e
cd "$(dirname "$0")"
mkdir -p bin
for n in ${@:-fit}; do
    machin encode $n.src > bin/$n.mfl
    machin build bin/$n.mfl -o bin/$n
done
