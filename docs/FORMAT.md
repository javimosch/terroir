# World format, version 0 (terroir-0)

What is put on a world and how to draw it (props, trees, fx, distance tiers, presets) is a separate draft: [SCENE.md](SCENE.md).

A world is a folder. Every layer is plain data a renderer or simulation can read; there are no pictures in it. Version 0 is deliberately simple and inspectable;
the compact format (see SPIKE below) comes next.

```
world.json                 manifest: format "terroir-0", name, archetype, seed, n (cells per side), cell_m, size_m, sea, h_min, h_max, river_km2, lake_count, every knob used,
                           climate {preset, t0, p0, lapse, wind_from}, climate_cell_m, climate_n, tree_cell_m, tree_n, climate_stats, layers, vectors
layers/height.u16.z        zlib(n*n little-endian u16), row 0 north, x east; metres = h_min + v / 65535 * (h_max - h_min). Values are multiples of h_step (0.25 m, or more for a very tall world): h_max is the top of the quantised range, `height_max` is the real highest cell
layers/lakes.u8.z          zlib(n*n u8), 1 where the cell is in a lake
layers/climate_temp.u8.z   zlib((n/4)^2 u8), mean annual temperature at 4 cells (128 m): C = v / 3 - 40
layers/climate_precip.u8.z zlib((n/4)^2 u8), mean annual rainfall at 128 m: mm = v * 16
layers/landcover.u8.z      zlib(n*n u8), per cell: 0 sea, 1 lake, 2 snow and ice, 3 bare rock, 4 alpine meadow and tundra, 5 conifer forest, 6 broadleaf forest,
                           7 mixed forest, 8 grassland, 9 scrub, 10 desert, 11 wetland
layers/tree_conifer.u8.z   zlib((n/2)^2 u8), conifer tree cover 0..255 at 2 cells (64 m): the density a renderer scatters trees from
layers/tree_broadleaf.u8.z same for broadleaf trees
vectors/rivers.json        {"format","units":"metres","pts":"x,y,z,width","rivers":[{"order":Strahler,"pts":[[x,y,z,width],...]}]}  x east, y south, from the world's north-west corner
vectors/settlements.json  {"format","units":"metres","settlements":[{"id","name","kind":"city|town|village|hamlet","x","y","z","pop","r" (radius of the built-up area),"rot"}]}
vectors/roads.json         {"format","units","pts":"x,y,z","roads":[{"class":"highway|main|secondary|local","w":width m,"length_km","pts":[[x,y,z],...]}]}, routed on a 128 m grid, then smoothed (see "How settlements and roads are made") and thinned to the turns
vectors/bridges.json       {"bridges":[{"x","y","heading":degrees,"span":river width m,"class","w":road width m}]}, where a road crosses a river of Strahler order 2 or more
vectors/lots.json          {"format":"terroir-lots-0","units":"decimetres","lot":"x,y,width,depth,rotation_deg,floors,programme","street":"x0,y0,x1,y1","settlements":[{"id","kind","angle_deg","street_w","streets":[[x0,y0,x1,y1],...],"avenue_w","avenues":[[x0,y0,x1,y1],...],"main_streets":[[[x,y],...],...],"links":[[[x,y],...],...],"lots":[[x,y,w,d,rot,floors,programme],...]}]}
props.json (optional, not made by `terroir gen`)  {"models":"props","hide_lots":false,"places":[{"name","x","y","yaw"}]}: models placed on the map for `terroir-view`; `name` is `models/name.glb` next to the world folder's `props.json`, `x`,`y` are map metres like the lots, `yaw` is degrees turned like a lot's rotation.
                           (0.16.0, additive: `terroir-lots-0` readers that ignore them still work) `main_streets` are the avenues bowed sideways, as polylines of [x,y] decimetre points (a hamlet has none); `links` are polylines from each road that enters a settlement (its coarse road cells just outside the radius) to the nearest end of the main streets, so that streets meet the road network.
                           `streets` are the sides of the blocks that exist (a village is one grid; a town or city is a patchwork of districts at slightly different angles, with seams between them, two main avenues and a plaza in a city). programme: 0 house, 1 apartment, 2 shop, 3 office, 4 factory, 5 warehouse, 6 farmhouse, 7 barn, 8 church, 9 civic. A lot is a place for a building, not the building.
vectors/names.json         {"format":"terroir-names-0","sector_grid":{cols,rows,square_m,label},"regions":[{id,name,kind,x,y,area_km2,mean_height_m,site}],"rivers":[{index,name}],"lakes":[{name,x,y,area_km2}],
                           "peaks":[{name,x,y,z}],"passes":[{name,x,y,z}],"roads":[{index,name,ref,class}],"bridges":[{index,name}],"landmarks":[{kind: pass|airfield|peak|lake|bridge,name,x,y}],
                           "settlements":[{id,sector,region,"avenues":[names],"streets":{"names":[...],"of":[name index per entry of that settlement's lots.json "streets", -1 for none]},"quarters":[names],quarter_rule}]}
                           `index` is the position in the array of the same name in vectors/*.json; settlements are in the order of settlements.json and lots.json. Made-up names, deterministic from the seed.
layers/regions.u8.z        zlib((n/4)^2 u8), the region id per 128 m cell (the id in names.json "regions", 0 none)
layers/roads.u8.z          zlib((n/4)^2 u8), the road class on the 128 m grid: 0 none, 1 highway, 2 main, 3 secondary, 4 local
layers/nav.u8.z            zlib(n*n u8), flags per cell: 1 foot, 2 wheels, 4 tracks, 8 buildable, 16 forest cover, 32 ford (a river of order 1 or 2 that a unit can wade; such a cell also has foot)
candidates.json            what the game may choose from; terroir only proposes: {"chokepoints":[{type: bridge|junction|pass, x, y, width_m, width_class narrow|medium|wide, ...}],
                           "airfields":[{x,y,z,flat_percent}], "resources":[{type: stone|timber|farmland|ore, x,y,z}], "starts":[{settlement,x,y,buildable_km2_within_2_5km,forest_percent}], "nav_flags"}
preview.png                optional, `gen --look`; `look --layer height|landcover|temp|precip|trees` draws roads and settlements over any layer
```

