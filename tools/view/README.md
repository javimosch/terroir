# terroir-view

A quick 3D fly-over of a terroir world, to see what a seed made without an engine. It reads the world folder directly and draws the whole 50 x 50 km.

```sh
tools/view/build.sh                           # needs machin, a C compiler, OpenGL and X11; vendors raylib 5.0's prebuilt static release
tools/view/terroir-view w                     # w is a folder made by `terroir gen`
tools/view/terroir-view w --state s.json   # also writes the camera and the toggles to s.json (used by the test)
tools/view/terroir-view w --cam 44480,9500,700,180,-20 --shot look.png    # one frame to a PNG (x, y, metres above ground, yaw, pitch in degrees)
tools/view/terroir-view w --tour 30           # a 30 s loop at 3 km/s, prints the frame times as JSON
```

Mouse looks, `W A S D` move, `Q`/`E` down and up, `Shift` x8, `Ctrl` x40, the wheel changes the base speed (20 to 6000 m/s), `N` names, `L` lots, `P` props, `G` stay above the ground, `O` overview of the whole map (from 1.04 x its size), `H` help, `Esc` quits.

What it draws: terrain in 1 km chunks that get coarser with distance (32, 64, 128, 256, 512 and 1024 m between vertices) with skirts so neighbours never crack; land-cover colours with a fixed light from the north-west baked in;
rivers (order 2 and up), roads and settlement ground baked into the colours; the lots within 800 m as boxes; low-poly trees (conifer cones and broadleaf domes, scattered per 64 m cell from the tree cover within 1700 m, `--tree-range M` or `trees.range_m` and `trees.max_per_cell` in scene.json; `--tree-range 0` for none); names (settlements, peaks, lakes, and regions when you are high) that do not overlap, and street and avenue names when you are under 900 m and within 800 m of them, drawn along their street (never upside down) and fading out with distance.

Measured on this machine (an integrated GPU, 1280 x 720, 2026-12-18): a 30 s tour of a default 50 km world at about 3 km/s held 8.3 ms a frame on average and 9.3 ms at worst (the 120 fps cap), refining 4 chunks a frame throughout.
Not measured: other GPUs, a window larger than 1280 x 720.

What it is not: a renderer. There is no water shading, no sky beyond a gradient, no fog, and the light is baked, so a ridge does not shade as you turn. Linux and X11 only; it links the system OpenGL, so it is not part of the release binary and is built from source.

## Lots in three tiers
Lots are grouped in 512 m cells. Within `--mid-range` (default 5 km) a cell is one mesh of its lots' boxes (built as it comes into range, 8 per frame), one draw call per cell; out to `--far-range` (default 30 km) a cell is a single block with the mean height of its lots; beyond that nothing. This replaced drawing up to 2,500 boxes within 800 m: a whole city is now in view. `--state` reports `cells` and `far_blocks`.
Measured under software OpenGL (Xvfb, a loaded machine): a generated 100 x 100 km world (261,593 lots, 3,000 settlements, made by `terroir gen --size 100 --iterations 6 --settlements dense`: 475 s and 8.9 GB) draws at 350 m, 2.5 km and 9 km with 117-124 cells and 351-1,112 far blocks in view, 145 props near the camera. The viewer needed 4.7 GB to load that world and draw one frame with every chunk built (`--shot`) until the colour bake stopped allocating a table per cell: now 0.6 GB without props and 1.1 GB with the 13 prop models (`TERROIR_VIEW_MEM=1` prints the memory at each stage). Not measured: frame rate on a GPU on that world.

## scene.json
If the world folder has a [scene.json](../../docs/SCENE.md), the viewer reads the distances from it (`lod.near_m`, `mid_m`, `far_m`), the props file, models folder and `hide_lots`, and the preset chosen with `--preset NAME` overrides the distances (`presets.NAME.lod`). A flag beats the preset, the preset beats the file, the file beats the defaults. The pixel look: `render_scale` (the 3D pass is drawn in a smaller texture and stretched to the window) and `filter` (`nearest` for hard pixels), from the preset or with `--render-scale X --filter nearest|linear`. What the viewer does not draw (fx, the tree models named in `trees.models` (procedural trees are drawn instead), `texture_max_px`) is listed once on stderr.

