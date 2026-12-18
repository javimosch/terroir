# AGENTS.md

terroir: world generation for RTS games as simulation data. machin (MFL), one static binary.

## Layout
- `src/noise.src` deterministic value noise; `src/terrain.src` archetype base heights, priority-flood, accumulation, stream-power erosion, diffusion; `src/hydro.src` lakes, rivers, Strahler order, main stem;
  `src/stats.src` slope, hypsometry, Hack; `src/look.src` the 2D preview; `src/lots.src` building lots; `src/rts.src` nav flags and candidates; `src/settle.src` settlements and roads; `src/exp.src` the generic export; `src/pack.src` the lossless pack (pyramid height codec); `src/png.src`; `src/main.src` the CLI; `src/telemetry.src` and `src/update.src` (same modules as the other MDT tools, renamed).
- `tools/fit.src` the fit loop (build with `tools/build.sh`; run `tools/bin/fit highlands tools/refs/alps.json --out ...`, about 30 minutes); `tools/refs/*.json` statistics of real SRTM windows (numbers only); `tools/fits/` the winning parameters and their validation.
- `spike/` the performance and real-terrain compression measurements (`RESULTS.md`); `tests/cli.sh`, `tests/telemetry.py`.
- `docs/REALISM.md` real-vs-generated numbers, `docs/FORMAT.md` the world folder.

## Build and verify
```sh
./build.sh && tests/cli.sh
~/ai/cli-spec-conformance/cli-spec-conformance check ./terroir --specs output,guide   # 19/19 at 0.1.0
./terroir gen --size 25 --out /tmp/w --look      # then LOOK at /tmp/w/preview.png: numbers alone missed the straight-river artefacts
```
Always set `TERROIR_TELEMETRY=0` when testing.

## Windows
`MACHIN_WIN_OPENSSL=$(tools/fetch-win-openssl.sh) ./build.sh --windows` makes `terroir.exe` (zig cross-compile; the OpenSSL is msys2's ucrt64 package, pinned by sha256). `tests/win.sh` runs it under wine: the same seed gives byte-identical worlds on Linux and Windows, plus pack, export, install and update --check. `release.sh` builds and tests it and attaches it (`NO_WINDOWS=1` skips). On Windows `update.src` uses no `exec` (the runtime's Windows exec writes to `\tmp`), only file builtins, so `update` cannot replace a running exe yet; `OS=Windows_NT` is the platform test.

## Viewer
`tools/view/view.src` is the fly-over viewer (machin + raylib FFI, `tools/view/build.sh`). Verify it with `terroir-view W --cam ... --shot FILE.png` (writes the PNG into the working directory) and `--tour 30` for frame times; it needs `DISPLAY=:0`. It is not part of `build.sh` or the release binary. `tools/view/test.sh` checks it with real X input on Xvfb (never on the real display: it would type into your windows).

## Web demo
`docs/demo/index.html` is a WebGL 2 page (data baked by `tools/web/bake.py`, rebuilt by `tools/site.sh`). `NODE_PATH=$HOME/node_modules node tools/web/test_demo.js` tests its controls in headless Chrome; the page exposes `window.__cam()` for that.

## Release
`NOTES="..." ./release.sh` (tests, static build, push, GitHub release with the binary and its sha256). The Pages site is `docs/`: `tools/site.sh` regenerates it from real output (needs the `terroir` binary, `tools/build.sh site`, ffmpeg and jq). MIT, single public repo `javimosch/terroir`.

## Gotchas
- The realism knobs per archetype live in `default_knob` (terrain.src) and the highlands relief default in `cmd_gen`; they come from a fit, so change them with a new fit, not by hand. Do not delete the `thermal` function when editing the file tail (it once got swallowed by a bulk replace).
- machin: no 3-part `for`, no closures, `} else if` on one line, `exec` returns three values, `:=` is function scoped (one name, one type per function), structs are passed by value (pointers from `alloc` are shared).
- Lake detection needs the fresh (unquantised) heights; `look` and `stats` read the saved lake layer instead.
- Steepest-descent flow on a smooth slope locks onto the 8 grid directions: cell-scale jitter, hillslope diffusion and kilometre-scale rolling relief are what keep rivers from running ruler-straight. Look at a preview after any change to terrain code.
- Real DEM windows (SRTM) are measurement only: never commit them.
