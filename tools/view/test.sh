#!/usr/bin/env bash
# Builds terroir-view, makes a small world and checks the viewer on a private virtual display (Xvfb): a rendered frame that is not blank, and every key, the wheel
# and the mouse driven by real X input (test_controls.py). Needs Xvfb, python3 with python-xlib and Pillow, and ../../terroir built. Never touches your display.
set -euo pipefail
cd "$(dirname "$0")"
./build.sh >/dev/null
W=$(mktemp -d)
trap 'rm -rf "$W"' EXIT
TERROIR_TELEMETRY=0 ../../terroir gen --archetype steppe --size 20 --iterations 20 --out "$W/w" >/dev/null
CAM=$(python3 -c "
import json
s=json.load(open('$W/w/vectors/settlements.json'))['settlements'][0]
print('%d,%d,400,180,-20' % (s['x'], s['y'] + 1500))")
(cd "$W" && xvfb-run -a -s "-screen 0 1280x720x24" "$OLDPWD/terroir-view" "$W/w" --size 1280x720 --cam "$CAM" --shot frame.png >/dev/null 2>&1)
python3 - "$W/frame.png" <<'P'
import sys
from PIL import Image, ImageStat
im = Image.open(sys.argv[1]).convert("RGB")
assert im.size == (1280, 720), im.size
sd = max(ImageStat.Stat(im).stddev)
assert sd > 20, "frame looks blank (stddev %.1f)" % sd
top = im.crop((0, 60, 1280, 200)); low = im.crop((0, 400, 1280, 700))
assert abs(ImageStat.Stat(top).mean[2] - ImageStat.Stat(low).mean[2]) > 10, "sky and ground look the same"
print("ok   a 1280x720 frame renders, not blank (stddev %.0f)" % sd)
P
python3 test_controls.py "$W/w"
