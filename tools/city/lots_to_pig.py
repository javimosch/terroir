#!/usr/bin/env python3
"""terroir city lots -> pignon .pig templates + city.json (a cyberpunk restyle: taller toward the centre, lit windows, neon).
usage: lots_to_pig.py WORLD/vectors/lots.json SETTLEMENT_INDEX RADIUS_M OUT_DIR   (OUT_DIR needs a materials/ folder from pignon)"""
import json, math, random, sys, collections
lotsf, si, R, out = sys.argv[1], int(sys.argv[2]), float(sys.argv[3]), sys.argv[4]
S = json.load(open(lotsf))["settlements"][si]
lots = [[v / 10 if i < 4 else v for i, v in enumerate(l)] for l in S["lots"]]
cx = sum(l[0] for l in lots) / len(lots); cy = sum(l[1] for l in lots) / len(lots)
rnd = random.Random(2077)
HEAD = ["mat wall mat=materials/grime.mat size=9 tall=4", "mat trim mat=materials/grime.mat size=5 tall=3", "mat roof mat=materials/grime.mat size=8",
        "mat rust mat=materials/rust.mat size=3 tall=2", "mat metal color=#202224", "mat frame color=#0c0d0e", "mat door color=#14100d", "mat glass color=#05080a",
        "mat wood color=#241a10", "mat inner color=#141312", "mat floor color=#171615", "mat core color=#1c1612",
        "mat lit mat=materials/winlit.mat size=2.9 glow=1.1", "mat lit2 mat=materials/winlit2.mat size=3.7 glow=0.5",
        "mat neon mat=materials/sign_red.mat size=3.4 glow=2.2", "mat neon2 mat=materials/sign_teal.mat size=2.8 glow=1.6"]
STYLE = {0: "stack", 1: "tower", 2: "shop", 3: "office", 4: "plant", 5: "plant", 8: "temple", 9: "hall", 6: "stack", 7: "plant"}

def pig(style, w, d, floors, seed):
    r = random.Random(seed)
    fh = 3.4 if style != "plant" else 5.0
    bays = max(2, int(w / 3.2)); bw = w / bays; sb = max(1, int(d / 3.2))
    lit = round(r.uniform(.18, .5), 2); broken = round(r.uniform(.05, .3), 2)
    L = [f"size {w} {d} wall=0.4", f"floors {floors} {fh} ground={min(7, fh*1.7):.1f}", "roof flat", *HEAD,
         f"module win window {bw*0.72:.2f} {fh-1.1:.2f} sill=0.7", f"module shop shop {min(6,bw*0.8):.2f} {min(6,fh*1.3):.2f}",
         f"module door door {min(3, bw*0.7):.2f} {min(6,fh*1.2):.2f}",
         "facade front 0 : " + " ".join("door" if i == bays // 2 else "shop" for i in range(bays)),
         f"facade front 1-{floors-1} : win*{bays}", f"facade back 1-{floors-1} : win*{bays}",
         f"facade left 1-{floors-1} : win*{sb}", f"facade right 1-{floors-1} : win*{sb}",
         f"lit {lit}", f"broken {broken}", f"junk {r.randint(20, 40 + floors*6)}", f"clutter {r.randint(6, 24)}"]
    if style in ("tower", "office") and floors > 14: L.append(f"tier 2 {floors//3}"); L.append(f"ribs {r.choice([0.4, 0.7, 1.0])}")
    if style in ("shop", "office", "tower", "hall") and floors >= 3:
        for _ in range(r.randint(1, 2)):
            L.append(f"sign {r.choice(['front','front','right'])} {round(r.uniform(1, max(1.5, w-3)),1)} {r.randint(5, 9)} {min(floors*3, r.randint(16, 34))} w={round(r.uniform(1.2, 2.2),1)} mat={r.choice(['neon','neon2'])}")
    for f in range(7, floors, 8): L.append(f"band {f} h=0.5 d=0.4")
    return "\n".join(L) + "\n"

tpl = {}; places = []; skipped = 0
for x, y, w, d, rot, fl, prog in lots:
    dx, dy = x - cx, y - cy; r = math.hypot(dx, dy)
    if r > R: continue
    w2 = max(6, int((w - 2) // 2 * 2)); d2 = max(6, int((d - 2) // 2 * 2))
    if w2 > 60 or d2 > 60: w2, d2 = min(w2, 60), min(d2, 60)
    k = 1.0 + 3.2 * max(0, 1 - r / R) ** 1.3            # taller toward the centre
    base = {0: 3, 1: 8, 2: 3, 3: 12, 4: 2, 5: 2, 8: 4, 9: 4}.get(prog, 3)
    floors = int(min(64, max(2, (fl if prog in (1, 3) else base) * k * (0.8 + rnd.random() * 0.5))))
    fb = 2 if floors < 5 else 5 if floors < 10 else 10 if floors < 18 else 18 if floors < 30 else 30 if floors < 45 else 60
    style = STYLE.get(prog, "stack")
    key = (style, w2, d2, fb)
    tpl.setdefault(key, f"t{len(tpl):03d}")
    places.append({"name": tpl[key], "pos": [round(dx, 1), 0, round(dy, 1)], "yaw": round(-rot, 1), "lot": [round(w, 1), round(d, 1)], "prog": prog})
import os
os.makedirs(out, exist_ok=True)
for key, name in tpl.items():
    style, w, d, fb = key
    open(f"{out}/{name}.pig", "w").write(pig(style, w, d, fb, hash(name) & 0xffff if False else int(name[1:]) * 97 + 5))
json.dump({"centre": [cx, cy], "radius": R, "places": places, "templates": {v: list(k) for k, v in tpl.items()},
           "streets": [[round(a / 10 - cx, 1), round(b / 10 - cy, 1), round(c / 10 - cx, 1), round(e / 10 - cy, 1)] for a, b, c, e in
                       [s for s in json.load(open(lotsf))["settlements"][si]["streets"]] if min(abs(a/10-cx), abs(c/10-cx)) < R and min(abs(b/10-cy), abs(e/10-cy)) < R],
           "avenues": json.load(open(lotsf))["settlements"][si]["avenues"], "street_w": S["street_w"], "avenue_w": S["avenue_w"]},
          open(f"{out}/city.json", "w"))
print(len(places), "buildings,", len(tpl), "templates")