Rivers are polylines from a head or a confluence to the next confluence or the outlet, with the Strahler order and the width at each vertex
(hydraulic geometry from the drainage area). Heights under rivers are the river surface.

## How names are made (`terroir names DIR` rewrites them; `gen` runs it last)
A syllable generator with a stable integer hash, so the same seed gives the same names, and no name is copied from a real place. Settlement names are unique in a world.
- **Rivers**: order 3 and up are named (a brook at order 3, a river above), and a polyline that flows on into a bigger one hands its name down, so one river keeps one name along its length. Orders 1 and 2 are not named.
- **Lakes** of 0.05 km2 or more; **peaks**: the highest ground within 1.5 km that stands 200 m over the ring 2 km around it (at most 40, 3 km apart); **passes** are the pass chokepoints of candidates.json.
- **Roads**: "A-B Road" from the settlements within 700 m of the two ends, with a reference (H1 for highways, R for main, S for secondary); local lanes are named only between two settlements.
- **Bridges** take the root of the nearest named river within 120 m ("Zelmont Bridge", a second one "Zelmont Bridge 2").
- **Streets**: segments lying on one straight line share a name (a "Street", "Lane" or "Road" by length); a city has two named avenues, a town one.
- **Regions**: the city and up to seven larger towns are sites and every 128 m cell belongs to the nearest one; the kind (plain, foothills, uplands, highlands, basin, coast) comes from the mean height and relief of its cells.
- **Sectors**: the map is cut in 10 km squares labelled by column letter and row number (A1 at the north-west corner).
- **Quarters** (city and towns): quarters[0] (the Old Town) within 0.25 * r of the centre, else quarters[1 + k] for the compass octant k from north, clockwise.
Not done: names in other languages or styles, names for individual lots, and a street that bends is still several straight segments.

## What is planned (not built)
soil, tree stands for gameplay, curved streets and a street network that joins the roads between settlements, a better balanced start search, world edits (craters, ruins);
the compact tile pyramid (interpolating pyramid with a 2nd-order predictor, 16 m stored and 8 m detail synthesised: spike/RESULTS.md);


