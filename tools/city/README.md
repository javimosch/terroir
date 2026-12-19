# A cyberpunk district from a terroir city

The pipeline that built the 1 km2 and 100 km demos (2026-12-19). terroir makes the lots, [pignon](https://github.com/javimosch/pignon) the buildings, [diavolo](https://github.com/javimosch/diavolo) cuts the pictures, and the two readers of [SCENE.md](../../docs/SCENE.md) fly it.

```sh
terroir gen --archetype steppe --seed 1 --size 20 --settlements dense --out w          # a world with a city (settlement 0)
mkdir work && cp -r PIGNON/materials work/                                              # pignon's material files, paths in the .pig are relative
python3 tools/city/lots_to_pig.py w/vectors/lots.json 0 560 work                        # 700+ buildings in 17 or so templates: work/tNNN.pig + work/city.json
export TEXGEN=/path/to/texgen                                                           # optional: without it materials are flat colours
for f in work/t*.pig; do pignon make $f --lod 1 -o work/${f%.pig}_raw.glb; diavolo shrink work/${f%.pig}_raw.glb -o work/$(basename ${f%.pig}).glb --max-texture 256; done
python3 tools/city/finish_world.py w work/city.json work                                # w/props.json, w/props/*.glb, w/scene.json
tools/view/terroir-view w --cam X,Y,150,180,-10                                         # or: tools/godot/run.sh w --preset pixel
```
`pignon make --lod 1` is the game version (a fifth of the triangles; in the private source repo until released, see javimosch/pignon#1). `diavolo shrink` is in diavolo 0.19.0. Measured on the development laptop's integrated GPU: 1 km2 district of 733 buildings, about 32 fps with full models and about 120 fps with these (`terroir-view`); the 100 km world, 109 to 136 fps in the Godot reader.
The restyle (heights, windows, signs) is in `lots_to_pig.py` and is only one look; the programmes of terroir's lots (house, apartment, shop, office, factory, warehouse, church, civic) pick the building style.
