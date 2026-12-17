# World format, version 0 (terroir-0)

A world is a folder. Every layer is plain data a renderer or simulation can read; there are no pictures in it. Version 0 is deliberately simple and inspectable;
the compact format (see SPIKE below) comes next.

```
world.json                 manifest: format "terroir-0", name, archetype, seed, n (cells per side), cell_m, size_m, sea, h_min, h_max, river_km2, lake_count, layers, vectors
layers/height.u16.z        zlib(n*n little-endian u16), row 0 north, x east; metres = h_min + v / 65535 * (h_max - h_min)
layers/lakes.u8.z          zlib(n*n u8), 1 where the cell is in a lake
vectors/rivers.json        {"format","units":"metres","pts":"x,y,z,width","rivers":[{"order":Strahler,"pts":[[x,y,z,width],...]}]}  x east, y south, from the world's north-west corner
preview.png                optional, `gen --look`
```

Rivers are polylines from a head or a confluence to the next confluence or the outlet, with the Strahler order and the width at each vertex
(hydraulic geometry from the drainage area). Heights under rivers are the river surface.

## What is planned (not built)
biome and soil, vegetation density and stands, climate, settlements, road graph, building lots, resources, nav classes and chokepoints, world edits;
the compact tile pyramid (interpolating pyramid with a 2nd-order predictor, 16 m stored and 8 m detail synthesised: spike/RESULTS.md); an `export ogworld` verb
for Open Ground's streamer (`ogworld-1`: 2 km regions, 257 x 257 u16 posts, shared edge posts, zlib).
