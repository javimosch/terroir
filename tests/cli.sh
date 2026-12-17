#!/bin/sh
# usage: tests/cli.sh [binary]
export TERROIR_TELEMETRY=0
HERE=$(realpath "$(dirname "$0")")
B=$(realpath "${1:-./terroir}"); T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; cd "$T"; fail=0
ok() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
code() { "$B" "$@" >o 2>&1; echo $?; }
for a in highlands coast steppe; do
  "$B" gen --archetype $a --size 6 --iterations 12 --out w_$a --look >o_$a
  ok "$a makes a world" 'grep -q "\"ok\":true" o_'$a' && [ -s w_'$a'/world.json ] && [ -s w_'$a'/layers/height.u16.z ] && [ -s w_'$a'/vectors/rivers.json ] && [ -s w_'$a'/preview.png ]'
done
ok "preview is an RGB png" 'python3 -c "
import struct;b=open(\"w_highlands/preview.png\",\"rb\").read();assert b[:8]==bytes([137,80,78,71,13,10,26,10]);w,h,bd,ct=struct.unpack(\">IIBB\",b[16:26]);assert ct==2 and bd==8 and w==h==188,(w,h,ct)"'
ok "rivers.json parses and has widths" 'python3 -c "
import json;d=json.load(open(\"w_highlands/vectors/rivers.json\"));r=d[\"rivers\"];assert len(r)>0 and all(len(p)==4 for x in r for p in x[\"pts\"]) and all(1<=x[\"order\"]<=9 for x in r)"'
ok "heights stay in the declared range" 'python3 -c "
import json,zlib,struct;w=json.load(open(\"w_highlands/world.json\"));b=zlib.decompress(open(\"w_highlands/layers/height.u16.z\",\"rb\").read());n=w[\"n\"];assert len(b)==n*n*2;v=struct.unpack(\"<%dH\"%(n*n),b);assert min(v)==0 and max(v)==65535,(min(v),max(v));assert w[\"h_max\"]>w[\"h_min\"]+50"'
"$B" gen --archetype highlands --size 6 --iterations 12 --out w_again >/dev/null
ok "deterministic (same seed, same bytes)" 'cmp -s w_highlands/layers/height.u16.z w_again/layers/height.u16.z && cmp -s w_highlands/vectors/rivers.json w_again/vectors/rivers.json && cmp -s w_highlands/layers/lakes.u8.z w_again/layers/lakes.u8.z'
"$B" gen --archetype highlands --size 6 --iterations 12 --seed 8 --out w_seed >/dev/null
ok "another seed, another world" '! cmp -s w_highlands/layers/height.u16.z w_seed/layers/height.u16.z'
ok "stats reload matches gen" 'python3 -c "
import json
g=json.load(open(\"o_highlands\"))[\"data\"][\"stats\"]
import subprocess,os
s=json.loads(subprocess.run([\"$B\",\"stats\",\"w_highlands\"],capture_output=True,text=True).stdout)[\"data\"][\"stats\"]
assert g[\"lakes\"]==s[\"lakes\"] and g[\"rivers\"][\"segments\"]>0 and abs(g[\"slope_deg\"][\"mean\"]-s[\"slope_deg\"][\"mean\"])<0.3 and abs(g[\"rivers\"][\"segments\"]-s[\"rivers\"][\"segments\"])<=max(3,g[\"rivers\"][\"segments\"]//20),(g[\"rivers\"][\"segments\"],s[\"rivers\"][\"segments\"])"'
ok "look rewrites the preview" '"$B" look w_highlands --out p2.png | grep -q "\"ok\":true" && [ -s p2.png ]'
ok "coast has a sea" 'python3 -c "
import json;s=json.load(open(\"o_coast\"))[\"data\"][\"stats\"];assert s[\"land_fraction\"]<0.95,s[\"land_fraction\"]"'
ok "archetypes lists three" '"$B" archetypes | python3 -c "import json,sys;assert len(json.load(sys.stdin)[\"data\"])==3"'
ok "unknown verb" '[ $(code frob) = 80 ]'
ok "gen needs --out" '[ $(code gen --size 4) = 80 ]'
ok "unknown flag" '[ $(code gen --out x --nope 1) = 80 ]'
ok "unknown archetype" '[ $(code gen --out x --archetype moon) = 85 ]'
ok "size out of range" '[ $(code gen --out x --size 500) = 85 ]'
ok "cell out of range" '[ $(code gen --out x --cell 1) = 85 ]'
ok "look of a missing world" '[ $(code look nothing) = 92 ]'
ok "stats of a missing world" '[ $(code stats nothing) = 92 ]'
ok "measure needs --n" '[ $(code measure nothing.f32) = 80 ]'
ok "measure of a missing file" '[ $(code measure nothing.f32 --n 32) = 92 ]'
ok "guide and help-json are JSON" '"$B" guide | python3 -m json.tool >/dev/null && "$B" help-json | python3 -m json.tool >/dev/null && "$B" guide --human | grep -q "terroir gen"'
ok "version is JSON" '"$B" version | python3 -c "import json,sys;assert json.load(sys.stdin)[\"tool\"]==\"terroir\""'
python3 "$HERE/telemetry.py" "$B" || fail=1
exit $fail
