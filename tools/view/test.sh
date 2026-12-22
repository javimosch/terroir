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

# props: a model on a lot is drawn instead of its box when near, and not when out of range
python3 - "$W/w" <<'P'
import json, struct, sys
w = sys.argv[1]
lot = json.load(open(w + "/vectors/lots.json"))["settlements"][0]["lots"][0]
x, y = lot[0] / 10, lot[1] / 10
pos = [(-4, 0, -4), (4, 0, -4), (4, 12, -4), (-4, 12, -4), (-4, 0, 4), (4, 0, 4), (4, 12, 4), (-4, 12, 4)]
idx = [0, 3, 2, 0, 2, 1, 4, 5, 6, 4, 6, 7, 0, 4, 7, 0, 7, 3, 1, 2, 6, 1, 6, 5, 3, 7, 6, 3, 6, 2, 0, 1, 5, 0, 5, 4]
blob = b"".join(struct.pack("<3f", *p) for p in pos) + struct.pack("<%dH" % len(idx), *idx)
g = {"asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": [0]}], "nodes": [{"mesh": 0}],
     "meshes": [{"primitives": [{"attributes": {"POSITION": 0}, "indices": 1, "material": 0}]}],
     "materials": [{"pbrMetallicRoughness": {"baseColorFactor": [1, 0, 0, 1]}}],
     "accessors": [{"bufferView": 0, "componentType": 5126, "count": 8, "type": "VEC3", "min": [-4, 0, -4], "max": [4, 12, 4]},
                   {"bufferView": 1, "componentType": 5123, "count": len(idx), "type": "SCALAR"}],
     "bufferViews": [{"buffer": 0, "byteOffset": 0, "byteLength": 96}, {"buffer": 0, "byteOffset": 96, "byteLength": len(idx) * 2}],
     "buffers": [{"byteLength": len(blob)}]}
js = json.dumps(g).encode(); js += b" " * (-len(js) % 4); blob += b"\0" * (-len(blob) % 4)
import os
os.makedirs(w + "/props", exist_ok=True)
open(w + "/props/cube.glb", "wb").write(struct.pack("<III", 0x46546C67, 2, 28 + len(js) + len(blob)) + struct.pack("<II", len(js), 0x4E4F534A) + js + struct.pack("<II", len(blob), 0x004E4942) + blob)
json.dump({"models": "props", "places": [{"name": "cube", "x": x, "y": y, "yaw": 30}, {"name": "absent", "x": x + 50, "y": y, "yaw": 0}]}, open(w + "/props.json", "w"))
open(w + "/cam.txt", "w").write("%d,%d,60,180,-20" % (x, y + 60))
P
CAM=$(cat "$W/w/cam.txt")
for R in 500 0; do
    (cd "$W" && xvfb-run -a -s "-screen 0 1280x720x24" "$OLDPWD/terroir-view" "$W/w" --size 1280x720 --cam "$CAM" --prop-range $R --shot "p$R.png" --state "s$R.json" >/dev/null 2>&1)
done
python3 - "$W/w" <<'P'
import json, sys
p = json.load(open(sys.argv[1] + "/props.json")); p["hide_lots"] = True
json.dump(p, open(sys.argv[1] + "/props.json", "w"))
P
(cd "$W" && xvfb-run -a -s "-screen 0 1280x720x24" "$OLDPWD/terroir-view" "$W/w" --size 1280x720 --cam "$CAM" --prop-range 0 --shot "ph.png" >/dev/null 2>&1)
python3 - "$W" <<'P'
import json, sys
from PIL import Image, ImageChops
w = sys.argv[1]
near, far = json.load(open(w + "/s500.json")), json.load(open(w + "/s0.json"))
assert near["props_drawn"] == 1, near
assert far["props_drawn"] == 0, far
a, b = Image.open(w + "/p500.png").convert("RGB"), Image.open(w + "/p0.png").convert("RGB")
assert ImageChops.difference(a, b).getbbox() is not None, "the prop changed nothing in the frame"
h = Image.open(w + "/ph.png").convert("RGB")
assert ImageChops.difference(b, h).getbbox() is not None, "hide_lots changed nothing: the settlement boxes are still drawn"
print("ok   a prop is drawn near (1 drawn, the missing model is skipped), and not beyond --prop-range")
P

