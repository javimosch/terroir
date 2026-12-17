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
