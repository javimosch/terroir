#!/bin/sh
# Builds the Pages site from real output: tools/site.sh [WORLD_DIR]
# generates a world (or uses WORLD_DIR), renders the images, collects the statistics and fills docs/index.template.html into docs/index.html.
set -e
cd "$(dirname "$0")/.."
export TERROIR_TELEMETRY=0
T=./terroir; W=${1:-/tmp/terroir_site_world}; I=docs/img; mkdir -p $I
[ -n "$1" ] || { rm -rf $W; $T gen --archetype highlands --seed 7 --out $W --look > $W.gen.json; }
G=${GEN_JSON:-$W.gen.json}
jpg() { ffmpeg -y -loglevel error -i "$1" -vf scale="$3":-2 -q:v 4 "$2"; }
jpg $W/preview.png $I/hero.jpg 1100
for l in landcover precip trees; do $T look $W --layer $l --out /tmp/terroir_site_$l.png >/dev/null; jpg /tmp/terroir_site_$l.png $I/$l.jpg 1100; done
$T look $W --settlement city --size 900 --out /tmp/terroir_site_city.png >/dev/null; jpg /tmp/terroir_site_city.png $I/city.jpg 900
$T look $W --settlement town --size 900 --out /tmp/terroir_site_town.png >/dev/null; jpg /tmp/terroir_site_town.png $I/town.jpg 900
if [ -x tools/view/terroir-view ] && [ -n "$DISPLAY" ]; then
  (cd /tmp && "$OLDPWD/tools/view/terroir-view" $W --size 1280x720 --cam 25000,48000,5000,180,-14 --shot terroir_site_fly.png >/dev/null 2>&1) && jpg /tmp/terroir_site_fly.png $I/fly.jpg 1100
fi
$T stats $W > /tmp/terroir_site_stats.json
$T pack $W --out /tmp/terroir_site.pack > /tmp/terroir_site_pack.json
FOLDER=$(cd $W && find . -type f ! -name preview.png -printf '%s\n' | awk '{s+=$1} END {print s}')
jq -n --slurpfile s /tmp/terroir_site_stats.json --slurpfile p /tmp/terroir_site_pack.json --slurpfile g $G --slurpfile w $W/world.json \
  --slurpfile a tools/refs/alps.json --slurpfile h tools/refs/hills.json --slurpfile pl tools/refs/plain.json --argjson folder "$FOLDER" '
  def kb(x): if x >= 1000000 then ((x/10000|round)/100|tostring)+" MB" else ((x/100|round)/10|tostring)+" KB" end;
  ($p[0].data.entries | sort_by(-.stored)) as $e
  | { s: $s[0], p: $p[0], w: $w[0], alps: $a[0], hills: $h[0], plain: $pl[0],
      d: { pack_mb: (($p[0].data.bytes/10000|round)/100), folder_mb: (($folder/10000|round)/100),
           terrain_mb: ((($e[] | select(.name=="layers/height.u16.z") | .stored)/10000|round)/100),
           gen_s: ((($g[0].data.timing_ms | to_entries | map(.value) | add)/1000)|round),
           settlements: ($s[0].data.settlement_stats.settlements | (.city+.town+.village+.hamlet)),
           road_km: (($s[0].data.settlement_stats.roads.length_km | (.highway+.main+.secondary+.local))|round),
           bridges: $s[0].data.settlement_stats.roads.bridges,
           forest_pct: ($w[0].climate_stats.forest_percent_of_land|round), treeline: (($w[0].climate_stats.treeline_m/50|round)*50),
           pmin: (($w[0].climate_stats.precipitation_mm.min/10|round)*10), pmax: (($w[0].climate_stats.precipitation_mm.max/100|round)*100),
           lots_k: ((($w[0].lots_stats.lots/500|round)*500)|tostring), houses_k: ((($w[0].lots_stats.by_programme.house/500|round)*500)|tostring),
           pack_rows: ($e[:9] | map("<tr><td><code>"+.name+"</code></td><td>"+kb(.original)+"</td><td>"+kb(.stored)+"</td></tr>") | join("")) } }' > /tmp/terroir_site_ctx.json
tools/bin/site docs/index.template.html docs/index.html /tmp/terroir_site_ctx.json
python3 tools/web/bake.py $W docs/demo $T >/dev/null
echo "docs/index.html written"