## Conventions an importer needs
- **Coordinates:** metres, x east, y south, from the north-west corner of the world; the world is `n * cell_m` on a side (`size_m` in world.json). Lots and streets in `lots.json` are in **decimetres** (divide by 10).
- **Grids** (`height`, `lakes`, `landcover`, `nav`): n x n cells of `cell_m` (32 m by default), row 0 is the northernmost row, and the value of cell (i, j) is for its **centre**, at ((i + 0.5) * cell_m, (j + 0.5) * cell_m). The same convention as the vectors.
  The coarse grids (`climate_*`, `roads`) are n/4 cells of 4 * cell_m, each the mean or class of its 4 x 4 block. The tree layers are n/2 cells of 2 * cell_m.
- **Height:** metres above the datum; the sea is at `sea` (0). A cell value is `h_min + v / 65535 * (h_max - h_min)` from the u16, both from world.json. Heights are a smooth surface: between cell centres interpolate (bilinear or better).
- **Land cover** (`landcover`): 0 sea, 1 lake, 2 snow and ice, 3 bare rock, 4 alpine meadow and tundra, 5 conifer forest, 6 broadleaf forest, 7 mixed forest, 8 grassland, 9 scrub, 10 desert, 11 wetland.
- **Tree cover** (`tree_conifer`, `tree_broadleaf`): 0..255 is the fraction of the cell covered by that kind of tree (255 = 100%). A renderer scatters trees from it; terroir does not place trees.
- **Nav flags** (`nav`, bit field): 1 foot, 2 wheels, 4 tracks, 8 buildable, 16 forest cover, 32 ford. A ford cell also has foot. Flags come from slope and land cover only, not from roads or buildings.
- **Rivers:** polylines from a head or a confluence to the next confluence or the outlet; `order` is the Strahler order; the fourth value of a point is the river width in metres there; the z of a point is the river surface height.
- **Determinism:** the same seed, options and version give the same bytes. A different version may give a different world (the fitted defaults change): record the version (`world.json` has `generator`).

## The pack file (`terroir pack DIR --out FILE`, `terroir unpack FILE --out DIR`)
One file for a whole world, lossless: unpacking gives back every file byte for byte (the preview image is not included: `terroir look` makes it again).
Heights are coded as an **interpolating pyramid**: every other sample forms a coarser level, down to 64 cells; at each finer level a sample is predicted from its already-decoded neighbours (the mean of the two neighbours, or of four for the centre cells)
and only the residual is stored, with adaptive Rice codes (integer arithmetic only). JSON files are zlib-compressed; layers are already compressed and stored as they are.
A default 50 km world (terrain, rivers, lakes, climate, land cover, tree cover, nav flags, settlements, roads, bridges, about 35,000 building lots, candidates) is **3.5 MB** as a pack (7.7 MB as a folder), of which the terrain is 1.5 MB.
Layout: `TRPK`, u32 version (1), u32 entry count, then per entry: u32 name length, the name, u32 method (0 stored, 1 zlib, 2 height pyramid), u32 original size, u32 stored size, the data; all integers little-endian.

## Generic export (`terroir export DIR --out OUT [--tile CELLS]`)
For tools that do not want to learn `terroir-0`. Nothing in it is specific to an engine or a game.
- `heightmaps/height_<row>_<col>.png`: 16-bit greyscale tiles of `--tile` cells (default 513: a power of two plus one, which most terrain systems expect). **Neighbouring tiles share an edge row and column bit for bit** (the tiles step by tile-1 cells),
  and the values are the stored heights untouched (lossless): metres = `metres_at_0 + v / 65535 * (metres_at_65535 - metres_at_0)` from `export.json`. Tiles past the world's edge repeat the last row and column.
- `masks/*.png`: 8-bit greyscale, whole-world: `landcover`, `nav`, `lakes` (n x n), `tree_conifer`, `tree_broadleaf` (n/2), `climate_temp`, `climate_precip`, `roads` (n/4); the values are those of the matching `.u8.z` layer.
- `geojson/*.geojson`: `rivers`, `roads` (LineStrings with z), `settlements`, `bridges` (Points), in metres east and **north** of the south-west corner (y flipped from `terroir-0`, so GIS tools draw them the right way up), no geographic projection.
- `export.json`: the tile layout, the height mapping, the cell sizes and the conventions.

## Who reads this format
The format above is the contract. terroir does not adopt any one game's or engine's schema. A game that wants its own world format (tiles, zone files, region graphs) writes an importer on its own side that reads
`terroir-0` (or a generic export), the same way it would read any other data source. terroir takes feature requests like any tool, and decides them on its own roadmap.

