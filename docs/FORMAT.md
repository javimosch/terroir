# World format, version 0 (terroir-0)

A world is a folder. Every layer is plain data a renderer or simulation can read; there are no pictures in it. Version 0 is deliberately simple and inspectable;
the compact format (see SPIKE below) comes next.

```
world.json                 manifest: format "terroir-0", name, archetype, seed, n (cells per side), cell_m, size_m, sea, h_min, h_max, river_km2, lake_count, every knob used,
                           climate {preset, t0, p0, lapse, wind_from}, climate_cell_m, climate_n, tree_cell_m, tree_n, climate_stats, layers, vectors
layers/height.u16.z        zlib(n*n little-endian u16), row 0 north, x east; metres = h_min + v / 65535 * (h_max - h_min)
layers/lakes.u8.z          zlib(n*n u8), 1 where the cell is in a lake
layers/climate_temp.u8.z   zlib((n/4)^2 u8), mean annual temperature at 4 cells (128 m): C = v / 3 - 40
layers/climate_precip.u8.z zlib((n/4)^2 u8), mean annual rainfall at 128 m: mm = v * 16
layers/landcover.u8.z      zlib(n*n u8), per cell: 0 sea, 1 lake, 2 snow and ice, 3 bare rock, 4 alpine meadow and tundra, 5 conifer forest, 6 broadleaf forest,
                           7 mixed forest, 8 grassland, 9 scrub, 10 desert, 11 wetland
layers/tree_conifer.u8.z   zlib((n/2)^2 u8), conifer tree cover 0..255 at 2 cells (64 m): the density a renderer scatters trees from
layers/tree_broadleaf.u8.z same for broadleaf trees
vectors/rivers.json        {"format","units":"metres","pts":"x,y,z,width","rivers":[{"order":Strahler,"pts":[[x,y,z,width],...]}]}  x east, y south, from the world's north-west corner
vectors/settlements.json  {"format","units":"metres","settlements":[{"id","name","kind":"city|town|village|hamlet","x","y","z","pop","r" (radius of the built-up area),"rot"}]}
vectors/roads.json         {"format","units","pts":"x,y,z","roads":[{"class":"highway|main|secondary|local","w":width m,"length_km","pts":[[x,y,z],...]}]}, routed on a 128 m grid and thinned to the turns
vectors/bridges.json       {"bridges":[{"x","y","heading":degrees,"span":river width m,"class","w":road width m}]}, where a road crosses a river of Strahler order 2 or more
layers/roads.u8.z          zlib((n/4)^2 u8), the road class on the 128 m grid: 0 none, 1 highway, 2 main, 3 secondary, 4 local
layers/nav.u8.z            zlib(n*n u8), flags per cell: 1 foot, 2 wheels, 4 tracks, 8 buildable, 16 forest cover, 32 ford (a river of order 1 or 2 that a unit can wade; such a cell also has foot)
candidates.json            what the game may choose from; terroir only proposes: {"chokepoints":[{type: bridge|junction|pass, x, y, width_m, width_class narrow|medium|wide, ...}],
                           "airfields":[{x,y,z,flat_percent}], "resources":[{type: stone|timber|farmland|ore, x,y,z}], "starts":[{settlement,x,y,buildable_km2_within_2_5km,forest_percent}], "nav_flags"}
preview.png                optional, `gen --look`; `look --layer height|landcover|temp|precip|trees` draws roads and settlements over any layer
```

Rivers are polylines from a head or a confluence to the next confluence or the outlet, with the Strahler order and the width at each vertex
(hydraulic geometry from the drainage area). Heights under rivers are the river surface.

## What is planned (not built)
soil, tree stands for gameplay, building lots inside settlements, a better balanced start search, world edits (craters, ruins);
the compact tile pyramid (interpolating pyramid with a 2nd-order predictor, 16 m stored and 8 m detail synthesised: spike/RESULTS.md);
generic interchange exports so any engine can read a world without knowing terroir: tiled 16-bit PNG heightmaps, PNG masks for land and tree cover, GeoJSON for rivers, roads and settlements.

## Who reads this format
The format above is the contract. terroir does not adopt any one game's or engine's schema. A game that wants its own world format (tiles, zone files, region graphs) writes an importer on its own side that reads
`terroir-0` (or a generic export), the same way it would read any other data source. terroir takes feature requests like any tool, and decides them on its own roadmap.

## How the climate is made
Temperature falls with height (a lapse rate, 6.5 C per km), is a little warmer on south-facing slopes and has a small noise. Rain is carried by a prevailing wind along lines across the map: the air keeps a
reservoir of moisture that a slope forces out (lift measured over a 2 km baseline, so rain follows ranges and not 30 m bumps), water refills it, and a floor of frontal rain is never lost.
That gives wet windward flanks and a rain shadow behind a range. Land cover is decided per cell from temperature, rainfall, slope and drainage (snow below -4 C, a treeline at 1 C,
bare rock on slopes over 42 degrees, forest by temperature and moisture with conifers cold and broadleaf warm, grass, scrub or desert when dry, wetland on flat land with big drainage).

## How settlements and roads are made
Every 128 m cell gets a suitability for living: flat ground (slope under 11 degrees), low rather than high, water within about 600 m (a river of order 2 or more), fertile land cover, not water, snow or rock.
Settlements are placed by tier, each tier taking the best remaining places and blocking its neighbours: one city (about 60 to 120 thousand people, 20 km from anything else of its tier), towns (7 km apart,
populations falling off like rank to the power -0.8), villages (2 km apart) and hamlets (0.8 km apart); the count scales with area (about 8 towns, 120 villages and 300 hamlets in 2,500 km2 at "normal").
Roads are A* routes over a cost grid (slope squared, forest, scrub and wetland costs, a toll for crossing a river by its order, impassable water, rock and cliffs) that reuse existing roads at a quarter of the cost,
so trunk routes form on their own: city and towns are joined by a minimum spanning tree (highways at the city, main roads between towns), then each village and hamlet joins the nearest connected settlement.

## How the RTS candidates are made
Nav flags come from slope and land cover per 32 m cell (foot under 40 degrees, wheels under 16, tracks under 26, building ground under 10 degrees; never on water, snow, bare rock or wetland for vehicles).
Chokepoints: a bridge where a road crosses a river 12 m wide or more; a junction where three or more roads meet; a pass where a road reaches a local height maximum with a 60 m or deeper drop around it. Each carries the width of the clear corridor across it.
Airfields are flat discs (under 2.5 degrees over 96% of about 800 m across) within 10 km of a town. Resources are deterministic from terrain and a hash: stone in bare rock, timber in forest, farmland on flat fertile ground, ore in high rock.
Start candidates are four settlements chosen farthest apart, each reported with its buildable area and forest share within 2.5 km, so an unbalanced map is visible as a large `start_buildable_cv` in the statistics. This is a first cut, not a balancing algorithm.
