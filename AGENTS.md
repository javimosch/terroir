# AGENTS.md

terroir: world generation for RTS games as simulation data. machin (MFL), one static binary.

## Layout
- `src/noise.src` deterministic value noise; `src/terrain.src` archetype base heights, priority-flood, accumulation, stream-power erosion, diffusion; `src/hydro.src` lakes, rivers, Strahler order, main stem;
  `src/stats.src` slope, hypsometry, Hack; `src/look.src` the 2D preview; `src/png.src`; `src/main.src` the CLI; `src/telemetry.src` and `src/update.src` (same modules as the other MDT tools, renamed).
- `spike/` the performance and real-terrain compression measurements (`RESULTS.md`); `tests/cli.sh`, `tests/telemetry.py`.
- `docs/REALISM.md` real-vs-generated numbers, `docs/FORMAT.md` the world folder.

## Build and verify
```sh
./build.sh && tests/cli.sh
~/ai/cli-spec-conformance/cli-spec-conformance check ./terroir --specs output,guide   # 19/19 at 0.1.0
./terroir gen --size 25 --out /tmp/w --look      # then LOOK at /tmp/w/preview.png: numbers alone missed the straight-river artefacts
```
Always set `TERROIR_TELEMETRY=0` when testing.

## Gotchas
- machin: no 3-part `for`, no closures, `} else if` on one line, `exec` returns three values, `:=` is function scoped (one name, one type per function), structs are passed by value (pointers from `alloc` are shared).
- Lake detection needs the fresh (unquantised) heights; `look` and `stats` read the saved lake layer instead.
- Steepest-descent flow on a smooth slope locks onto the 8 grid directions: cell-scale jitter, hillslope diffusion and kilometre-scale rolling relief are what keep rivers from running ruler-straight. Look at a preview after any change to terrain code.
- Real DEM windows (SRTM) are measurement only: never commit them.