## Props
A world folder may hold `props.json` and a folder of `.glb` files: `{"models":"props","places":[{"name":"tower","x":9158.0,"y":15700.0,"yaw":30}]}`, with `x`, `y` in map metres (x east, y south, like the lots) and `yaw` in degrees, turned the way the lots are. Each distinct file is loaded once (raylib's own glTF loader) and drawn within `--prop-range` metres (default 500); a lot with a prop on it (within 2 m) is never drawn as a box: the prop stands in as its bounding box beyond the range (out to 4 km) and as the model inside it. `"hide_lots":true` hides the boxes of every settlement that has a prop on a lot, so the props are the city; beyond the range each prop is then drawn as one dark block of its bounding box (up to 4 km), so the skyline stays. A name with no file is skipped with a message. `P` toggles props. raylib's default drawing has no lights, normal maps or emissive, so glowing windows do not glow here: this is the cheap path. `--state` also reports `props` and `props_drawn`.
Measured on a real GPU (the integrated Intel Xe of the development laptop, 1280 x 720, 2026-12-19, read from the fps counter by the owner): about 32 fps, stable, flying around a 1 km2 district of 733 pignon buildings (17 model types, 450 m near range, the rest as cell meshes and blocks). With the same district rebuilt for a game (pignon `make --lod 1`, pictures cut to 256 px by `diavolo shrink`: 742,500 to 179,460 triangles and 155 to 37.5 MB over the 17 models) the owner read about 120 fps on the same laptop. Not measured: the 100 km world on a GPU, or a longer or faster flight. A 224 k-triangle tower is too heavy to be a prop (see the lower-detail question).

## Tested with real input
`tools/view/test.sh` builds the viewer, makes a small world and drives it on a private virtual display (Xvfb, so your screen is never touched): it renders a frame and checks it is not blank, then sends real X key, wheel and pointer events (python-xlib, XTEST) and reads the camera back through `--state FILE`.
21 checks (2026-12-18): W, S, A, D, Q, E move the right way; Shift is x8 and Ctrl x40 (measured 8.6 and 40.4); the wheel changes the speed by 1.25 a notch; the mouse turns 0.0025 rad a pixel and the pitch stops short of straight up; O, N, L, H, G and Esc work.
The test fails when the viewer is wrong: against a build with swapped strafe keys, Shift at x3 and H disabled it reported exactly those three failures.
Not covered: the feel of the controls on a real mouse and GPU.

The web demo has the same kind of test: `NODE_PATH=... node tools/web/test_demo.js` serves `docs/` and drives `demo/index.html` in headless Chrome with Playwright keyboard, wheel, mouse and touch events, reading the camera back through `window.__cam()` (23 checks: movement directions, speeds as metres per simulated second so the slow software renderer does not matter, Shift x8.0 and Ctrl x40.0 exactly, wheel 1.2 a notch, mouse 0.5 rad per 200 px, pitch limit, N, O, T, the two buttons, the touch pad and no console errors or horizontal overflow at 390 px; `--break` serves a copy with three planted bugs and the test reports exactly those three).
One thing it cannot test: headless Chrome refuses pointer lock, so the mouse check makes the page believe it holds the lock and tests the handler, not the lock request.

## In the browser
`docs/demo/index.html` is a WebGL 2 port of the same idea for the project site: `tools/web/bake.py WORLD OUT` bakes a world into 1.8 MB (heights at 64 m, the land-cover preview as the colours, and the names), and the page flies over it with the same controls. It shows terrain, rivers, roads, streets, houses (the lots, as boxes within 3 km), street names along their streets, trees (low-poly conifers and broadleaf domes within 1.7 km, scattered per 64 m cell from the baked tree cover) and names; the desktop viewer draws the same kind of trees.