## How the climate is made
Temperature falls with height (a lapse rate, 6.5 C per km), is a little warmer on south-facing slopes and has a small noise. Rain is carried by a prevailing wind along lines across the map: the air keeps a
reservoir of moisture that a slope forces out (lift measured over a 2 km baseline, so rain follows ranges and not 30 m bumps), water refills it, and a floor of frontal rain is never lost.
That gives wet windward flanks and a rain shadow behind a range. Land cover is decided per cell from temperature, rainfall, slope and drainage (snow below -4 C, a treeline at 1 C,
bare rock on slopes over 42 degrees, forest by temperature and moisture with conifers cold and broadleaf warm, grass, scrub or desert when dry, wetland on flat land with big drainage).

Tree cover is clumped (0.12): each 64 m cell gets a cover fraction from the climate as before, but where the trees stand is decided by a noise at about 450 m, so the same 20% is dense woods on a fifth of the ground and nothing elsewhere (and a closed forest keeps a few glades) instead of a fifth of a tree on every cell, which a renderer scatters as lone trees across open fields. The mean cover is unchanged (0.426 to 0.421 on the default world); the share of tree cells where the cover is sparse (under 40%) went from 25% to 6% (`world.json` `climate_stats`: `tree_cells_percent`, `sparse_tree_cells_percent_of_tree_cells`). Not done: hedgerows and tree lines, and tree species positions (a renderer still scatters the individual trees).

## How settlements and roads are made
Every 128 m cell gets a suitability for living: flat ground (slope under 11 degrees), low rather than high, water within about 600 m (a river of order 2 or more), fertile land cover, not water, snow or rock.
Settlements are placed by tier, each tier taking the best remaining places and blocking its neighbours: one city (about 60 to 120 thousand people, 20 km from anything else of its tier), towns (7 km apart,
populations falling off like rank to the power -0.8), villages (2 km apart) and hamlets (0.8 km apart); the count scales with area (about 8 towns, 120 villages and 300 hamlets in 2,500 km2 at "normal").
Roads are A* routes over a cost grid (slope squared, forest, scrub and wetland costs, a toll for crossing a river by its order, impassable water, rock and cliffs) that reuse existing roads at a quarter of the cost,
so trunk routes form on their own: city and towns are joined by a minimum spanning tree (highways at the city, main roads between towns), then each village and hamlet joins the nearest connected settlement.

Smoothing (0.11): the route is a chain of 128 m cell centres with 45 and 90 degree turns, so it is turned into a curve: six passes of [1 2 1] smoothing over the cell centres (the two ends and the cell where a bridge starts stay put, so a bridge is still on its river), a cubic Hermite curve through those points at about 32 m, and then the points on straight runs are dropped again (a point stays when the direction changes by 2 degrees or more, or after 192 m). Heights are read from the 32 m height grid, so a road follows the terrain and not the coarse one. The road layer (`roads.u8.z`), the junction and bridge candidates and the settlement streets still use the 128 m route.
The effect on the 50 km highlands world: 17,000 vertices instead of 5,400 (122 KB of JSON became about 390 KB, compressing well), the share of road length that runs along a multiple of 45 degrees fell from 54% to 14%, and a road is about 10% shorter than its grid route. Not done: a road does not yet avoid a hairpin the router never saw (the route is the same corridor, only smoother).

## How the RTS candidates are made
Nav flags come from slope and land cover per 32 m cell (foot under 40 degrees, wheels under 16, tracks under 26, building ground under 10 degrees; never on water, snow, bare rock or wetland for vehicles).
Chokepoints: a bridge where a road crosses a river 12 m wide or more; a junction where three or more roads meet; a pass where a road reaches a local height maximum with a 60 m or deeper drop around it. Each carries the width of the clear corridor across it.
Airfields are flat discs (under 2.5 degrees over 96% of about 800 m across) within 10 km of a town. Resources are deterministic from terrain and a hash: stone in bare rock, timber in forest, farmland on flat fertile ground, ore in high rock.
Start candidates are four settlements chosen farthest apart, each reported with its buildable area and forest share within 2.5 km, so an unbalanced map is visible as a large `start_buildable_cv` in the statistics. This is a first cut, not a balancing algorithm.
