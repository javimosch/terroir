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
| **terroir highlands, 50 km, seed 7** | **7.6 / 19** | **0.26** | **0.58** | **2.5** | **0.57-0.59** |

What the numbers say, 2026-12-17 (version 0.1.0):
- **Good:** Hack's law (main stem length against basin area, L = 1.4 A^h) lands on 0.57-0.59, where real basins give about 0.6; the river network has the right order structure.
- **Too gentle:** the "highlands" archetype is as steep as the Auvergne hills, not the Alps. Relief, erosion strength and diffusion need fitting to the reference windows (planned: a fit loop, as for refrain's sounds).
- **Low hypsometric integral** (0.26 against 0.30-0.50): the land is too dissected, with too little high ground left.
- **Lake detection** only means something on generated heights (a filled depression is a flat exactly epsilon above its receiver). On a real DEM the integer-metre quantisation makes false flats, so ignore `lakes` in `measure`.

Not measured yet: valley cross-section shape, river sinuosity, ridge spacing, vegetation, settlements (none exist yet).
