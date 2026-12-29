# Scene manifest, draft 0 (terroir-scene-0)

**Status: a draft, written from what exists.** Nothing here is frozen. It has one reader so far, `terroir-view`, and one layer (props) that is not made by `terroir gen`. Two readers must work from it before it is called stable.

## Why
A world folder (see [FORMAT.md](FORMAT.md)) says what the land is. A game or a demo also needs to say what is put on it and how it should look: buildings, trees, fog, how far to draw what. This file says that once, in terms no engine owns, so that a Godot project, an Unreal import script, a machin engine such as ressort, or the viewer in this repo can each read the same description and draw it their own way.

The manifest holds **what and where, and intent with numbers**. It never says how an engine does it.

## Files
`scene.json` sits in the world folder, next to `world.json`. It is optional: without it a reader uses the defaults below. Everything it names is relative to the world folder.

```json
{
  "format": "terroir-scene-0",
  "terrain": { "colour": "landcover" },
  "props":   { "file": "props.json", "models": "props", "hide_lots": false },
  "lots":    { "draw": "boxes" },
  "roads":   { "draw": "ribbons" },
  "water":   { "rivers": true, "lakes": true },
  "trees":   { "models": { "conifer": "trees/conifer.glb", "broadleaf": "trees/broadleaf.glb" }, "range_m": 1700, "max_per_cell": 6 },
  "lod":     { "near_m": 500, "mid_m": 5000, "far_m": 30000 },
  "fx":      { "fog": { "colour": [0.20, 0.13, 0.094], "density": 0.0009 },
               "sky": { "horizon": [0.35, 0.22, 0.15], "top": [0.08, 0.07, 0.10] },
               "sun": { "azimuth": 155, "elevation": 20, "colour": [1.0, 0.68, 0.42], "energy": 1.3 },
               "rain": { "intensity": 0.3 },
               "emissive": true },
  "presets": { "full": {}, "balanced": { "render_scale": 0.5 }, "pixel": { "render_scale": 0.25, "texture_max_px": 128, "filter": "nearest" } }
}
```

## Layers
Coordinates are the world's: metres, x east, y south, from the north-west corner. `yaw` is degrees, turned the way `lots.json` rotations are.

| Layer | Says | Comes from | `terroir-view` today |
|---|---|---|---|
| terrain | heights, and a colour per cell | `layers/height.u16.z`, `landcover` | draws it, in chunks with distance levels |
| props | model files and where they stand | `props.json` | draws near ones as models |
| lots | building lots, as stand-ins | `vectors/lots.json` | boxes in three tiers |
| roads | polylines, width, class | `vectors/roads.json`, `bridges.json` | baked into the ground colour |
| water | rivers (width, surface height), lakes, sea level | `rivers.json`, `layers/lakes`, `sea` | baked into the ground colour |
| trees | where trees grow and what they look like | `layers/tree_*.u8.z`, models named here | procedural low-poly trees within `range_m`; `trees.models` glb files for the nearest ones (a cap of 120 within 160 m) |
| fx | fog, sky, sun, rain, glow | this file | draws `sky.top`, `sky.horizon`, `fog` (colour, density), `sun` (as a tint by colour and energy; the baked shading stays) and `rain` (as streaks); `emissive` is not drawn and is listed on stderr |
| presets | named bundles of cost | this file | `--preset NAME` overrides the `lod` distances; `render_scale`, `texture_max_px`, `filter` are not read |

### props
`props.json`: `{"models":"props","hide_lots":false,"places":[{"name","x","y","yaw"}]}`. `name` is `<models>/<name>.glb`. A model's origin is the middle of its footprint on the ground, +z its front. A lot with a prop within 2 m is replaced by the prop; with `hide_lots` every lot of a settlement that has a prop is hidden, and the props are the city. A reader draws a prop as itself near the camera and as a stand-in (its bounding box, or its lot box) beyond.

### lod
Three tiers by distance from the camera, in metres: **near** (props as models), **mid** (lots as batched boxes, one mesh per 512 m cell), **far** (one block per cell). Beyond `far_m` nothing. These are the distances a reader should aim for, not a promise about how it gets there.