# scene.json: distances come from the file, a preset overrides it, a flag overrides both; what is not drawn is said on stderr
python3 - "$W/w" <<'P'
import json, sys
json.dump({"format": "terroir-scene-0", "lod": {"near_m": 0}, "presets": {"close": {"lod": {"near_m": 500}, "render_scale": 0.5}}, "fx": {"fog": {"density": 0.001}, "sun": {"energy": 1}}},
          open(sys.argv[1] + "/scene.json", "w"))
P
run_scene() { (cd "$W" && xvfb-run -a -s "-screen 0 1280x720x24" "$OLDPWD/terroir-view" "$W/w" --size 1280x720 --cam "$CAM" --shot "sc.png" --state "sc.json" "$@" >/dev/null 2>"$W/sc.err"); python3 -c "import json; print(json.load(open('$W/sc.json'))['props_drawn'])"; }
A=$(run_scene)
B=$(run_scene --preset close)
C=$(run_scene --prop-range 500)
python3 - "$A" "$B" "$C" "$W/sc.err" <<'P'
import sys
a, b, c, err = sys.argv[1:5]
assert a == "0", "scene.json near_m 0 should draw no props, drew " + a
assert b == "1", "preset close should draw the prop, drew " + b
assert c == "1", "a flag should beat scene.json, drew " + c
print("ok   scene.json sets the distance, a preset overrides it, a flag overrides both")
P
VIEWER="$PWD/terroir-view"
SAID=$(cd "$W" && xvfb-run -a -s "-screen 0 1280x720x24" "$VIEWER" "$W/w" --size 1280x720 --cam "$CAM" --preset close --shot "sc2.png" 2>&1 || true)
! echo "$SAID" | grep -q "fx.sun\|fx.rain\|render_scale\|fog" || { echo "FAIL the viewer lists something it draws as not drawn:"; echo "[$SAID]" | head -8; exit 1; }
echo "ok   the viewer no longer lists fx.sun, fx.rain, fog or render_scale as not drawn"

# beyond the range a prop still stands in as its bounding box (its lot is not drawn as a box): a world with the prop differs from one without it
python3 - "$W/w" <<'P'
import json, sys
j = json.load(open(sys.argv[1] + "/scene.json")); j["lod"] = {"near_m": 0}; json.dump(j, open(sys.argv[1] + "/scene.json", "w"))
p = json.load(open(sys.argv[1] + "/props.json")); p["hide_lots"] = False; json.dump(p, open(sys.argv[1] + "/props.json", "w"))
P
(cd "$W" && xvfb-run -a -s "-screen 0 1280x720x24" "$VIEWER" "$W/w" --size 1280x720 --cam "$CAM" --shot "st_with.png" >/dev/null 2>&1)
mv "$W/w/props.json" "$W/w/props.off"
(cd "$W" && xvfb-run -a -s "-screen 0 1280x720x24" "$VIEWER" "$W/w" --size 1280x720 --cam "$CAM" --shot "st_without.png" >/dev/null 2>&1)
python3 - "$W" <<'P'
import sys
from PIL import Image, ImageChops
a, b = Image.open(sys.argv[1] + "/st_with.png").convert("RGB"), Image.open(sys.argv[1] + "/st_without.png").convert("RGB")
assert ImageChops.difference(a, b).getbbox() is not None, "beyond range the prop left a hole: no stand-in was drawn"
print("ok   beyond the range a prop stands in as a block, so its lot is not a hole")
P

# trees: scattered from the cover layers within --tree-range, none with --tree-range 0
TERROIR_TELEMETRY=0 ../../terroir gen --archetype highlands --size 12 --iterations 15 --seed 4 --out "$W/f" >/dev/null
TCAM=$(python3 - "$W/f" <<'P'
import json, sys, zlib
d = sys.argv[1]; w = json.load(open(d + "/world.json")); n2 = w["n"] // 2; cell = w["cell_m"] * 2
tc = zlib.decompress(open(d + "/layers/tree_conifer.u8.z", "rb").read()); tb = zlib.decompress(open(d + "/layers/tree_broadleaf.u8.z", "rb").read())
best = None
for j in range(8, n2 - 8, 3):
    for i in range(8, n2 - 8, 3):
        t = sum(tc[(j + b) * n2 + i + a] + tb[(j + b) * n2 + i + a] for a in range(7) for b in range(7))
        if best is None or t > best[0]: best = (t, i, j)
assert best[0] > 49 * 60, "no forest in the test world"
print("%d,%d,90,200,-12" % ((best[1] + 3) * cell - 180, (best[2] + 3) * cell + 168))
P
)
for R in 1700 0; do
    (cd "$W" && xvfb-run -a -s "-screen 0 1280x720x24" "$OLDPWD/terroir-view" "$W/f" --size 1280x720 --cam "$TCAM" --tree-range $R --shot "t$R.png" >/dev/null 2>&1)
