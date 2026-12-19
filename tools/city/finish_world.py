#!/usr/bin/env python3
"""finish_world.py WORLD OUT_DIR/city.json GLB_DIR [near_m mid_m far_m]: put the built buildings into a world folder as the scene manifest wants them:
copies GLB_DIR/*.glb used by the placements to WORLD/props/, writes WORLD/props.json and WORLD/scene.json (distances, a night fog, presets full/balanced/pixel)."""
import json, os, shutil, sys
world, city, glbs = sys.argv[1:4]
near, mid, far = (float(x) for x in sys.argv[4:7]) if len(sys.argv) >= 7 else (450.0, 4000.0, 30000.0)
c = json.load(open(city)); cx, cy = c["centre"]
places = [{"name": p["name"], "x": round(p["pos"][0] + cx, 1), "y": round(p["pos"][2] + cy, 1), "yaw": -p["yaw"]} for p in c["places"]]
os.makedirs(world + "/props", exist_ok=True)
for n in sorted(set(p["name"] for p in places)): shutil.copy("%s/%s.glb" % (glbs, n), "%s/props/%s.glb" % (world, n))
json.dump({"models": "props", "places": places}, open(world + "/props.json", "w"))
json.dump({"format": "terroir-scene-0", "lod": {"near_m": near, "mid_m": mid, "far_m": far},
           "fx": {"fog": {"colour": [0.20, 0.13, 0.094], "density": 0.0009}, "sky": {"horizon": [0.20, 0.13, 0.094]},
                  "sun": {"azimuth": 155, "elevation": 20, "colour": [1.0, 0.68, 0.42], "energy": 1.0}, "emissive": True},
           "presets": {"full": {}, "balanced": {"render_scale": 0.5, "filter": "linear"}, "pixel": {"render_scale": 0.25, "texture_max_px": 128, "filter": "nearest"}}},
          open(world + "/scene.json", "w"))
print(len(places), "placements,", len(set(p["name"] for p in places)), "models; centre", round(cx), round(cy))
