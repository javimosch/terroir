# terroir-view

A quick 3D fly-over of a terroir world, to see what a seed made without an engine. It reads the world folder directly and draws the whole 50 x 50 km.

```sh
tools/view/build.sh                           # needs machin, a C compiler, OpenGL and X11; vendors raylib 5.0's prebuilt static release
tools/view/terroir-view w                     # w is a folder made by `terroir gen`
tools/view/terroir-view w --cam 44480,9500,700,180,-20 --shot look.png    # one frame to a PNG (x, y, metres above ground, yaw, pitch in degrees)
tools/view/terroir-view w --tour 30           # a 30 s loop at 3 km/s, prints the frame times as JSON
```

Mouse looks, `W A S D` move, `Q`/`E` down and up, `Shift` x8, `Ctrl` x40, the wheel changes the base speed (20 to 6000 m/s), `N` names, `L` lots, `G` stay above the ground, `O` overview from 52 km, `H` help, `Esc` quits.

What it draws: terrain in 1 km chunks that get coarser with distance (32, 64, 128, 256, 512 and 1024 m between vertices) with skirts so neighbours never crack; land-cover colours with a fixed light from the north-west baked in;
rivers (order 2 and up), roads and settlement ground baked into the colours; the lots within 800 m as boxes; names (settlements, peaks, lakes, and regions when you are high) that do not overlap, and street and avenue names when you are under 900 m and within 800 m of them.

Measured on this machine (an integrated GPU, 1280 x 720, 2026-12-18): a 30 s tour of a default 50 km world at about 3 km/s held 8.3 ms a frame on average and 9.3 ms at worst (the 120 fps cap), refining 4 chunks a frame throughout.
Not measured: other GPUs, a window larger than 1280 x 720.

What it is not: a renderer. There is no water shading, no trees, no sky beyond a gradient, no fog, and the light is baked, so a ridge does not shade as you turn. Linux and X11 only; it links the system OpenGL, so it is not part of the release binary and is built from source.

## In the browser
`docs/demo/index.html` is a WebGL 2 port of the same idea for the project site: `tools/web/bake.py WORLD OUT` bakes a world into 1.8 MB (heights at 64 m, the land-cover preview as the colours, and the names), and the page flies over it with the same controls. It shows terrain, rivers, roads, streets, houses (the lots, as boxes within 3 km), trees (low-poly conifers and broadleaf domes within 1.7 km, scattered per 64 m cell from the baked tree cover) and names; the desktop viewer does not draw trees yet.