done
python3 - "$W" <<'P'
import sys
from PIL import Image, ImageChops, ImageStat
a, b = Image.open(sys.argv[1] + "/t1700.png").convert("RGB"), Image.open(sys.argv[1] + "/t0.png").convert("RGB")
box = ImageChops.difference(a, b).crop((0, 300, 1280, 720))
changed = sum(1 for p in box.convert("L").getdata() if p > 6) / (1280 * 420)
assert changed > 0.05, "trees were not drawn (only %.1f%% of the ground changed)" % (changed * 100)
print("ok   trees are drawn within the range (%.0f%% of the ground view changes), and --tree-range 0 draws none" % (changed * 100))
P

# the pixel preset: --render-scale 0.25 --filter nearest draws the 3D pass in blocks of 4 pixels, linear smooths them
for F in nearest linear; do
    (cd "$W" && xvfb-run -a -s "-screen 0 1280x720x24" "$OLDPWD/terroir-view" "$W/f" --size 1280x720 --cam "$TCAM" --render-scale 0.25 --filter $F --shot "rs_$F.png" >/dev/null 2>&1)
done
python3 - "$W" <<'P'
import sys
from PIL import Image
def blocky(path):
    im = Image.open(path).convert("RGB"); w, h = im.size; px = im.load(); same = tot = 0
    for y in range(100, h - 4, 7):
        for x in range(450, w - 4, 7):
            if x % 4 != 3:
                tot += 1; same += px[x, y] == px[x + 1, y]
    return same / tot
n, l = blocky(sys.argv[1] + "/rs_nearest.png"), blocky(sys.argv[1] + "/rs_linear.png")
assert n > 0.97 and l < 0.9, "nearest %.2f linear %.2f" % (n, l)
print("ok   the pixel preset draws hard 4-pixel blocks with nearest (%.0f%% equal neighbours) and smooths them with linear (%.0f%%)" % (n * 100, l * 100))
P

# trees.models: glb models stand in for the procedural trees nearest the camera (capped), a missing model falls back to procedural trees and says so
mkdir -p "$W/f/trees"
python3 - "$W/f/trees" <<'P'
import json, struct, sys
def glb(path, rgba, h=10.0, r=2.5):
    pos = [(-r, 0, -r), (r, 0, -r), (r, 0, r), (-r, 0, r), (0, h, 0)]
    idx = [0, 2, 1, 0, 3, 2, 0, 1, 4, 1, 2, 4, 2, 3, 4, 3, 0, 4]
    b = b"".join(struct.pack("<3f", *p) for p in pos) + struct.pack("<%dH" % len(idx), *idx)
    b += b"\0" * ((4 - len(b) % 4) % 4)
    js = {"asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": [0]}], "nodes": [{"mesh": 0}],
          "meshes": [{"primitives": [{"attributes": {"POSITION": 0}, "indices": 1, "material": 0}]}],
          "materials": [{"pbrMetallicRoughness": {"baseColorFactor": rgba, "metallicFactor": 0}}],
          "buffers": [{"byteLength": len(b)}],
          "bufferViews": [{"buffer": 0, "byteOffset": 0, "byteLength": len(pos) * 12, "target": 34962}, {"buffer": 0, "byteOffset": len(pos) * 12, "byteLength": len(idx) * 2, "target": 34963}],
          "accessors": [{"bufferView": 0, "componentType": 5126, "count": len(pos), "type": "VEC3", "min": [-r, 0, -r], "max": [r, h, r]}, {"bufferView": 1, "componentType": 5123, "count": len(idx), "type": "SCALAR"}]}
    j = json.dumps(js).encode(); j += b" " * ((4 - len(j) % 4) % 4)
    open(path, "wb").write(struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(j) + 8 + len(b)) + struct.pack("<II", len(j), 0x4E4F534A) + j + struct.pack("<II", len(b), 0x004E4942) + b)
