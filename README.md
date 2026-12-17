# terroir

Worlds for RTS games, from the simulation's point of view. A seeded 50 x 50 km landscape as data (heights in metres, river network, lakes; climate, forests,
settlements and roads are planned), with no pictures, so any engine decides how to draw it. One small native binary, written in machin. Same seed, same bytes.

**Early (0.1, local).** Terrain, rivers and lakes only. Not released. See [docs/REALISM.md](docs/REALISM.md) for how it compares with real landscapes, and where it does not.

![Highlands, 50 km](docs/highlands-50km.jpg)

## Use

```sh
./build.sh                                              # needs machin
./terroir gen --archetype highlands --seed 7 --out w --look
./terroir look w                                        # preview.png: hillshade, sea, lakes, rivers by order
./terroir stats w                                       # slope, hypsometry, drainage density, Hack's law
./terroir guide                                         # JSON, for agents
```

A 50 km world at 32 m (1563 x 1563 cells) takes about 31 s on 8 cores and 66 MB of memory; `--size 10 --iterations 40` is a half-second test. Archetypes: `highlands`, `coast`, `steppe`.

## How the land is made
1. A base landscape for the archetype: a massif, or a sea on one side, or rolling steppe, plus kilometre-scale rolling relief so the plains are not planes.
2. 80 iterations of stream-power erosion (Braun and Willett's implicit scheme, 32 m cells) on a pit-filled surface (priority-flood), with hillslope diffusion, so valleys are cut by the water that drains them.
3. Rivers are the cells that drain at least 2 km2, joined into segments between confluences, with Strahler order and width. Lakes are the big flats left where a depression was filled.

All of it uses only `+ - * / floor abs sqrt` and integer hashing, so a seed gives the same world on any machine (checked on one machine so far).

## Measured (2026-12-17, `spike/RESULTS.md`)
Whole-world terrain at 8 m is 39M cells: noise 2.3 s on 8 workers, global drainage 7.6 s. Real SRTM terrain compresses to about 1.0-1.4 MiB per 50 km at 32 m (0.5 m precision):
the plan is to store 16 m or 32 m terrain and synthesise 8 m detail. Version 0 stores plain zlib u16 (4.6 MB at 32 m): see [docs/FORMAT.md](docs/FORMAT.md).

## Limits
Terrain, rivers and lakes only. The "highlands" archetype is hills-steep, not alpine. The straight-line drainage artefacts of square-grid flow routing are reduced, not gone.
Tested on Linux x86-64 only.

MIT licence.