### trees
`tree_conifer` and `tree_broadleaf` give the covered fraction of each 64 m cell (0 to 255). A reader scatters up to `max_per_cell` instances per cell, deterministic from the cell position, within `range_m` of the camera, and an imposter or nothing beyond. terroir does not place trees.

`models.conifer` and `models.broadleaf` name glb files relative to the world folder. A model stands upright with its base at its origin; a reader scales it to the tree it replaces (uniformly, so that its height is the height of that tree: about 14 m times a size factor of 0.7 to 1.3 for a conifer, 9 m for a broadleaf) and turns it at random. A reader is expected to draw models only for the trees nearest the camera, with a cap, and the scatter beyond. A model that is missing or unreadable is not an error: the reader draws its own trees and says so. Optional extra keys that only `terroir-view` reads so far: `model_range_m` (default 160) and `model_max` (default 120).

### fx
Colours are linear RGB, 0 to 1. **Intent only:** `fog` is a colour and a density per metre; an engine with volumetric fog may use it, one with a depth blend uses the same two numbers. `rain.intensity` is 0 to 1. `emissive: true` means materials with emissive factor or texture should glow, which for a night scene is most of the look. A reader that cannot do an effect ignores it and says so. `sky.top` and `sky.horizon` are the colours at the top of the view and at the horizon; `terroir-view` also uses the fog colour for the ground-level background. Without a shader a reader can still do depth fog: `terroir-view` draws translucent screen-sized layers at growing depths after the scene, with the depth test on, which comes out as `1 - exp(-density * depth)` in 12 steps (so it bands, and is measured along the view axis, not radially); it blends toward any colour, light or dark.

### presets
A preset overrides cost, never content: `render_scale` (fraction of the window the 3D view is drawn at, stretched up), `texture_max_px`, `filter` (`linear` or `nearest`), and any of the `lod` distances. The three names `full`, `balanced` and `pixel` are reserved.

The presets in `scene.json` are defaults: the file belongs to the world and is written again when the world is rebuilt. A reader that lays another composition file over the world (a [decor](https://github.com/javimosch/decor) plan, say) lets that file's preset keys win, key by key, and falls back to `scene.json` for the keys it does not name.

## What a reader must do
1. Read `world.json` and the layers it needs; ignore a layer it does not understand.
2. Say, once, which parts of the manifest it did not draw.
3. Never change the world folder.

## Checking
`diavolo check` and `diavolo scene` already read model files and layouts. `diavolo world WORLD_DIR [--profile P]` (diavolo 0.20) checks a whole manifest: `scene.json` valid and `terroir-scene-0`, the lod distances in order, every model it names present and within the budget of the profile, props inside the map. Still to do: budgets that follow the preset (a profile is chosen by hand for now) and props on a river.

## Not decided
- Whether roads and rivers are drawn as ribbons by the reader or arrive as meshes.
- Interiors, animation, vehicles, people: not in scope for the first two readers.
- How a reader reports what it skipped (a line on stderr for now).
- The name: `scene` is a working name.

## Next
1. ~~`terroir-view` reads `scene.json` (lod, presets) instead of flags.~~ Done for `lod`, the props file and `--preset`; flags still win.
2. ~~A Godot reader, measured on the 1 km2 city, then a second look at this file.~~ Draft 0 is in `tools/godot/` (109 fps with game-version models, 59 with the full ones; streamed chunks and the pixel preset since). The second look: `lod`, `fx.fog`, `fx.sun`, `fx.sky.horizon` and `render_scale` all mapped without change; `filter: nearest` maps to stretching a shrunk SubViewport with nearest filtering, so `render_scale` there is a whole-number shrink.
3. ~~Trees and fx in `terroir-view`, since they are the layers with no reader yet.~~ Trees: procedural from 0.18, `trees.models` loaded for the nearest ones since. fx: `sky` and `fog` drawn; `sun`, `rain` and `emissive` are not (raylib's default drawing has no lights, particles or emissive), so the viewer says so on stderr.
