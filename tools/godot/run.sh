#!/bin/sh
# run.sh WORLD [terroir_reader.gd options]: opens a window (or --shot FILE for one picture). GODOT=path to Godot 4 (found on PATH by default)
cd "$(dirname "$0")"
GODOT=${GODOT:-$(command -v godot || command -v godot4)}
[ -n "$GODOT" ] || { echo "Godot 4 not found: set GODOT=/path/to/godot" >&2; exit 1; }
W=$(cd "$1" && pwd); shift
exec "$GODOT" --path "$PWD" --rendering-method gl_compatibility --resolution 1280x720 -s terroir_reader.gd -- "$W" "$@"
