# terroir performance spike (2026-12-17)

`spike/bench.src`: machin, 8 logical cores, 31 GB RAM (about 17 GB free). Terrain is a synthetic 7-octave ridged fbm (0..2900 m, finest wavelength about 125 m),
so compression numbers are lower bounds. Erosion constants are untuned: this measures speed and stability, not realism.

| What | 32 m (1563², 2.4M cells) | 16 m (3125², 9.8M) | 8 m (6250², 39M) |
|---|---|---|---|
| terrain noise, 1 worker | 545 ms | | |
| terrain noise, 8 workers | 141 ms | 568 ms | 2310 ms, 154 MB |
| priority-flood (fills pits, gives receivers and an order) | 263 ms | 1278 ms | 6900 ms |
| flow accumulation | 15 ms | 92 ms | 672 ms |
| one implicit stream-power step | 35-45 ms | | |
| whole drainage pass, peak memory | 42 MB | 164 MB | 651 MB |
| erosion, 100 iterations | about 40 s (0.3-0.5 s each) | est. 2.5 min | est. 13 min |

Entropy of the LOCO-I (MED) prediction residuals of the heightfield, as MiB for the whole 50 km (lower bound for an entropy coder; raw 16-bit in brackets):

| Quantisation | 32 m (4.7) | 16 m (18.6) | 8 m (74.5) |
|---|---|---|---|
| 1 m | 1.26 | 3.85 | 11.6 |
| 0.5 m | 1.53 | 4.81 | 14.9 |
| 0.25 m | 1.81 | 5.83 | 18.5 |

## What it means
1. Compute is not the bottleneck. Per-cell layers parallelise about 4x on this machine and give identical results at any worker count. A pipeline of 20 per-cell layers at 8 m is about a minute.
2. Hydrology can run at full 8 m resolution in one pass (7.6 s, 650 MB). Erosion iterations belong at 32 or 16 m; the final rivers can be re-derived at 8 m.
3. Terrain is what costs bytes. Storing 8 m terrain at 0.5 m would take about 15 MB, the whole budget, and real terrain has more fine detail than this synthetic one, so it would be more. Plan: **store the terrain at 16 m (about 5 MB) or 32 m (about 1.5 MB) and add deterministic detail to 8 m at load time**; never store the 8 m terrain.
4. float32 drainage area is exact only up to 16.7M cells; a full 8 m basin can reach 39M. Use int32 or float64 for accumulation at 8 m.
5. Determinism so far: only `+ - * / floor abs sqrt` and integer hashing are used, which are exact in IEEE arithmetic. Not yet checked on a second machine.

## Not measured
Real (not synthetic) terrain entropy; erosion realism; priority-flood with sea level and lakes; multi-core flood (it is sequential); machin on another CPU.

## Real terrain (NASA SRTM 1 arc-second, public domain; measurement only, never shipped)
Four 50 km windows resampled to a metric 32 m grid (1562²): `alps` (N46E007, 24 deg mean slope, 3.2 km relief), `hills` (Auvergne, 9 deg), `plain` (Beauce, 1.9 deg, 184 m relief) and `canyon` (Grand Canyon, 18 deg).
Whole-world MiB at 0.5 m vertical precision (raw 16-bit: 4.65 MiB at 32 m):

| | MED bound | 2nd-order predictor bound | xz on MED residuals | interpolating pyramid |
|---|---|---|---|---|
| alps | 1.66 | 1.38 | 1.63 | 1.42 |
| hills | 1.16 | 0.96 | 1.16 | 1.03 |
| plain | 0.71 | 0.67 | 0.77 | 0.68 |
| canyon | 1.53 | 1.38 | 1.49 | 1.43 |

- The machin and Python MED entropies agree exactly (5.714 bits/cell on alps), so both measurements are checked against each other.
- Real terrain at 32 m costs about what the synthetic one did (1.5 MiB). The plain is much cheaper, but its entropy is mostly SRTM sensor noise, which a generated world does not have.
- Bits per cell grow by about 1.0 for each doubling of the cell size from 32 to 128 m on rugged terrain (alps 5.71, 6.73, 7.74): a halving gains about 1 bit and costs 4x the cells.
- Plain `xz` or `bzip2` on predictor residuals lands at or below the order-0 entropy bound, so no custom entropy coder is needed to reach these sizes.
- A 2nd-order predictor beats MED by 5-17% on rugged terrain. An interpolating pyramid (even rows and columns known, odd ones predicted from decoded neighbours) is within 3-8% of the best and gives level-of-detail tiles for free.

Extrapolation of the pyramid size to finer cells (MiB, 50 km, 0.5 m precision; range = 1.0 bit gained per halving (measured) to 0.7 (if finer detail is rougher)). SRTM stops at 30 m, so 16 and 8 m are not measured:

| terrain | 32 m measured | 16 m | 8 m |
|---|---|---|---|
| alps | 1.42 | 4.5-4.9 | 13.4-16.2 |
| hills | 1.03 | 3.0-3.3 | 7.2-10.0 |
| plain | 0.68 | 1.5-1.9 | 1.5-4.3 |
| canyon | 1.43 | 4.5-4.9 | 13.5-16.3 |

## Conclusions
- Storing 8 m terrain costs about 13-16 MiB on alpine terrain (3-10 on hills), most of the budget, and real fine detail may be rougher. Keep the decision: **store 16 m (3-5 MiB on rugged terrain) or 32 m (about 1-1.5 MiB) and synthesise detail to 8 m**.
- Use the interpolating pyramid (it matches a streamed tile pyramid), a 2nd-order predictor for the residuals, and xz or zstd as the outer codec.
- 0.5 m vertical precision is finer than SRTM's own error; 1 m would save about 1 bit per cell if gameplay allows it.

## What it became (2026-12-17, terroir 0.7.0)
The plan above (store 16 or 32 m terrain, a pyramid with a 2nd-order predictor) was built as `terroir pack` and measured on the generated 50 km world at 32 m, heights in 0.25 m steps:
the terrain takes 1.52 MB (the spike estimated 1.4 MiB for real 32 m terrain at 0.5 m precision), and the whole world, with every other layer and vector, is 3.5 MB lossless against a 15 MB budget.
It stores the 32 m terrain and does not synthesise 8 m detail: that stays a consumer's decision (or a later feature).
