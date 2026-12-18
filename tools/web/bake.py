#!/usr/bin/env python3
"""Bakes a terroir world into the small files the web demo (docs/demo/index.html) loads:
   height.u16.gz  heights at 2 cells a sample (64 m), little-endian u16 over h_min..h_max, gzip
   color.jpg      the hillshaded land-cover preview (`terroir look --layer landcover`) at full resolution
   demo.json      size, ranges and the names to label (settlements, peaks, lakes, regions)
usage: bake.py WORLD_DIR OUT_DIR [TERROIR_BINARY]"""
import gzip, json, os, subprocess, sys, tempfile, zlib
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
st = json.load(open(f"{world}/vectors/settlements.json"))["settlements"]
nm = json.load(open(f"{world}/vectors/names.json"))
demo = {
    "size_m": w["size_m"], "cell_m": w["cell_m"] * 2, "n": m, "h_min": lo, "h_max": hi, "sea": w["sea"],
    "world": {"archetype": w["archetype"], "seed": w["seed"], "generator": w["generator"]},
    "settlements": [[s["name"], s["kind"], round(s["x"]), round(s["y"])] for s in st],
    "peaks": [[p["name"], round(p["x"]), round(p["y"]), round(p["z"])] for p in nm["peaks"]],
    "lakes": [[l["name"], round(l["x"]), round(l["y"])] for l in nm["lakes"] if l["area_km2"] >= 0.1],
    "regions": [[r["name"], round(r["x"]), round(r["y"])] for r in nm["regions"]],
}
json.dump(demo, open(f"{out}/demo.json", "w"), separators=(",", ":"))
for f in ("height.u16.gz", "color.jpg", "demo.json"):
    print(f, os.path.getsize(f"{out}/{f}"))
