<p align="center"><img src="docs/icon.svg" width="112" alt="terroir icon: contour lines, a river, a road and a settlement"></p>

# terroir

Worlds for RTS games, from the simulation's point of view. A seeded 50 x 50 km landscape as data (heights in metres, river network, lakes, climate, land cover and tree cover, settlements, roads and bridges), with no pictures, so any engine decides how to draw it. One small native binary, written in machin. Same seed, same bytes.

**Early (0.15).** Terrain, rivers, lakes, climate, land cover, tree cover, settlements, roads and bridges. Plus per-cell nav flags and a candidates file (chokepoints, airfields, resources, start sites) that a game can choose from. Plus building lots (a street grid and lots with a programme and floors per settlement). `terroir pack` and `unpack` make one lossless file per world (3.5 MB for 50 km); `terroir export` writes generic files any engine can read (tiled 16-bit PNG heightmaps with shared edges, PNG masks, GeoJSON). What to put on a world and how to draw it (buildings as models, trees, fog, distance tiers, quality presets) is a draft [scene manifest](docs/SCENE.md) with two readers in this repo: `tools/view` (raylib, machin) and `tools/godot` (Godot 4); `tools/city` builds a cyberpunk district from a world's city. Not yet: organic city layouts, more fitted archetypes. **[Website](https://javimosch.github.io/terroir/)** · See [docs/REALISM.md](docs/REALISM.md) for how it compares with real landscapes, and where it does not.

![Highlands, 50 km](docs/highlands-50km.jpg)

## Look at it in 3D
`tools/view/build.sh` builds `terroir-view`, a quick fly-over of a whole world (chunked terrain with distance levels, names, lots): see [tools/view/README.md](tools/view/README.md). Linux and X11, built from source; it is a viewer and not a renderer.

## Install

```sh
curl -fsSLO https://github.com/javimosch/terroir/releases/latest/download/terroir-linux-x86_64
chmod +x terroir-linux-x86_64 && ./terroir-linux-x86_64 install     # puts it in ~/.local/bin; `update` keeps it current
```

**Windows** (x86-64, PowerShell; first release 0.13, tested under wine on Linux only, not yet on a real Windows):

```powershell
curl.exe -fsSLO https://github.com/javimosch/terroir/releases/latest/download/terroir-windows-x86_64.exe
.\terroir-windows-x86_64.exe install      # copies it to %USERPROFILE%\.local\bin\terroir.exe (add that folder to PATH)
```

The exe is unsigned, so SmartScreen may warn. On Windows `update --check` works but `update` cannot replace the running exe yet (download the new one), and telemetry is off. The exe links OpenSSL statically (Apache 2.0). macOS: not built (machin cross-compiles to Linux and Windows only).

Or build it: `./build.sh` (needs [machin](https://github.com/javimosch/machin)).

## Use

```sh
./build.sh                                              # needs machin
./terroir gen --archetype highlands --seed 7 --out w --look
./terroir look w                                        # preview.png: hillshade, sea, lakes, rivers by order
./terroir look w --layer landcover                      # or temp, precip, trees
./terroir gen --settlements dense --out w2                    # sparse | normal | dense
./terroir names w                                      # (re)makes the names: streets, roads, rivers, peaks, regions, sectors
./terroir look w --settlement city                       # a close-up of one settlement: streets, avenues and lots
./terroir stats w                                       # slope, hypsometry, drainage density, Hack's law
./terroir pack w --out w.terroir                        # one lossless file, 3.5 MB for 50 km; unpack restores it
./terroir export w --out w_files                        # tiled PNG16 heightmaps, PNG masks, GeoJSON
./terroir guide                                         # JSON, for agents
```

A 50 km world at 32 m (1563 x 1563 cells) takes about 27 s on 8 cores (terrain, rivers, climate, settlements, roads and candidates) and a few hundred MB of memory; `--size 10 --iterations 40` is a half-second test. Archetypes: `highlands`, `coast`, `steppe`.

## Your own terrain (0.17)

    gdal_translate -of AAIGrid -projwin ... dem.tif dem.asc      # any DEM, in a projection measured in metres
    terroir gen --heights dem.asc --out world --look

`--heights` takes an ESRI ASCII grid (the format GDAL and QGIS export) instead of the made-up terrain. The world is the centred square of the grid: `--size` defaults to the
largest square that fits (up to 100 km), or crop with a smaller `--size`. Elevations are kept as given (0 is sea level; nodata becomes the lowest valid height), and there is no jitter
and no erosion unless you pass `--iterations`. Everything else (rivers, lakes, land cover, climate, trees, settlements, roads, lots, names) is made from your terrain as usual.
The grid must be in metres (a cell size of 0.001 is degrees: reproject first) and at most 16 million cells. terroir reads the file you give it and ships no elevation data of its own.

## How the land is made
1. A base landscape for the archetype: a massif, or a sea on one side, or rolling steppe, plus kilometre-scale rolling relief so the plains are not planes.
2. 80 iterations of stream-power erosion (Braun and Willett's implicit scheme, 32 m cells) on a pit-filled surface (priority-flood), with thermal erosion (steep faces stay at the angle of repose) and a little hillslope diffusion, so valleys are cut by the water that drains them.
3. Rivers are the cells that drain at least 2 km2, joined into segments between confluences, with Strahler order and width. Lakes are the big flats left where a depression was filled.

All of it uses only `+ - * / floor abs sqrt` and integer hashing, so a seed gives the same world on any machine (checked on one machine so far).

## Realism
The `highlands` archetype is fitted to a real Alpine window by `tools/fit`: mean slope 24.0 to 25.1 deg (real 24.3), 95th percentile 47 to 48 (46), relief 3.0 to 3.1 km (3.2), hypsometric integral 0.33 to 0.36 (0.36), Hack's exponent 0.54 to 0.56 (0.57), on seeds the fit never saw. Its drainage density is still too high (0.55 against 0.39) and straight diagonal valleys remain: [docs/REALISM.md](docs/REALISM.md).

## Measured (2026-12-17, `spike/RESULTS.md`)
Whole-world terrain at 8 m is 39M cells: noise 2.3 s on 8 workers, global drainage 7.6 s. Real SRTM terrain compresses to about 1.0-1.4 MiB per 50 km at 32 m (0.5 m precision):
the plan is to store 16 m or 32 m terrain and synthesise 8 m detail. The terrain is stored at 0.25 m steps, and `terroir pack` turns a whole world into one lossless file: **3.5 MB** for a default 50 km world, terrain 1.5 MB of it (an interpolating pyramid with Rice codes). See [docs/FORMAT.md](docs/FORMAT.md).

## Limits
Terrain, rivers and lakes only. All three archetypes are fitted to real 50 km SRTM windows, `highlands` best, `coast` worst (drainage density 3 times too high, `steppe` has hills' slopes but a third of their relief); see docs/REALISM.md. The straight-line drainage artefacts of square-grid flow routing are reduced, not gone.
Tested on Linux x86-64 only.

MIT licence.

## Telemetry
Anonymous usage counts (version, OS, which verb ran, whether it failed) are sent unless you run `terroir telemetry --off` or set `TERROIR_TELEMETRY=0`; `terroir telemetry` prints exactly what would be sent.

## Licence
MIT, like [bocage](https://github.com/javimosch/bocage) and [OpenGrass](https://github.com/javimosch/opengrass). See [LICENSE](LICENSE). The worlds you make are yours.

Elevation statistics in `tools/refs/` are derived from NASA SRTM data (public domain); the elevation data itself is not included.
