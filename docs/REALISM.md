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
| terroir highlands before the fit (0.1.0), seed 7 | 7.6 / 19 | 0.26 | 0.58 | 2.5 | 0.57-0.59 |
| **terroir highlands, fitted to the Alps window**, seed 7 | **24.1 / 46** | **0.24** | **0.60** | **2.2** | **0.58-0.60** |

## The fit (`tools/fit`, `tools/fits/highlands-alps.json`)
`tools/fit ARCH REF.json` searches the realism knobs (relief, erosion strength, diffusion and its passes, rolling relief, jitter, talus angle, thermal passes) by running full 50 km worlds
8 at a time and scoring them against a reference's statistics (mean and 95th percentile slope, hypsometric integral, drainage density, Hack's exponent, relief span, bifurcation ratio).
The winner is then run on three seeds the search never saw. It takes about 30 minutes for 8 rounds of 16 worlds.

Highlands against the Alps window, seed 7 / three unseen seeds:

| | target | fitted | unseen seeds |
|---|---|---|---|
| slope mean (deg) | 24.3 | 24.1 | 23.8-24.1 |
| slope p95 (deg) | 46 | 46 | 46 |
| relief span (m) | 3157 | 3182 | 2966-3529 |
| Hack's exponent | 0.57 | 0.58 | 0.57-0.60 |
| hypsometric integral | 0.36 | 0.24 | 0.20-0.25 |
| drainage density | 0.39 | 0.60 | 0.59-0.61 |
| bifurcation ratio | 3.4 | 2.2 | 2.5-2.6 |

The first fit, with only linear diffusion to smooth the land, could not reach the Alpine slope at all (4.6 degrees mean): smoothing was the only way it could hold the drainage density, and it flattens everything.
Adding **thermal erosion** (material slides only where a slope exceeds the angle of repose, so steep faces stay steep) removed that limit. Slope, relief and Hack's law now fit and hold on new seeds.

What is still wrong, 2026-12-17:
- **Hypsometric integral 0.24 against 0.36 and drainage density 0.60 against 0.39.** The land is too dissected and its high ground too concentrated: the base shape is a single massif and the valleys are too closely spaced. Shape knobs (massif radius and exponent) and more erosion iterations are the next things to fit.
- Visually the result is uniformly rugged, with a faint diagonal combing on the hillsides (square-grid flow routing) and some lakes pressed against the map edge.
- Only `highlands` is fitted. `coast` and `steppe` still use the first guesses.
- A fitted world takes about 53 s (thermal passes), not 31 s.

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