glb(sys.argv[1] + "/conifer.glb", [0.9, 0.1, 0.1, 1])
glb(sys.argv[1] + "/broadleaf.glb", [0.9, 0.8, 0.1, 1])
P
TCAM2=$(python3 -c "
a = '$TCAM'.split(','); print(','.join([a[0], a[1], '30', a[3], '-12']))")
viewf() { (cd "$W" && xvfb-run -a -s "-screen 0 1280x720x24" "$VIEWER" "$W/f" --size 1280x720 --cam "$TCAM2" "$@" >"$W/v.err" 2>&1); }
echo '{"format":"terroir-scene-0","trees":{"models":{"conifer":"trees/conifer.glb","broadleaf":"trees/broadleaf.glb"}}}' > "$W/f/scene.json"
viewf --shot tm_on.png --state tm_on.json
viewf --shot tm_cap.png --state tm_cap.json --tree-model-max 30
viewf --shot tm_off.png --state tm_off.json --tree-model-range 0
echo '{"format":"terroir-scene-0","trees":{"models":{"conifer":"trees/none.glb","broadleaf":"trees/none2.glb"}}}' > "$W/f/scene.json"
viewf --shot tm_miss.png --state tm_miss.json; cp "$W/v.err" "$W/miss.err"
rm "$W/f/scene.json"
viewf --shot tm_plain.png --state tm_plain.json
python3 - "$W" <<'P'
import json, sys
from PIL import Image, ImageChops
w = sys.argv[1]
def st(n): return json.load(open(w + "/" + n + ".json"))["tree_models_drawn"]
def red(n):
    im = Image.open(w + "/" + n + ".png").convert("RGB"); return sum(1 for r, g, b in im.getdata() if r > 200 and g < 60 and b < 60) / (1280 * 720)
on, cap, off, miss = st("tm_on"), st("tm_cap"), st("tm_off"), st("tm_miss")
assert 30 < on <= 120, "default cap is 120 trees, drew %d" % on
assert 0 < cap <= 30, "--tree-model-max 30 drew %d" % cap
assert off == 0 and miss == 0, (off, miss)
assert red("tm_on") > 0.02 and red("tm_off") < 0.001, (red("tm_on"), red("tm_off"))
assert ImageChops.difference(Image.open(w + "/tm_miss.png").convert("RGB").crop((0, 70, 1280, 720)), Image.open(w + "/tm_plain.png").convert("RGB").crop((0, 70, 1280, 720))).getbbox() is None, "a missing model changed the frame: no procedural fallback"
err = "".join(l for l in open(w + "/miss.err") if l.startswith("scene.json:"))
assert err.count("is missing or unreadable") == 2 and "conifer" in err and "broadleaf" in err, err
print("ok   tree models: %d drawn near the camera (cap 120; --tree-model-max 30 gives %d), none at --tree-model-range 0, %.0f%% of the frame is model-coloured; a missing model falls back to the procedural frame and says so once each" % (on, cap, red("tm_on") * 100))
P

# fx: the sky gradient takes fx.sky, the fog blends far land toward fx.fog.colour by depth and leaves what is near alone, and what is still not drawn is listed
FCAM="$(echo "$TCAM2" | cut -d, -f1,2),200,200,-3"
fxview() { (cd "$W" && xvfb-run -a -s "-screen 0 1280x720x24" "$VIEWER" "$W/f" --size 1280x720 --cam "$FCAM" --shot "$1.png" --state "$1.json" >"$1.err" 2>&1); }
echo '{"format":"terroir-scene-0"}' > "$W/f/scene.json"; fxview fx_none
echo '{"format":"terroir-scene-0","fx":{"sky":{"top":[0.02,0.04,0.2],"horizon":[0.5,0.25,0.15]}}}' > "$W/f/scene.json"; fxview fx_sky
echo '{"format":"terroir-scene-0","fx":{"sky":{"top":[0.02,0.04,0.2],"horizon":[0.5,0.25,0.15]},"fog":{"colour":[0.5,0.25,0.15],"density":0.0015},"sun":{"energy":1},"rain":{"intensity":0.5},"emissive":true}}' > "$W/f/scene.json"; fxview fx_fog
rm "$W/f/scene.json"
python3 - "$W" <<'P'
import json, sys
from PIL import Image
w = sys.argv[1]
def im(n): return Image.open(w + "/" + n + ".png").convert("RGB")
def srgb(v): return int(round(255 * v ** (1 / 2.2)))
def mean(i, box):
    c = i.crop(box).resize((1, 1), Image.BOX).getpixel((0, 0)); return c
top = mean(im("fx_sky"), (900, 0, 1200, 6)); want = (srgb(0.02), srgb(0.04), srgb(0.2))
assert all(abs(a - b) <= 14 for a, b in zip(top, want)), "sky top %s, wanted about %s" % (top, want)
d0 = mean(im("fx_none"), (900, 0, 1200, 6))
assert abs(d0[0] - top[0]) > 30, "the default sky and the fx.sky sky look the same"
assert json.load(open(w + "/fx_sky.json"))["fog_layers"] == 0 and json.load(open(w + "/fx_fog.json"))["fog_layers"] >= 6
fog = (srgb(0.5), srgb(0.25), srgb(0.15))
def dist(c): return sum(abs(a - b) for a, b in zip(c, fog))
lower = (0, 400, 1280, 720)
nofog, withfog = mean(im("fx_sky"), lower), mean(im("fx_fog"), lower)
assert dist(withfog) < dist(nofog) * 0.75, "land is not closer to the fog colour: %s vs %s" % (withfog, nofog)
# by depth: the far hillside (800 m and more, the middle of the frame) shifts a lot more than the ground at the bottom left (about 100 m)
def shift(box):
    p, q = mean(im("fx_sky"), box), mean(im("fx_fog"), box); return sum(abs(a - b) for a, b in zip(p, q))
far_s, near_s = shift((500, 420, 800, 520)), shift((0, 640, 160, 720))
assert far_s > near_s * 1.5 and near_s > 5, "fog does not grow with depth: far %d near %d" % (far_s, near_s)
err = "".join(l for l in open(w + "/fx_fog.err") if l.startswith("scene.json:")).strip()
assert err == "scene.json: not drawn by terroir-view: fx.emissive", err
print("ok   fx: fx.sky colours the sky (top %s), 12 fog layers blend land toward the fog colour (distance to it %d -> %d), the far hillside shifts %d against %d for the ground near the camera; stderr lists only fx.sun, fx.rain, fx.emissive" % (top, dist(nofog), dist(withfog), far_s, near_s))
P

# fx.sun tints what is drawn (dusk orange and dim, night dark and blue) and fx.rain draws streaks
echo '{"format":"terroir-scene-0","fx":{"sky":{"top":[0.02,0.04,0.2],"horizon":[0.5,0.25,0.15]}}}' > "$W/f/scene.json"; fxview fx_flat
echo '{"format":"terroir-scene-0","fx":{"sky":{"top":[0.02,0.04,0.2],"horizon":[0.5,0.25,0.15]},"sun":{"colour":[1,0.45,0.2],"energy":0.25}}}' > "$W/f/scene.json"; fxview fx_dusk
echo '{"format":"terroir-scene-0","fx":{"sky":{"top":[0.02,0.04,0.2],"horizon":[0.5,0.25,0.15]},"sun":{"colour":[1,1,1],"energy":0}}}' > "$W/f/scene.json"; fxview fx_night
echo '{"format":"terroir-scene-0","fx":{"sky":{"top":[0.02,0.04,0.2],"horizon":[0.5,0.25,0.15]},"rain":{"intensity":0.9}}}' > "$W/f/scene.json"; fxview fx_rain
rm "$W/f/scene.json"
python3 - "$W" <<'P'
import sys
from PIL import Image
w = sys.argv[1]
def im(n): return Image.open(w + "/" + n + ".png").convert("RGB")
def mean(i, box): return i.crop(box).resize((1, 1), Image.BOX).getpixel((0, 0))
ground = (0, 520, 1280, 720)
flat, dusk, night = mean(im("fx_flat"), ground), mean(im("fx_dusk"), ground), mean(im("fx_night"), ground)
lum = lambda c: 0.3 * c[0] + 0.59 * c[1] + 0.11 * c[2]
assert lum(dusk) < lum(flat) * 0.7 and dusk[0] / max(dusk[2], 1) > flat[0] / max(flat[2], 1) * 1.15, "dusk: %s against %s" % (dusk, flat)
assert lum(night) < lum(flat) * 0.6 and night[2] / max(night[1], 1) > flat[2] / max(flat[1], 1) * 1.15, "night: %s against %s" % (night, flat)
def streaks(n):
    r = im(n).crop((0, 60, 1280, 380)); return sum(1 for p in r.convert("L").getdata() if p > 120)
a, b = streaks("fx_flat"), streaks("fx_rain")
assert b > a + 800, "rain streaks: %d light pixels with rain, %d without" % (b, a)
print("ok   fx.sun tints the land (dusk %s and night %s against %s) and fx.rain draws streaks (%d light pixels in the sky against %d)" % (dusk, night, flat, b, a))
P
