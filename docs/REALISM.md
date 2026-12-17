# Realism

Generated worlds are compared with **real landscapes by the same code**: `terroir measure FILE.f32 --n N --cell M` runs the statistics below on any raw
height grid. The reference windows are four 50 km areas of NASA SRTM 1 arc-second data (public domain), resampled to a 32 m grid. They are measurement
only and are not part of this repository.

| | slope mean / p95 (deg) | hypsometric integral | drainage density (km/km2, rivers from 2 km2) | bifurcation ratio | Hack's exponent |
|---|---|---|---|---|---|
| real: Alps (N46E007) | 24.3 / 46 | 0.36 | 0.39 | 3.4 | 0.55-0.59 |
| real: Auvergne hills (N45E003) | 8.5 / 20 | 0.30 | 0.48 | 4.0 | 0.59-0.65 |
| real: Beauce plain (N48E001) | 1.7 / 4 | 0.44 | 0.38 | (flat: not meaningful) | 0.57-0.65 |
| real: Grand Canyon (N36W113) | 18.4 / 54 | 0.50 | 0.52 | 2.5 | 0.57-0.73 |
| terroir highlands before any fit (0.1.0), seed 7 | 7.6 / 19 | 0.26 | 0.58 | 2.5 | 0.57-0.59 |
| **terroir highlands, fitted to the Alps window** (unseen seeds) | **24.0-25.1 / 47-48** | **0.33-0.36** | **0.55-0.56** | **2.7-3.8** | **0.54-0.56** |

## The fit (`tools/fit`, `tools/fits/highlands-alps.json`)
`tools/fit ARCH REF.json` searches the realism knobs (relief, erosion strength, diffusion and its passes, rolling relief, jitter, talus angle, thermal passes) by running full 50 km worlds
8 at a time and scoring them against a reference's statistics (mean and 95th percentile slope, hypsometric integral, drainage density, Hack's exponent, relief span, bifurcation ratio).
The winner is then run on three seeds the search never saw. It takes about 30 minutes for 8 rounds of 16 worlds.

Highlands against the Alps window (final fit; fit seed 7, then three seeds the search never saw):

| | target | fit seed | unseen seeds |
|---|---|---|---|
| slope mean (deg) | 24.3 | 24.7 | 24.0-25.1 |
| slope p95 (deg) | 46 | 47 | 47-48 |
| relief span (m) | 3157 | 2998 | 2982-3133 |
| Hack's exponent | 0.57 | 0.57 | 0.54-0.56 |
| hypsometric integral | 0.36 | 0.37 | 0.33-0.36 |
| bifurcation ratio | 3.4 | 3.1 | 2.7-3.8 |
| drainage density | 0.39 | 0.55 | 0.55-0.56 |

How it got there, in three fits:
1. Linear diffusion only: could not reach the Alpine slope at all (4.6 degrees mean), because smoothing was the only way to hold the drainage density.
2. Added **thermal erosion** (material slides only where a slope exceeds the angle of repose) and the massif shape knobs: slope, relief, Hack's law and the hypsometric integral all fit. But on unseen seeds the result **blew up numerically**
   (heights of 1e22): the thermal update had eight neighbours moving 0.2 of the excess each, a weight sum over 1. Holding out seeds is what caught it.
3. Capped the thermal update below the stability bound (and made `gen` refuse non-finite heights), then refit: the three unseen seeds are valid and close to every target except drainage density.

What is still wrong, 2026-12-17:
- **Drainage density 0.55 against 0.39**: the search hit its limits on diffusion and rolling relief. The valleys are still too closely spaced.
- **Straight diagonal valleys.** Steepest-descent routing on a square grid locks onto the 45 degree lines, and the fit lowered the noise knob because no statistic penalised it. A river sinuosity statistic (real rivers wind) belongs in the next fit.
- Visually the result is uniformly rugged. Only `highlands` is fitted; `coast` and `steppe` still use the first guesses.
- Only about 15% of an alpine world is buildable ground: realistic, but a poor RTS map. Gentler archetypes need their own fits (the hills and plain windows are in `tools/refs/`).
- A default 50 km world takes about 27 s for the whole pipeline.

## Climate and cover (2026-12-17, version 0.2 work): checked against what is known, not against data
The temperate preset on the fitted highlands world (a 50 km Alpine-like massif, seed 7) gives:
| | terroir | real Alps (literature) |
|---|---|---|
| treeline (highest forest) | 2120 m (25 km test world) | about 2000-2300 m |
| mean rainfall | about 1000 mm, 550 to 3500 | about 1000-1500 mm, inner valleys 500-600 mm, windward flanks above 2000 mm |
| forest share of land | 54% | about 35-45%, so a little high |
| bare rock and snow | 17% | about 20-25% with glaciers |
These are plausibility checks from published values, not a fit: there is no climate data in the repository. The rain shadow is visible (`terroir look DIR --layer precip`). Not yet checked: seasonal climate,
temperature inversions, glaciers, soil, and the arid, tropical and boreal presets beyond a mean temperature and rainfall test.

## Settlements and roads (2026-12-17): checks against what is known
On a 30 km steppe test world (seed 5): 1 city, 3 towns, 43 villages, 108 hamlets, about 200,000 people in 900 km2 (about 220 per km2, rural Europe is roughly 100 to 200); roads 292 km, 0.3 km/km2;
the town-to-town road is 1.2 times the straight line (real roads detour 1.2 to 1.4); 77 bridges. The settlements sit in the low, wetter valleys and the high ground is empty, which is how real settlement works
but gives a very uneven map to play on. Not checked: rank-size over many towns, road hierarchy against real networks, building lots (not built).
