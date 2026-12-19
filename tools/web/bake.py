#!/usr/bin/env python3
"""Bakes a terroir world into the small files the web demo (docs/demo/index.html) loads:
   height.u16.gz  heights at 2 cells a sample (64 m), little-endian u16 over h_min..h_max, gzip
   color.jpg      the hillshaded land-cover preview (`terroir look --layer landcover`) at full resolution
   roads.json     road polylines in whole metres: {"c":[class 0 highway..3 local],"p":[[x,y,x,y,...]]}
   lots.bin.gz    10 bytes a lot: x u16 m, y u16 m, width u8 (0.5 m), depth u8 (0.5 m), rotation u8 (2 degrees), floors u8, programme u8, pad u8
   streets.bin.gz 5 u16 a street segment: x0 y0 x1 y1 (m), 1 if an avenue
   streetnames.json  [[name, x, y, length_m, avenue(0/1), direction in degrees from east towards south, 0..179], ...]: one label per street or avenue, at the middle of its longest segment (m)
   trees.u8.gz    n x n bytes at 64 m: conifer cover in the high nibble, broadleaf in the low nibble (0..15), gzip
   demo.json      size, ranges and the names to label (settlements, peaks, lakes, regions)
usage: bake.py WORLD_DIR OUT_DIR [TERROIR_BINARY]"""
import gzip, json, math, os, subprocess, sys, tempfile, zlib
import numpy as np
from PIL import Image

world, out = sys.argv[1], sys.argv[2]
tb = sys.argv[3] if len(sys.argv) > 3 else "./terroir"
os.makedirs(out, exist_ok=True)
w = json.load(open(f"{world}/world.json"))
n = w["n"]
raw = zlib.decompress(open(f"{world}/layers/height.u16.z", "rb").read())
q = np.frombuffer(raw, "<u2").reshape(n, n).astype(np.float64)
h = w["h_min"] + q * (w["h_max"] - w["h_min"]) / 65535.0
m = n // 2
d = h[: m * 2, : m * 2].reshape(m, 2, m, 2).mean(axis=(1, 3))          # 2 x 2 mean: samples at 2 cells
lo, hi = float(d.min()), float(d.max())
u = np.round((d - lo) / (hi - lo) * 65535.0).astype("<u2")
with gzip.GzipFile(f"{out}/height.u16.gz", "wb", 9, mtime=0) as f:
    f.write(u.tobytes())
env = dict(os.environ, TERROIR_TELEMETRY="0")
with tempfile.TemporaryDirectory() as t:
    p = f"{t}/lc.png"
    subprocess.run([tb, "look", world, "--layer", "landcover", "--out", p], check=True, env=env, stdout=subprocess.DEVNULL)
    Image.open(p).convert("RGB").save(f"{out}/color.jpg", quality=80, optimize=True, progressive=True)
# tree cover (already at 2 cells = 64 m): 4 bits each
tc = np.frombuffer(zlib.decompress(open(f"{world}/layers/tree_conifer.u8.z", "rb").read()), np.uint8).reshape(m, m)
tb = np.frombuffer(zlib.decompress(open(f"{world}/layers/tree_broadleaf.u8.z", "rb").read()), np.uint8).reshape(m, m)
with gzip.GzipFile(f"{out}/trees.u8.gz", "wb", 9, mtime=0) as f:
    f.write((((tc >> 4) << 4) | (tb >> 4)).astype(np.uint8).tobytes())
# roads, lots and streets
cls = {"highway": 0, "main": 1, "secondary": 2, "local": 3}
roads = json.load(open(f"{world}/vectors/roads.json"))["roads"]
json.dump({"c": [cls[r["class"]] for r in roads], "p": [[int(round(v)) for pt in r["pts"] for v in pt[:2]] for r in roads]}, open(f"{out}/roads.json", "w"), separators=(",", ":"))
L = json.load(open(f"{world}/vectors/lots.json"))["settlements"]
rec, seg = [], []
for e in L:
    for x, y, wd, dp, rot, fl, pg in e["lots"]:
        rec.append((round(x / 10), round(y / 10), min(255, round(wd / 5)), min(255, round(dp / 5)), (round(rot / 2)) % 181, min(255, fl), pg, 0))
    for a, b, c, d in e["streets"]:
        seg.append((round(a / 10), round(b / 10), round(c / 10), round(d / 10), 0))
    for a, b, c, d in e.get("avenues", []):
        seg.append((round(a / 10), round(b / 10), round(c / 10), round(d / 10), 1))
la = np.array(rec, dtype=[("x", "<u2"), ("y", "<u2"), ("w", "u1"), ("d", "u1"), ("r", "u1"), ("f", "u1"), ("p", "u1"), ("z", "u1")])
with gzip.GzipFile(f"{out}/lots.bin.gz", "wb", 9, mtime=0) as f: f.write(la.tobytes())
sa = np.array(seg, dtype="<u2")
with gzip.GzipFile(f"{out}/streets.bin.gz", "wb", 9, mtime=0) as f: f.write(sa.tobytes())
# street and avenue names: names.json "of" indexes each settlement's lots.json "streets"; one label per name at its longest segment
NS = json.load(open(f"{world}/vectors/names.json"))["settlements"]
labels = []
for i, e in enumerate(NS):
    if "streets" not in e: continue
    best = {}
    for k, (a, b, c, d) in zip(e["streets"]["of"], L[i]["streets"]):
        if k < 0: continue
        ln = ((c - a) ** 2 + (d - b) ** 2) ** 0.5 / 10
        if k not in best or ln > best[k][0]: best[k] = (ln, (a + c) / 20, (b + d) / 20, round(math.degrees(math.atan2(d - b, c - a)) % 180))
    for k, (ln, x, y, ang) in best.items():
        labels.append([e["streets"]["names"][k], round(x), round(y), round(ln), 0, ang])
    for nm_, (a, b, c, d) in zip(e.get("avenues", []), L[i].get("avenues", [])):
        labels.append([nm_, round((a + c) / 20), round((b + d) / 20), round(((c - a) ** 2 + (d - b) ** 2) ** 0.5 / 10), 1, round(math.degrees(math.atan2(d - b, c - a)) % 180)])
json.dump(labels, open(f"{out}/streetnames.json", "w"), separators=(",", ":"), ensure_ascii=False)
st = json.load(open(f"{world}/vectors/settlements.json"))["settlements"]
nm = json.load(open(f"{world}/vectors/names.json"))
demo = {
    "size_m": w["size_m"], "cell_m": w["cell_m"] * 2, "n": m, "h_min": lo, "h_max": hi, "sea": w["sea"],
    "world": {"archetype": w["archetype"], "seed": w["seed"], "generator": w["generator"]},
    "settlements": [[s["name"], s["kind"], round(s["x"]), round(s["y"]), round(s["r"])] for s in st],
    "peaks": [[p["name"], round(p["x"]), round(p["y"]), round(p["z"])] for p in nm["peaks"]],
    "lakes": [[l["name"], round(l["x"]), round(l["y"])] for l in nm["lakes"] if l["area_km2"] >= 0.1],
    "regions": [[r["name"], round(r["x"]), round(r["y"])] for r in nm["regions"]],
}
json.dump(demo, open(f"{out}/demo.json", "w"), separators=(",", ":"))
for f in ("height.u16.gz", "color.jpg", "demo.json", "roads.json", "lots.bin.gz", "streets.bin.gz", "streetnames.json", "trees.u8.gz"):
    print(f, os.path.getsize(f"{out}/{f}"))
