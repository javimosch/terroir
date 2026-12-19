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
- Visually the result is uniformly rugged.
- Only about 15% of an alpine world is buildable ground: realistic, but a poor RTS map. Gentler archetypes need their own fits (the hills and plain windows are in `tools/refs/`).
- A default 50 km world takes about 27 s for the whole pipeline.

## Climate and cover (2026-12-17, version 0.2 work): checked against what is known, not against data
The temperate preset on the fitted highlands world (a 50 km Alpine-like massif, seed 7) gives:
| | terroir | real Alps (literature) |
|---|---|---|
| treeline (highest forest) | 2120 m (25 km test world) | about 2000-2300 m |
| mean rainfall | about 1000 mm, 550 to 3500 | about 1000-1500 mm, inner valleys 500-600 mm, windward flanks above 2000 mm |
| forest share of land | 44% (0.12) | about 35-45%, so a little high |
| bare rock and snow | 17% | about 20-25% with glaciers |
These are plausibility checks from published values, not a fit: there is no climate data in the repository. The rain shadow is visible (`terroir look DIR --layer precip`). Not yet checked: seasonal climate,
temperature inversions, glaciers, soil, and the arid, tropical and boreal presets beyond a mean temperature and rainfall test.

## Settlements and roads (2026-12-17): checks against what is known
On a 30 km steppe test world (seed 5): 1 city, 3 towns, 43 villages, 108 hamlets, about 200,000 people in 900 km2 (about 220 per km2, rural Europe is roughly 100 to 200); roads 292 km, 0.3 km/km2;
the town-to-town road is 1.2 times the straight line (real roads detour 1.2 to 1.4); 77 bridges. The settlements sit in the low, wetter valleys and the high ground is empty, which is how real settlement works
but gives a very uneven map to play on. Roads are smoothed since 0.11 (share of length along grid directions 54% to 14%). Not checked: rank-size over many towns, road hierarchy against real networks, building lots (built since: districts, avenues, plaza; plausible, not compared with real plans).

## Fits baked into 0.9.0 (2026-12-17)
Random search on full 50 km worlds, five rounds of 16 candidates, then three unseen seeds. `tools/fits/*.json` hold the parameters, `tools/refs/*.json` the real statistics (from SRTM, numbers only).
A new knob, `--rejitter`, adds fresh cell-scale noise at every erosion iteration; with it the share of river length running straight along the grid fell from 19% to 6% in the highlands fit (the real Alps window: 0.8 to 5.8%).
| archetype | against | slope mean / p95 (target) | hypsometric integral (target) | drainage density (target) | loss, fit / unseen seeds |
|---|---|---|---|---|---|
| highlands | Alps window | 21.5-22.5 / 47 (24.3 / 46) | 0.36-0.38 (0.36) | 0.53-0.56 (0.39) | 1.8 / 2.0 |
| steppe | Auvergne hills window | 6.6-7.8 / 18-19 (8.5 / 20) | 0.31-0.39 (0.30) | 0.53-0.56 (0.48) | 2.8 / 4.5 |
| coast | Dalmatia coast window, sea level 0.5 | 9.6-10.7 / 29-32 (9.3 / 26) | 0.30-0.31 (0.23) | 0.41-0.44 (0.15) | 6.7 / 7.4 |
What the fits do not do:
- **steppe**: the relief span is about 380 m against 1325 m in the real window, so it is a gentle plain with the slopes of hills, not the hills themselves. The unseen seeds are noticeably worse than the fit seed (loss 4.5 against 2.8); the bifurcation ratio swings between 2.5 and 5.8.
- **coast**: drainage density is far too high (0.41 against 0.15, the real coast is karst with few surface rivers) and the hypsometric integral is high. It is the weakest fit; treat it as a plausible coast, not a Dalmatian one.
- **highlands**: drainage density is still 0.53 against 0.39, and the bifurcation ratio is 2.2-2.9 against 3.4.

## Steppe refit and a coast refit not baked (0.14.0, 2026-12-19)
The search now scores every candidate on two worlds (the fit seed and another) and averages the losses, and relief span carries 2.5 times the old weight, so the loss is not comparable with the 0.9.0 fits. To compare, the 0.9.0 fits were scored under the new loss on the same three unseen seeds:
| archetype | loss on unseen seeds, 0.9.0 values | refit | baked |
|---|---|---|---|
| steppe (Auvergne hills window) | 5.60 | 4.47 | yes |
| coast (Dalmatia window, land fraction term left out) | 5.54 | 5.29 | no: a 5% gain is inside the seed-to-seed noise |
Steppe now: mean slope 7.9-8.5 degrees (target 8.5; was 6.6-7.8), 95th percentile 23-25 (target 20; was 18-19, so a little worse), hypsometric integral 0.34-0.35 (0.30), drainage density 0.57-0.59 (0.48), relief span about 380-450 m against 1325 m in the window (was about 380): the relief is still a third of the real window, the fit could not raise it without raising the slopes above the window's. Default relief 634 m (was 362 m).
The refit coast parameters are kept in `tools/fits/coast-dalmatia-refit-not-baked.json`. Coast drainage density is still 0.44 against 0.15 (karst), unchanged.
